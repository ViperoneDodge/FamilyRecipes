import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../l10n.dart';
import '../models.dart';

class GroupException implements Exception {
  final String message;
  GroupException(this.message);
  @override
  String toString() => message;
}

String cloudErrorMessage(Object e) {
  if (e is GroupException) return e.message;
  if (e is TimeoutException) return tr('cloud.offline');
  if (e is FirebaseException) {
    return switch (e.code) {
      'permission-denied' => tr('cloud.permissionDenied'),
      'not-found' => (e.message ?? '').contains('database') ? tr('cloud.noDatabase') : tr('family.badCode'),
      'unavailable' || 'deadline-exceeded' => tr('cloud.offline'),
      'unauthenticated' => tr('cloud.unauthenticated'),
      _ => tr('cloud.generic', {'code': e.code}),
    };
  }
  return tr('cloud.generic', {'code': e.toString()});
}

/// Struttura su Firestore:
///   books/{uid}                  ricettario personale
///   books/{groupId}              ricettario di un gruppo (membri, admin, sola lettura)
///   books/{id}/recipes/{id}      ricette (solo testo)
///   books/{id}/photos/{id}       foto in JPEG base64, un documento per foto
class SyncService {
  FirebaseFirestore get _db => FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> get _books => _db.collection('books');

  static const Duration _timeout = Duration(seconds: 20);

  /// Codice sviluppatore (come MyFleetManager): esiste il documento `unlock/{codice}` e non è disattivato.
  Future<bool> checkUnlockCode(String code) async {
    if (code.contains('/') || code == '.' || code == '..' || code.length > 100) return false;
    final snap = await _db
        .collection('unlock')
        .doc(code)
        .get(const GetOptions(source: Source.server))
        .timeout(_timeout);
    return snap.exists && snap.data()?['active'] != false;
  }

  StreamSubscription? _groupsSub;
  final Map<String, StreamSubscription> _recipeSubs = {};
  final Map<String, StreamSubscription> _menuSubs = {};
  void Function(String bookId, List<MenuEvent> remote)? _onMenus;
  final Set<String> _initialPushDone = {};

  Future<String> ensurePersonal(Session s) async {
    final ref = _books.doc(s.key);
    final snap = await ref.get(const GetOptions(source: Source.server));
    if (!snap.exists) {
      await ref.set({
        'personal': true,
        'name': 'Le mie ricette',
        'ownerUid': s.key,
        'members': [s.key],
        'memberEmails': {s.key: s.email ?? s.displayName},
        'createdAt': DateTime.now().millisecondsSinceEpoch,
      });
    }
    return s.key;
  }

  Future<FamilyGroup> createGroup(Session s, String name) async {
    final id = newId(10);
    final email = s.email ?? s.displayName;
    await _books.doc(id).set({
      'personal': false,
      'name': name,
      'ownerUid': s.key,
      'members': [s.key],
      'memberEmails': {s.key: email},
      'admins': [s.key],
      'viewers': [],
      'createdAt': DateTime.now().millisecondsSinceEpoch,
    }).timeout(_timeout);
    return FamilyGroup(id: id, name: name, ownerUid: s.key, members: {s.key: email}, admins: {s.key});
  }

  Future<FamilyGroup> joinGroup(Session s, String code) async {
    final id = code.trim().toUpperCase().replaceAll(' ', '');
    if (id.isEmpty || id == s.key) throw GroupException(tr('family.badCode'));
    final ref = _books.doc(id);
    final snap = await ref.get(const GetOptions(source: Source.server)).timeout(_timeout);
    final data = snap.data();
    if (!snap.exists || data == null || data['personal'] == true) {
      throw GroupException(tr('family.badCode'));
    }
    final already = ((data['members'] as List?) ?? const []).contains(s.key);
    if (!already) {
      await ref.update({
        'members': FieldValue.arrayUnion([s.key]),
        'memberEmails.${s.key}': s.email ?? s.displayName,
        'viewers': FieldValue.arrayUnion([s.key]),
        // Un vecchio ruolo di amministratore non torna con il codice invito.
        if (((data['admins'] as List?) ?? const []).contains(s.key)) 'admins': FieldValue.arrayRemove([s.key]),
      }).timeout(_timeout);
    }
    return FamilyGroup(
      id: id,
      name: (data['name'] as String?) ?? tr('family.defaultName'),
      ownerUid: (data['ownerUid'] as String?) ?? '',
      viewers: already ? {} : {s.key},
    );
  }

  Future<void> saveProfile(Session s) => _db.collection('users').doc(s.key).set({
        'name': s.displayName,
        'email': s.email ?? '',
        'seenAt': DateTime.now().millisecondsSinceEpoch,
      }, SetOptions(merge: true)).timeout(_timeout);

  // ---- Premi della pubblicità (nel profilo dell'utente: valgono su tutti i suoi telefoni) ----

  Future<void> saveRewards(String uid, int level, int progress, String? category) =>
      _db.collection('users').doc(uid).set({
        'rewardLevel': level,
        'rewardProgress': progress,
        if (category != null) 'rewardCategory': category,
      }, SetOptions(merge: true)).timeout(_timeout);

  Future<({int level, int progress, String? category})> readRewards(String uid) async {
    final d = (await _db.collection('users').doc(uid).get().timeout(_timeout)).data() ?? const {};
    int n(Object? v) => v is num ? v.toInt() : 0;
    final c = d['rewardCategory'];
    return (level: n(d['rewardLevel']), progress: n(d['rewardProgress']), category: c is String ? c : null);
  }

  // ---- Impostazioni dell'account (uguali su telefono e PC, come MyFleetManager 2.7) ----

  Stream<Map<String, dynamic>?> watchPrefs(String uid) => _db.collection('users').doc(uid).snapshots().map((d) {
        final p = d.data()?['prefs'];
        return p is Map ? Map<String, dynamic>.from(p) : null;
      });

  Future<void> savePrefs(String uid, Map<String, dynamic> prefs) =>
      _db.collection('users').doc(uid).set({'prefs': prefs}, SetOptions(merge: true)).timeout(_timeout);

  // ---- Amministrazione ----

  Stream<List<Map<String, dynamic>>> watchAllUsers() => _db
      .collection('users')
      .snapshots()
      .map((q) => q.docs.map((d) => {...d.data(), 'uid': d.id}..remove('tokens')).toList());

  Stream<List<Map<String, dynamic>>> watchAllBooks() =>
      _books.snapshots().map((q) => q.docs.map((d) => {...d.data(), 'id': d.id}).toList());

  Stream<List<Recipe>> watchAllRecipes() => _db.collectionGroup('recipes').snapshots().map((q) {
        final out = <Recipe>[];
        for (final d in q.docs) {
          final book = d.reference.parent.parent?.id;
          if (book == null) continue;
          try {
            final r = Recipe.fromJson({...d.data(), 'id': d.id})..bookId = book;
            if (!r.deleted) out.add(r);
          } catch (_) {}
        }
        return out;
      });

  /// L'amministratore cambia l'autore di una ricetta. Una ricetta personale passa
  /// nel ricettario personale del nuovo autore (foto comprese).
  Future<void> reassignRecipe(Recipe r, String toUid, String toName,
      {required bool personal, required Session admin}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final from = r.bookId!;
    final updated = Recipe.fromJson(r.toJson())
      ..createdBy = toUid
      ..createdByName = toName
      ..updatedAt = now
      ..updatedBy = admin.displayName
      ..updatedByUid = admin.key
      ..bookId = null;
    if (!personal) {
      await _recipes(from).doc(r.id).set(updated.toJson()).timeout(_timeout);
      return;
    }
    final moved = updated..id = newId();
    for (final p in r.photoIds) {
      final snap = await _photos(from).doc(p).get().timeout(_timeout);
      final data = snap.data();
      if (data != null) {
        await _photos(toUid).doc(p).set({...data, 'recipeId': moved.id}).timeout(_timeout);
      }
    }
    final tomb = r.tombstone(at: now, by: admin.displayName, byUid: admin.key)..bookId = null;
    final batch = _db.batch()
      ..set(_recipes(toUid).doc(moved.id), moved.toJson())
      ..set(_recipes(from).doc(r.id), tomb.toJson());
    await batch.commit().timeout(_timeout);
    for (final p in r.photoIds) {
      _photos(from).doc(p).delete().catchError((_) {});
    }
  }

  Future<void> deleteAllData(Session s, List<FamilyGroup> groups) async {
    final uid = s.key;
    Future<void> wipe(String bookId) async {
      for (final col in [_recipes(bookId), _photos(bookId), _menus(bookId)]) {
        final q = await col.get(const GetOptions(source: Source.server)).timeout(_timeout);
        for (final d in q.docs) {
          await d.reference.delete().timeout(_timeout);
        }
      }
    }

    for (final g in groups) {
      if (g.ownerUid == uid) {
        await wipe(g.id);
        await _books.doc(g.id).delete().timeout(_timeout);
      } else {
        await leaveGroup(s, g.id).timeout(_timeout);
      }
    }
    await wipe(uid);
    await _books.doc(uid).delete().timeout(_timeout);
    await _db.collection('users').doc(uid).delete().timeout(_timeout);
  }

  Future<void> leaveGroup(Session s, String id) => _books.doc(id).update({
        'members': FieldValue.arrayRemove([s.key]),
        'memberEmails.${s.key}': FieldValue.delete(),
        'viewers': FieldValue.arrayRemove([s.key]),
        'admins': FieldValue.arrayRemove([s.key]),
      });

  Future<void> removeMember(String groupId, String uid) => _books.doc(groupId).update({
        'members': FieldValue.arrayRemove([uid]),
        'memberEmails.$uid': FieldValue.delete(),
        'viewers': FieldValue.arrayRemove([uid]),
        'admins': FieldValue.arrayRemove([uid]),
      });

  Future<void> setRole(String groupId, String uid, GroupRole role) {
    FieldValue put(bool on) => on ? FieldValue.arrayUnion([uid]) : FieldValue.arrayRemove([uid]);
    return _books
        .doc(groupId)
        .update({'admins': put(role == GroupRole.admin), 'viewers': put(role == GroupRole.viewer)})
        .timeout(_timeout);
  }

  /// Elimina il gruppo: prima ricette e foto, poi il documento del gruppo.
  Future<void> deleteGroup(String id) async {
    for (final col in [_recipes(id), _photos(id), _menus(id)]) {
      try {
        final q = await col.get().timeout(_timeout);
        for (final d in q.docs) {
          await d.reference.delete();
        }
      } catch (_) {}
    }
    await _books.doc(id).delete();
  }

  Future<void> renameGroup(String id, String name) => _books.doc(id).update({'name': name});

  // ---- Ricette e foto ----

  CollectionReference<Map<String, dynamic>> _recipes(String bookId) =>
      _books.doc(bookId).collection('recipes');

  CollectionReference<Map<String, dynamic>> _photos(String bookId) =>
      _books.doc(bookId).collection('photos');

  void start({
    required Session session,
    required String personalId,
    required void Function(List<FamilyGroup> groups) onGroups,
    required void Function(String bookId, List<Recipe> remote, bool fromServer) onRecipes,
    required List<Recipe> Function(String bookId) localRecipes,
    required void Function(String bookId, Recipe r) pushRecipe,
    void Function(String bookId, List<MenuEvent> remote)? onMenus,
    void Function(Object error)? onError,
  }) {
    stop();
    _onMenus = onMenus;
    _listenRecipes(personalId, onRecipes, localRecipes, pushRecipe);
    // includeMetadataChanges: se la copia locale è uguale al server, la conferma del server arriva solo
    // come cambio dei metadati; senza, l'elenco dei gruppi non veniva mai aggiornato (04/12).
    _groupsSub = _books
        .where('members', arrayContains: session.key)
        .snapshots(includeMetadataChanges: true)
        .listen((snap) {
      final groups = [
        for (final d in snap.docs)
          if (d.data()['personal'] != true) FamilyGroup.fromDoc(d.id, d.data()),
      ];
      final wanted = {personalId, ...groups.map((g) => g.id)};
      for (final id in _recipeSubs.keys.toList()) {
        if (!wanted.contains(id)) {
          _recipeSubs.remove(id)?.cancel();
          _initialPushDone.remove(id);
        }
      }
      for (final id in _menuSubs.keys.toList()) {
        if (!wanted.contains(id)) _menuSubs.remove(id)?.cancel();
      }
      for (final g in groups) {
        _listenRecipes(g.id, onRecipes, localRecipes, pushRecipe);
        _listenMenus(g.id);
      }
      if (!snap.metadata.isFromCache) onGroups(groups);
    }, onError: (Object e) {
      // Un ascolto che riceve un errore si chiude: chi chiama lo fa ripartire.
      _groupsSub = null;
      onError?.call(e);
    });
  }

  void _listenRecipes(
    String bookId,
    void Function(String, List<Recipe>, bool) onRecipes,
    List<Recipe> Function(String) localRecipes,
    void Function(String, Recipe) pushRecipe,
  ) {
    if (_recipeSubs.containsKey(bookId)) return;
    _recipeSubs[bookId] = _recipes(bookId).snapshots(includeMetadataChanges: true).listen((snap) {
      final remote = <Recipe>[];
      for (final d in snap.docs) {
        try {
          // L'id è quello del documento: una ricetta scritta senza «id» non si duplica a ogni aggiornamento.
          remote.add(Recipe.fromJson({...d.data(), 'id': d.id})..bookId = bookId);
        } catch (_) {}
      }
      final fromServer = !snap.metadata.isFromCache;
      onRecipes(bookId, remote, fromServer);
      if (fromServer && !_initialPushDone.contains(bookId)) {
        _initialPushDone.add(bookId);
        final byId = {for (final r in remote) r.id: r};
        for (final r in localRecipes(bookId)) {
          final rem = byId[r.id];
          if (rem == null || r.updatedAt > rem.updatedAt) pushRecipe(bookId, r);
        }
      }
    }, onError: (_) {});
  }

  // ---- Menù degli eventi condivisi nei gruppi (books/{id}/menus) ----

  CollectionReference<Map<String, dynamic>> _menus(String bookId) => _books.doc(bookId).collection('menus');

  void _listenMenus(String bookId) {
    if (_menuSubs.containsKey(bookId) || _onMenus == null) return;
    _menuSubs[bookId] = _menus(bookId).snapshots().listen((snap) {
      final remote = <MenuEvent>[];
      for (final d in snap.docs) {
        try {
          final e = MenuEvent.fromJson({...d.data(), 'id': d.id});
          if (e != null) remote.add(e..bookId = bookId);
        } catch (_) {}
      }
      _onMenus?.call(bookId, remote);
    }, onError: (_) {});
  }

  /// Manda il menù al gruppo. Senza rete la scrittura resta in coda (il Future aspetta); se il server la
  /// rifiuta (per esempio regole non pubblicate o non più nel gruppo) restituisce false.
  Future<bool> pushMenu(String bookId, MenuEvent e) async {
    final data = e.toJson()..remove('bookId');
    try {
      await _menus(bookId).doc(e.id).set(data);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> deleteMenu(String bookId, String id) async {
    try {
      await _menus(bookId).doc(id).delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  void push(String bookId, Recipe r) {
    final data = r.toJson()..remove('bookId');
    _recipes(bookId).doc(r.id).set(data).catchError((_) {});
  }

  /// Carica una foto. Le scritture restano in coda se si è offline.
  Future<void> uploadPhoto(String bookId, String photoId, String recipeId, Uint8List bytes) =>
      _photos(bookId).doc(photoId).set({
        'b64': base64Encode(bytes),
        'recipeId': recipeId,
        'createdAt': DateTime.now().millisecondsSinceEpoch,
      });

  void deletePhoto(String bookId, String photoId) {
    _photos(bookId).doc(photoId).delete().catchError((_) {});
  }

  Future<Uint8List?> downloadPhoto(String bookId, String photoId) async {
    final snap = await _photos(bookId).doc(photoId).get().timeout(_timeout);
    final b64 = snap.data()?['b64'] as String?;
    if (b64 == null || b64.isEmpty) return null;
    return base64Decode(b64);
  }

  void stop() {
    _groupsSub?.cancel();
    _groupsSub = null;
    for (final s in _recipeSubs.values) {
      s.cancel();
    }
    _recipeSubs.clear();
    for (final s in _menuSubs.values) {
      s.cancel();
    }
    _menuSubs.clear();
    _initialPushDone.clear();
  }
}

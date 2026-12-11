import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;

import 'package:flutter/foundation.dart';

import '../l10n.dart';
import '../models.dart';
import '../platform.dart';
import '../theme.dart';
import '../version.dart';
import 'ads_service.dart';
import 'auth_service.dart';
import 'backup_service.dart';
import 'group_watch.dart';
import 'local_store.dart';
import 'notification_service.dart';
import 'pc_code.dart';
import 'photo_store.dart';
import 'pro_service.dart';
import 'push_service.dart';
import 'sync_service.dart';
import 'update_service.dart';

enum SyncStatus { off, connecting, online, offline }

class AppState extends ChangeNotifier {
  final LocalStore store = LocalStore();
  late final AuthService auth = AuthService(store);
  late final PhotoStore photos = PhotoStore(store);
  final NotificationService notifications = NotificationService();
  final SyncService sync = SyncService();
  final PushService push = PushService();
  final ProService pro = ProService();

  GroupWatchState watch = GroupWatchState();

  /// Amministratore dell'app: vede e gestisce ricette e gruppi di tutti.
  static const String adminEmail = 'appmyfleetmanager@gmail.com';

  bool get isAdmin => isCloud && session?.email?.toLowerCase() == adminEmail;

  bool loading = true;
  ThemeSettings theme = ThemeSettings();
  Session? session;
  UserData data = UserData();
  SyncStatus syncStatus = SyncStatus.off;
  Timer? _retry;

  bool get isCloud => session?.mode == AccountMode.cloud;

  /// true = prima le più recenti, false = in ordine alfabetico.
  bool sortNewestFirst = false;

  /// Preferiti (su questo telefono): ricette scelte una per una e gruppi interi.
  Set<String> favRecipes = {};
  Set<String> favGroups = {};

  /// L'app si apre sulla pagina dei Preferiti invece che su Le mie.
  bool startOnFavorites = false;

  String? langPref;

  // ---- Ricette visibili ----

  List<Recipe> get recipes => data.recipes.where((r) => !r.deleted).toList();

  bool isPersonal(Recipe r) => r.bookId == null || r.bookId == data.personalBookId;

  bool isMine(Recipe r) {
    if (!isCloud) return true;
    if (r.createdBy.isNotEmpty) return r.createdBy == session?.key;
    return isPersonal(r);
  }

  GroupRole roleIn(String? bookId) {
    if (isAdmin || bookId == null || bookId == data.personalBookId) return GroupRole.admin;
    final g = data.groupById(bookId);
    return g == null ? GroupRole.viewer : g.roleOf(session?.key);
  }

  /// Può modificarla e spostarla: ruolo nel ricettario e, senza Pro, entro i limiti della versione gratuita.
  bool canEdit(Recipe r) => canDelete(r) && withinFree(r);

  /// Può eliminarla (anche se è oltre i limiti della versione gratuita: così libera posto).
  bool canDelete(Recipe r) => roleIn(isPersonal(r) ? null : r.bookId) != GroupRole.viewer;

  bool canAddTo(String? bookId) => roleIn(bookId) != GroupRole.viewer;

  // ---- Versione Pro ----

  /// Acquistata su questo telefono (o ripristinata dallo store).
  bool purchasedPro = false;

  bool get isPro => purchasedPro || (devPro && devCodeAllowed) || isAdmin;

  /// Pro sbloccato con il codice sviluppatore (come in MyFleetManager): solo su Android (l'App Store non
  /// ammette sblocchi nascosti di funzioni a pagamento) e solo per la versione dell'app in cui è stato
  /// inserito; con un aggiornamento va reinserito.
  bool devPro = false;
  String? devProVersion;

  static bool get devCodeAllowed {
    try {
      return !Platform.isIOS && !isWindows;
    } catch (_) {
      return true;
    }
  }

  static const String devOk = 'ok', devWrong = 'wrong', devNeedCloud = 'cloud', devOffline = 'offline';

  /// Solo per i test: sostituisce il controllo sul server (e non chiede l'account online).
  @visibleForTesting
  static Future<bool> Function(String code)? devCodeCheckForTest;

  /// Come MyFleetManager: il codice è un documento `unlock/{codice}` su Firestore (creato a mano dalla
  /// console, campo facoltativo `active: false` per disattivarlo). Il codice non è scritto nell'app.
  Future<String> unlockDev(String code) async {
    final c = code.trim().toUpperCase();
    if (c.isEmpty || !devCodeAllowed) return devWrong;
    final check = devCodeCheckForTest;
    try {
      if (check != null) {
        if (!await check(c)) return devWrong;
      } else {
        if (!isCloud) return devNeedCloud;
        if (!await sync.checkUnlockCode(c)) return devWrong;
      }
    } on FirebaseException catch (e) {
      if (e.code == 'unavailable' || e.code == 'deadline-exceeded') return devOffline;
      return devWrong;
    } on TimeoutException {
      return devOffline;
    } catch (_) {
      return devWrong;
    }
    devPro = true;
    devProVersion = appVersion;
    notifyListeners();
    await _writeSettings();
    return devOk;
  }

  Future<void> disableDev() async {
    devPro = false;
    devProVersion = null;
    notifyListeners();
    await _writeSettings();
  }

  /// Versione gratuita: solo queste categorie, al massimo [freeLimit] ricette ciascuna in ogni ricettario.
  static const Set<RecipeCategory> freeCategories = {
    RecipeCategory.aperitivi,
    RecipeCategory.primi,
    RecipeCategory.secondi,
    RecipeCategory.dolci,
  };
  static const int freeLimit = 3;

  /// Categorie aperte senza Pro: le quattro di base più quella sbloccata con la pubblicità.
  Set<RecipeCategory> get openCategories => {
        ...freeCategories,
        if (data.rewardLevel >= 1 && data.rewardCategory != null) data.rewardCategory!,
      };

  /// Ricette per categoria senza Pro: 3, poi 4 e 6 con la pubblicità.
  int get recipeLimit => freeLimit + AdsRules.extraRecipes(data.rewardLevel);

  bool categoryOpen(RecipeCategory c) => isPro || openCategories.contains(c);

  String _bookKey(Recipe r) => isPersonal(r) ? '' : r.bookId!;

  /// Per ricettario e categoria: gli id delle prime [freeLimit] ricette (le più vecchie), le sole usabili
  /// senza Pro. Ricalcolato a ogni cambiamento.
  Map<String, Set<String>>? _freeIds;

  Map<String, Set<String>> get _free {
    final cached = _freeIds;
    if (cached != null) return cached;
    final by = <String, List<Recipe>>{};
    final open = openCategories;
    final limit = recipeLimit;
    for (final r in data.recipes) {
      if (r.deleted || !open.contains(r.category)) continue;
      by.putIfAbsent('${_bookKey(r)}|${r.category.name}', () => []).add(r);
    }
    final out = <String, Set<String>>{};
    by.forEach((k, list) {
      list.sort((a, b) {
        final c = a.createdAt.compareTo(b.createdAt);
        return c != 0 ? c : a.id.compareTo(b.id);
      });
      out[k] = {for (final r in list.take(limit)) r.id};
    });
    return _freeIds = out;
  }

  @override
  void notifyListeners() {
    _freeIds = null;
    super.notifyListeners();
  }

  /// Rientra nella versione gratuita (o c'è Pro).
  bool withinFree(Recipe r) => isPro || (_free['${_bookKey(r)}|${r.category.name}']?.contains(r.id) ?? false);

  /// Si può aprire: nei limiti, oppure è una propria ricetta (oltre i limiti resta in sola lettura).
  bool canOpen(Recipe r) => withinFree(r) || isMine(r);

  int _countIn(String book, RecipeCategory c) =>
      data.recipes.where((r) => !r.deleted && r.category == c && _bookKey(r) == book).length;

  /// La ricetta può stare (nuova, o con categoria/ricettario cambiati) nel suo ricettario e categoria.
  bool canPlace(Recipe r) {
    if (isPro) return true;
    if (!openCategories.contains(r.category)) return false;
    final old = recipeById(r.id);
    if (old != null && old.category == r.category && _bookKey(old) == _bookKey(r)) return withinFree(old);
    return _countIn(_bookKey(r), r.category) < recipeLimit;
  }

  /// C'è ancora posto per almeno una ricetta nel ricettario (null = le mie).
  bool hasFreeSlot(String? bookId) {
    if (isPro) return true;
    final book = bookId == null || bookId == data.personalBookId ? '' : bookId;
    return openCategories.any((c) => _countIn(book, c) < recipeLimit);
  }

  /// Acquisto rimborsato o annullato (lo dice Google Play): Pro si spegne su questo telefono.
  Future<void> _revokePro() async {
    if (!purchasedPro) return;
    purchasedPro = false;
    notifyListeners();
    await _writeSettings();
  }

  Future<void> _setPro() async {
    if (purchasedPro) return;
    purchasedPro = true;
    notifyListeners();
    await _writeSettings();
  }

  bool canManage(FamilyGroup g) => isAdmin || g.roleOf(session?.key) == GroupRole.admin;

  List<Recipe> sortedForList(Iterable<Recipe> list) {
    final out = list.toList()
      ..sort((a, b) {
        if (sortNewestFirst) {
          final c = b.createdAt.compareTo(a.createdAt);
          if (c != 0) return c;
        }
        final t = a.displayTitle.toLowerCase().compareTo(b.displayTitle.toLowerCase());
        return t != 0 ? t : a.id.compareTo(b.id);
      });
    return out;
  }

  List<Recipe> get myRecipes => sortedForList(recipes.where(isMine));

  List<Recipe> get allRecipes => sortedForList(recipes);

  List<Recipe> groupRecipes(String groupId) => sortedForList(recipes.where((r) => r.bookId == groupId));

  String bookLabel(Recipe r) =>
      isPersonal(r) ? tr('book.mine') : (data.groupById(r.bookId)?.name ?? tr('family.defaultName'));

  String? bookOf(Recipe r) => r.bookId ?? data.personalBookId;

  Recipe? recipeById(String id) => data.recipes.where((r) => r.id == id && !r.deleted).firstOrNull;

  /// Ricette che si possono mettere in un menù: tutte quelle che si possono aprire, di ogni categoria e
  /// ricettario (non altri menù). Chi non vede una ricetta di un altro ricettario ne vede il titolo.
  List<Recipe> menuCandidates(Recipe menu) =>
      sortedForList(recipes.where((r) => r.id != menu.id && r.category != RecipeCategory.menu && !r.deleted && canOpen(r)));

  /// Ricetta di una portata del menù, se c'è ancora e si può aprire.
  Recipe? courseRecipe(MenuCourse c) {
    if (c.id == null) return null;
    final r = recipeById(c.id!);
    return r == null || r.deleted || r.category == RecipeCategory.menu || !canOpen(r) ? null : r;
  }

  // ---- Avvio, accesso, uscita ----

  Future<void> init() async {
    final settings = await store.readSettings();
    try {
      theme = ThemeSettings.fromJson(settings);
    } catch (_) {
      theme = ThemeSettings();
    }
    final lang = settings?['lang'];
    langPref = lang is String ? lang : null;
    sortNewestFirst = settings?['sortNewest'] == true;
    Set<String> ids(Object? v) => {if (v is List) for (final e in v) '$e'};
    favRecipes = ids(settings?['favRecipes']);
    favGroups = ids(settings?['favGroups']);
    startOnFavorites = settings?['start'] == 'plan'; // pagina iniziale: la pianificazione
    purchasedPro = settings?['pro'] == true;
    devPro = settings?['devPro'] == true;
    int n(String k) => (settings?[k] as num?)?.toInt() ?? 0;
    adsFirstSeen = n('adsFirstSeen');
    adsLastShown = n('adsLastShown');
    adsDay = n('adsDay');
    adsDayCount = n('adsDayCount');
    pcCodeId = settings?['pcCodeId'] is String ? settings!['pcCodeId'] as String : null;
    prefsAt = n('prefsAt');
    deviceId = settings?['deviceId'] is String ? settings!['deviceId'] as String : '';
    if (deviceId.isEmpty) {
      deviceId = newId(12);
      try {
        await _writeSettings();
      } catch (_) {}
    }
    final dv = settings?['devProVersion'];
    devProVersion = dv is String ? dv : null;
    if (devPro && (devProVersion != appVersion || !devCodeAllowed)) {
      // Nuova versione dell'app: il codice sviluppatore va reinserito.
      devPro = false;
      devProVersion = null;
    }
    photos.downloader = (book, id) => isCloud ? sync.downloadPhoto(book, id) : Future.value(null);
    notifyListeners();
    try {
      await notifications.init();
    } catch (_) {}
    try {
      final s = await store.readSession();
      if (s != null && (s.mode != AccountMode.cloud || auth.cloudSessionValid(s))) await _open(s);
    } catch (_) {
      // Un file rovinato non deve bloccare l'app sulla schermata iniziale: si riparte dall'accesso.
      session = null;
      data = UserData();
    }
    loading = false;
    notifyListeners();
    UpdateService.instance.start(pushAvailable: auth.cloudAvailable);
    pro.init(onOwned: _setPro, onChanged: notifyListeners, onRevoked: _revokePro);
  }

  Future<void> login(Session s) async {
    await store.writeSession(s);
    await _open(s);
    notifications.requestPermission();
    notifyListeners();
  }

  Future<void> _open(Session s) async {
    session = s;
    data = await store.readUserData(s);
    if (s.mode == AccountMode.cloud) {
      sync.saveProfile(s).catchError((_) {});
      await _loadWatch(s);
      _startSync();
      startPush();
      _loadRewardsCloud(s);
      _loadPrefsCloud(s);
    }
    if (adsFirstSeen == 0) {
      adsFirstSeen = DateTime.now().millisecondsSinceEpoch;
      _writeSettings().catchError((_) {});
    }
    _startAds();
    _markOpening();
  }

  Future<void> _loadWatch(Session s) async {
    watch = await GroupWatchState.load();
    if (watch.uid != s.key) watch = GroupWatchState(uid: s.key);
    watch.groups = {for (final g in data.groups) g.id: g.name};
    await watch.save();
    await scheduleGroupWatch(_watchNeeded);
  }

  bool get _watchNeeded => watch.enabled && watch.groups.isNotEmpty;

  Future<void> _watchChain = Future.value();

  bool get groupAlerts => watch.enabled;

  Future<void> setGroupAlerts(bool on) async {
    watch.enabled = on;
    notifyListeners();
    await watch.save();
    await scheduleGroupWatch(_watchNeeded);
    if (on) notifications.requestPermission();
  }

  Future<void> _checkGroupActivity(String bookId, List<Recipe> remote, Set<String> existedBefore) async {
    final s = session;
    if (s == null || !isCloud) return;
    final fresh = await GroupWatchState.load();
    if (fresh.uid == s.key) {
      watch.seen = fresh.seen;
      watch.known = fresh.known;
    }
    final since = watch.seen[bookId];
    var maxTs = since ?? 0;
    for (final r in remote) {
      if (r.updatedAt > maxTs) maxTs = r.updatedAt;
    }
    Future<void> markSeen(int ts) async {
      watch.seen[bookId] = ts;
      for (final r in remote) {
        if (!r.deleted) watch.remember(r.id);
      }
      await watch.save();
    }

    // Prima volta: si prende nota di quello che c'è, senza avvisi.
    if (since == null) return markSeen(remote.isEmpty ? DateTime.now().millisecondsSinceEpoch : maxTs);
    if (maxTs <= since) return;
    final acts = findActivities(
      groupName: data.groupById(bookId)?.name ?? tr('family.defaultName'),
      me: s.key,
      myName: s.displayName,
      since: since,
      remote: remote,
      existed: (id) => existedBefore.contains(id) || watch.known.contains(id),
    );
    await markSeen(maxTs);
    if (watch.enabled && acts.isNotEmpty) await showActivities(notifications, acts);
  }

  Future<void> startPush() async {
    final s = session;
    if (s == null || s.mode != AccountMode.cloud || !auth.cloudAvailable) return;
    await push.start(s.key, onForeground: notifications.showRemote);
    notifyListeners();
  }

  Future<void> logout() async {
    sync.stop();
    _stopPrefs();
    await scheduleGroupWatch(false);
    watch = GroupWatchState();
    await watch.save();
    _retry?.cancel();
    if (isCloud) await push.stop();
    await auth.logout(session);
    await store.writeSession(null);
    session = null;
    data = UserData();
    syncStatus = SyncStatus.off;
    notifyListeners();
  }

  Future<bool> deleteCloudAccount() async {
    final s = session;
    if (s == null || !isCloud) return true;
    sync.stop();
    _stopPrefs();
    _retry?.cancel();
    await push.stop();
    try {
      await sync.deleteAllData(s, List.of(data.groups));
    } catch (_) {
      _startSync();
      startPush();
      rethrow;
    }
    var complete = true;
    try {
      await auth.deleteCloudAccount();
    } on AuthException {
      complete = false;
    }
    for (final r in data.recipes) {
      for (final p in r.photoIds) {
        await photos.delete(p);
      }
    }
    await store.deleteUserData(s);
    await logout();
    return complete;
  }

  Future<void> _persist() async {
    final s = session;
    if (s == null) return;
    await store.writeUserData(s, data);
  }

  // ---- Salvataggio ricette ----

  Future<String> addPhoto(Uint8List bytes) => photos.add(bytes);

  Future<void> saveRecipe(Recipe r) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final me = session;
    r.updatedAt = now;
    r.updatedBy = me?.displayName ?? '';
    r.updatedByUid = me?.key ?? '';
    final existing = recipeById(r.id);
    if (existing == null) {
      if (r.createdBy.isEmpty) r.createdBy = me?.key ?? '';
      if (r.createdByName.isEmpty) r.createdByName = me?.displayName ?? '';
      if (r.createdAt == 0) r.createdAt = now;
    }
    if (r.bookId == data.personalBookId) r.bookId = null;
    r.ingredients.removeWhere((i) => i.isEmpty);
    r.steps.removeWhere((s) => s.isEmpty);

    final i = data.recipes.indexWhere((x) => x.id == r.id);
    if (i >= 0) {
      final old = data.recipes[i];
      for (final p in old.photoIds.difference(r.photoIds)) {
        await photos.delete(p);
        _deleteCloudPhoto(old, p);
      }
    }
    if (i >= 0 && data.recipes[i].bookId != r.bookId && isCloud) {
      // Spostata in un altro ricettario: lapide nel vecchio, copia nel nuovo.
      final old = data.recipes[i];
      final tomb = _tombstone(old, now);
      data.recipes[i] = tomb;
      _pushIfCloud(tomb);
      for (final p in r.photoIds) {
        _deleteCloudPhoto(old, p);
      }
      final moved = r.copy()..id = newId();
      data.recipes.add(moved);
      if (favRecipes.remove(old.id)) {
        favRecipes.add(moved.id);
        _writeSettings().catchError((_) {});
      }
      r = moved;
    } else if (i >= 0) {
      data.recipes[i] = r;
    } else {
      data.recipes.add(r);
    }
    await _persist();
    _pushIfCloud(r);
    notifyListeners();
  }

  Recipe _tombstone(Recipe r, int now) =>
      r.tombstone(at: now, by: session?.displayName ?? '', byUid: session?.key ?? '');

  Future<void> deleteRecipe(String id) async {
    final i = data.recipes.indexWhere((x) => x.id == id);
    if (i < 0) return;
    final r = data.recipes[i];
    for (final p in r.photoIds) {
      await photos.delete(p);
      _deleteCloudPhoto(r, p);
    }
    final tomb = _tombstone(r, DateTime.now().millisecondsSinceEpoch);
    data.recipes[i] = tomb;
    await _persist();
    _pushIfCloud(tomb);
    notifyListeners();
  }

  Future<void> moveRecipe(String id, String? bookId) async {
    final r = recipeById(id);
    if (r == null) return;
    await saveRecipe(r.copy()..bookId = bookId);
  }

  /// Duplica una ricetta (per esempio da un gruppo tra le proprie).
  Future<Recipe?> duplicateRecipe(Recipe src, String? bookId) async {
    final c = Recipe.fromJson(src.toJson())
      ..id = newId()
      ..bookId = bookId
      ..createdBy = ''
      ..createdByName = ''
      ..createdAt = 0;
    final map = <String, String>{};
    Future<String?> clone(String? p) async {
      if (p == null || p.isEmpty) return null;
      if (map.containsKey(p)) return map[p];
      final b = await photos.load(p, bookId: bookOf(src));
      if (b == null) return null;
      return map[p] = await photos.add(b);
    }

    c.coverPhoto = await clone(src.coverPhoto);
    for (final s in c.steps) {
      final out = <String>[];
      for (final p in s.photos) {
        final n = await clone(p);
        if (n != null) out.add(n);
      }
      s.photos = out;
    }
    await saveRecipe(c);
    return c;
  }

  void _deleteCloudPhoto(Recipe r, String photoId) {
    final book = bookOf(r);
    if (!isCloud || book == null) return;
    data.uploaded.remove('$book/$photoId');
    sync.deletePhoto(book, photoId);
  }

  Future<void> _uploadPhotos(String book, Recipe r) async {
    for (final p in r.photoIds) {
      final key = '$book/$p';
      if (data.uploaded.contains(key)) continue;
      final bytes = await photos.read(p);
      if (bytes == null) continue;
      data.uploaded.add(key);
      sync.uploadPhoto(book, p, r.id, bytes).catchError((_) {
        data.uploaded.remove(key);
      });
    }
  }

  void _pushIfCloud(Recipe r) {
    final book = bookOf(r);
    if (!isCloud || book == null) return;
    _pushTo(book, r);
  }

  void _pushTo(String book, Recipe r) {
    _uploadPhotos(book, r).whenComplete(() {
      sync.push(book, r);
      _persist();
    });
  }

  // ---- Impostazioni ----

  Future<void> updateTheme(ThemeSettings t) async {
    theme = t;
    notifyListeners();
    await _writeSettings();
  }

  Future<void> setSortNewestFirst(bool on) async {
    sortNewestFirst = on;
    notifyListeners();
    await _writeSettings();
  }

  Future<void> _writeSettings() => store.writeSettings({
        ...theme.toJson(),
        if (langPref != null) 'lang': langPref,
        'sortNewest': sortNewestFirst,
        'favRecipes': favRecipes.toList(),
        'favGroups': favGroups.toList(),
        if (startOnFavorites) 'start': 'plan',
        if (purchasedPro) 'pro': true,
        if (devPro) 'devPro': true,
        if (devPro && devProVersion != null) 'devProVersion': devProVersion,
        'adsFirstSeen': adsFirstSeen,
        'adsLastShown': adsLastShown,
        'adsDay': adsDay,
        'adsDayCount': adsDayCount,
        if (pcCodeId != null) 'pcCodeId': pcCodeId,
        'prefsAt': prefsAt,
        'deviceId': deviceId,
      }).then((_) => _prefsChanged());

  // ---- Impostazioni sull'account (come MyFleetManager 2.7) ----
  // Tema, lingua, ordine, preferiti e pagina iniziale si salvano in `users/{uid}.prefs` e si ritrovano su
  // ogni dispositivo. Il telefono comanda: il PC adotta quelle del telefono e non le sovrascrive.

  int prefsAt = 0;
  String deviceId = '';
  String? _prefsSent;
  Timer? _prefsTimer;
  bool _prefsLoading = false;
  bool _prefsReady = false;
  bool _cloudPrefsMobile = false;
  StreamSubscription<Map<String, dynamic>?>? _prefsSub;
  Future<void> _prefsChain = Future.value();

  Map<String, dynamic> _prefsJson() => {
        'theme': theme.toJson(),
        'lang': langPref,
        'sortNewest': sortNewestFirst,
        'favRecipes': (favRecipes.toList()..sort()),
        'favGroups': (favGroups.toList()..sort()),
        'start': startOnFavorites ? 'plan' : 'recipes',
        'from': isMobile ? 'mobile' : platformName,
        'device': deviceId,
        'langEff': L10n.code,
      };

  void _prefsChanged() {
    final s = session;
    if (_prefsLoading || !_prefsReady || s == null || s.mode != AccountMode.cloud) return;
    if (!isMobile && _cloudPrefsMobile) return;
    final now = jsonEncode(_prefsJson());
    if (now == _prefsSent) return;
    _prefsTimer?.cancel();
    _prefsTimer = Timer(const Duration(seconds: 3), () async {
      if (!identical(session, s)) return;
      final body = jsonEncode(_prefsJson());
      if (body == _prefsSent) return;
      prefsAt = DateTime.now().millisecondsSinceEpoch;
      try {
        await sync.savePrefs(s.key, {..._prefsJson(), 'at': prefsAt});
        _prefsSent = body;
        await _writeSettings();
      } catch (_) {}
    });
  }

  void _loadPrefsCloud(Session s) {
    _prefsSub?.cancel();
    _prefsSub = sync.watchPrefs(s.key).listen((p) {
      if (identical(session, s)) _prefsChain = _prefsChain.then((_) => _applyCloudPrefs(s, p)).catchError((_) {});
    }, onError: (_) {});
  }

  void _stopPrefs() {
    _prefsSub?.cancel();
    _prefsSub = null;
    _prefsTimer?.cancel();
    _prefsReady = false;
    _cloudPrefsMobile = false;
    _prefsSent = null;
  }

  Future<void> _applyCloudPrefs(Session s, Map<String, dynamic>? p) async {
    try {
      if (!identical(session, s)) return;
      _prefsReady = true;
      _cloudPrefsMobile = p?['from'] == 'mobile';
      if (p == null) {
        _prefsChanged();
        return;
      }
      final at = (p['at'] as num?)?.toInt() ?? 0;
      final own = p['device'] == deviceId;
      final apply =
          !own && (isMobile ? at > prefsAt && _cloudPrefsMobile : (_cloudPrefsMobile ? at != prefsAt : at > prefsAt));
      if (!apply) {
        _prefsChanged();
        return;
      }
      _prefsLoading = true;
      try {
        final t = p['theme'];
        if (t is Map) {
          try {
            theme = ThemeSettings.fromJson(Map<String, dynamic>.from(t));
          } catch (_) {}
        }
        var lang = p['lang'] is String ? p['lang'] as String : null;
        if (lang == null && !isMobile && p['langEff'] is String) lang = p['langEff'] as String;
        if (lang != langPref) {
          langPref = lang;
          await L10n.load(L10n.resolve(lang));
        }
        if (p['sortNewest'] is bool) sortNewestFirst = p['sortNewest'] as bool;
        Set<String> ids(Object? v) => {if (v is List) for (final e in v) '$e'};
        if (p['favRecipes'] is List) favRecipes = ids(p['favRecipes']);
        if (p['favGroups'] is List) favGroups = ids(p['favGroups']);
        if (p['start'] is String) startOnFavorites = p['start'] == 'plan';
        prefsAt = at;
        _prefsSent = jsonEncode(_prefsJson());
        await _writeSettings();
        notifyListeners();
      } finally {
        _prefsLoading = false;
      }
    } catch (_) {}
  }

  // ---- Codice per il PC (solo Pro, come MyFleetManager 2.7) ----

  String? pcCodeId;

  Future<PcCode> newPcCode() async {
    final c = await auth.createPcCode(previousId: pcCodeId);
    pcCodeId = c.id;
    await _writeSettings();
    notifyListeners();
    return c;
  }

  Future<void> revokePcCode() async {
    await auth.revokePcCode(pcCodeId);
    pcCodeId = null;
    await _writeSettings();
    notifyListeners();
  }

  // ---- Preferiti ----

  /// Nei preferiti da sola o perché il suo gruppo è tra i preferiti.
  bool isFavorite(Recipe r) => favRecipes.contains(r.id) || (r.bookId != null && favGroups.contains(r.bookId));

  List<Recipe> get favoriteRecipes => sortedForList(recipes.where(isFavorite));

  Future<void> toggleFavorite(Recipe r) async {
    if (!favRecipes.remove(r.id)) favRecipes.add(r.id);
    notifyListeners();
    await _writeSettings();
  }

  Future<void> toggleFavoriteGroup(String groupId) async {
    if (!favGroups.remove(groupId)) favGroups.add(groupId);
    notifyListeners();
    await _writeSettings();
  }

  Future<void> setStartOnFavorites(bool on) async {
    startOnFavorites = on;
    notifyListeners();
    await _writeSettings();
  }

  Future<void> setLanguage(String? code) async {
    langPref = code;
    await L10n.load(L10n.resolve(code));
    notifyListeners();
    await _writeSettings();
    try {
      await notifications.refreshChannels();
    } catch (_) {}
  }

  /// Passa da un account locale a uno online, portando con sé le ricette.
  Future<int> switchToCloud(Session cloud, {required bool bringRecipes}) async {
    final old = session;
    final oldData = data;
    final target = await store.readUserData(cloud);
    var copied = 0;
    if (bringRecipes && old != null && old.mode == AccountMode.local) {
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final r in oldData.recipes.where((r) => !r.deleted)) {
        if (target.recipes.any((x) => x.id == r.id)) continue;
        target.recipes.add(r.copy()
          ..bookId = null
          ..updatedAt = now
          ..updatedBy = cloud.displayName
          ..updatedByUid = cloud.key
          ..createdBy = cloud.key
          ..createdByName = cloud.displayName);
        copied++;
      }
    }
    await store.writeUserData(cloud, target);
    sync.stop();
    _retry?.cancel();
    syncStatus = SyncStatus.off;
    await store.writeSession(cloud);
    await _open(cloud);
    notifications.requestPermission();
    notifyListeners();
    return copied;
  }

  // ---- Sincronizzazione ----

  Future<void> retrySync() async {
    if (!isCloud) return;
    if (!push.registered) startPush();
    await _startSync();
  }

  Future<void> _startSync() async {
    final s = session;
    if (s == null || !auth.cloudAvailable) return;
    _retry?.cancel();
    syncStatus = SyncStatus.connecting;
    notifyListeners();
    if (data.personalBookId == null) {
      try {
        data.personalBookId = await sync.ensurePersonal(s);
        await _persist();
      } catch (_) {
        syncStatus = SyncStatus.offline;
        notifyListeners();
        _retry = Timer(const Duration(minutes: 1), _startSync);
        return;
      }
    }
    _listen();
  }

  void _listen() {
    final s = session;
    final personal = data.personalBookId;
    if (s == null || personal == null) return;
    sync.start(
      session: s,
      personalId: personal,
      localRecipes: (bookId) => data.recipes.where((r) => bookOf(r) == bookId).toList(),
      onRecipes: _mergeRemote,
      onGroups: _onGroups,
      pushRecipe: _pushTo,
      onMenus: _mergeMenus,
      onError: (e) {
        debugPrint('Gruppi: ascolto interrotto ($e), riprovo tra 30 s');
        syncStatus = SyncStatus.offline;
        notifyListeners();
        _retry?.cancel();
        _retry = Timer(const Duration(seconds: 30), _startSync);
      },
    );
  }

  void _onGroups(List<FamilyGroup> groups) {
    data.groups = groups;
    if (isCloud) {
      final names = {for (final g in groups) g.id: g.name};
      final had = _watchNeeded;
      watch.groups = names;
      watch.seen.removeWhere((k, _) => !names.containsKey(k));
      watch.save();
      if (had != _watchNeeded) scheduleGroupWatch(_watchNeeded);
    }
    final valid = {data.personalBookId, ...groups.map((g) => g.id)};
    final gone = data.recipes.where((r) => r.bookId != null && !valid.contains(r.bookId)).toList();
    for (final r in gone) {
      for (final p in r.photoIds) {
        photos.delete(p);
      }
      data.recipes.remove(r);
    }
    data.uploaded.removeWhere((k) => !valid.contains(k.split('/').first));
    // Menù di gruppi da cui si è usciti.
    data.plan.events.removeWhere((e) => e.bookId != null && !valid.contains(e.bookId));
    syncStatus = SyncStatus.online;
    _persist();
    notifyListeners();
  }

  void _mergeRemote(String bookId, List<Recipe> remote, bool fromServer) {
    var changed = false;
    final personal = bookId == data.personalBookId;
    if (!personal) {
      final existed = data.recipes.where((r) => !r.deleted).map((r) => r.id).toSet();
      final copy = List.of(remote);
      _watchChain = _watchChain.then((_) => _checkGroupActivity(bookId, copy, existed)).catchError((_) {});
    }
    // Una data di modifica nel futuro (orologio sbagliato o scritta apposta) bloccherebbe le modifiche degli
    // altri: oltre un giorno avanti si considera "adesso".
    final limit = DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch;
    for (final r in remote) {
      if (r.updatedAt > limit) r.updatedAt = DateTime.now().millisecondsSinceEpoch;
      r.bookId = personal ? null : bookId;
      final i = data.recipes.indexWhere((x) => x.id == r.id);
      if (i < 0) {
        data.recipes.add(r);
        changed = true;
      } else if (r.updatedAt > data.recipes[i].updatedAt) {
        for (final p in data.recipes[i].photoIds.difference(r.photoIds)) {
          photos.delete(p);
        }
        data.recipes[i] = r;
        changed = true;
      } else {
        continue;
      }
      for (final p in r.photoIds) {
        data.uploaded.add('$bookId/$p');
      }
    }
    if (fromServer && syncStatus != SyncStatus.online) {
      syncStatus = SyncStatus.online;
      changed = true;
    }
    if (changed) {
      _persist();
      notifyListeners();
    }
  }

  // ---- Gruppi ----

  Future<FamilyGroup> createGroup(String name) async => _addGroup(await sync.createGroup(session!, name));

  Future<FamilyGroup> joinGroup(String code) async => _addGroup(await sync.joinGroup(session!, code));

  Future<FamilyGroup> _addGroup(FamilyGroup g) async {
    if (data.groupById(g.id) == null) data.groups.add(g);
    await _persist();
    notifyListeners();
    return g;
  }

  Future<void> leaveGroup(String id) async {
    await sync.leaveGroup(session!, id);
    _onGroups(data.groups.where((g) => g.id != id).toList());
  }

  Future<void> deleteGroup(String id) async {
    await sync.deleteGroup(id);
    _onGroups(data.groups.where((g) => g.id != id).toList());
  }

  Future<void> removeMember(String groupId, String uid) => sync.removeMember(groupId, uid);

  Future<void> setRole(FamilyGroup g, String uid, GroupRole role) async {
    await sync.setRole(g.id, uid, role);
    g.admins.remove(uid);
    g.viewers.remove(uid);
    if (role == GroupRole.admin) g.admins.add(uid);
    if (role == GroupRole.viewer) g.viewers.add(uid);
    await _persist();
    notifyListeners();
  }

  Future<void> renameGroup(String id, String name) async {
    await sync.renameGroup(id, name);
    data.groupById(id)?.name = name;
    await _persist();
    notifyListeners();
  }

  // ---- Backup ----

  /// Copia sul telefono di tutte le ricette visibili (mie e dei gruppi), con le foto e i preferiti, in un
  /// `.zip` scritto una foto alla volta (si tengono le ultime [BackupService.keep]); null se non riesce.
  Future<File?> backupNow([String reason = 'manual', File? protect]) async {
    final s = session;
    if (s == null) return null;
    try {
      return await BackupService.saveZip(
        s.storageKey,
        recipes: data.recipes.where((r) => !r.deleted).toList(),
        favorites: Set<String>.of(favRecipes),
        plan: data.plan,
        reason: reason,
        at: DateTime.now(),
        photo: (r, p) => photos.load(p, bookId: bookOf(r)).timeout(const Duration(seconds: 30)),
        protect: protect,
      );
    } catch (_) {
      return null;
    }
  }

  /// La stessa ricetta con un altro id (dopo uno spostamento): stesso autore, data di creazione e titolo.
  Recipe? _twinOf(Recipe b) {
    if (b.createdAt == 0) return null;
    for (final r in data.recipes) {
      if (r.deleted || r.id == b.id) continue;
      if (r.createdAt == b.createdAt && r.createdBy == b.createdBy && r.title.trim() == b.title.trim()) return r;
    }
    return null;
  }

  /// Riporta le ricette del backup com'erano allora; quelle aggiunte dopo restano. Le ricette di gruppi
  /// che non ci sono più tornano tra le mie; quelle dei gruppi in cui si è in sola lettura si saltano.
  Future<int> restoreBackup(BackupData b, {File? from}) async {
    await backupNow('restore', from);
    var n = 0;
    final seen = <String>{};
    for (final src in b.recipes) {
      if (!seen.add(src.id)) continue;
      var old = data.recipes.where((x) => x.id == src.id).firstOrNull;
      // Spostata in un altro ricettario dopo il backup: qui c'è solo la lapide, la ricetta vive con un id nuovo.
      if (old == null || old.deleted) old = _twinOf(src) ?? old;
      String? book = src.bookId;
      if (book == data.personalBookId || (book != null && data.groupById(book) == null)) book = null;
      if (old != null && !old.deleted) book = isPersonal(old) ? null : old.bookId;
      if (!canAddTo(book)) continue;
      for (final p in src.photoIds) {
        if (await photos.exists(p)) continue;
        final bytes = await b.photo(p);
        if (bytes != null) await photos.put(p, bytes);
      }
      final r = src.copy()
        ..id = old != null && !old.deleted ? old.id : src.id
        ..bookId = book
        ..deleted = false;
      // Tra le mie (anche da un backup di un altro account o di quello senza registrazione): diventa mia.
      if (book == null && session != null) {
        r.createdBy = session!.key;
        if (r.createdByName.isEmpty) r.createdByName = session!.displayName;
      }
      try {
        await saveRecipe(r);
        if (b.favorites.contains(src.id)) favRecipes.add(r.id);
        n++;
      } catch (_) {}
    }
    // Pianificazione: si riprendono i giorni che oggi sono vuoti (quelli già pianificati restano come sono).
    final plan = b.plan;
    if (plan != null) {
      for (final d in plan.days.entries) {
        if (data.plan.days.containsKey(d.key)) continue;
        data.plan.days[d.key] = {for (final m in d.value.entries) m.key: List.of(m.value)};
      }
      data.plan.extraMeals.addAll(plan.extraMeals);
      // Menù degli eventi: si riprendono quelli che non ci sono.
      final have = {for (final e in data.plan.events) e.id};
      data.plan.events.addAll(plan.events.where((e) => !have.contains(e.id)));
      data.plan.eventsMade.addAll(plan.eventsMade);
      await _persist();
    }
    if (n > 0 || plan != null) {
      await _writeSettings();
      notifyListeners();
    }
    return n;
  }

  // ---- Pianificazione dei pasti ----

  MealPlan get plan => data.plan;

  Future<void> _savePlan() async {
    notifyListeners();
    await _persist();
  }

  /// Settimane della prova gratuita della pianificazione (senza Pro).
  static const int trialWeeks = 2;

  static String _weekKey(String day) {
    final d = DateTime.tryParse(day);
    return d == null ? day : planDay(weekStart(d));
  }

  /// Si può pianificare la settimana che inizia il lunedì [start]: con Pro sempre; senza, nelle settimane
  /// della prova (al massimo [trialWeeks], scelte da chi la usa).
  bool canPlanWeek(DateTime start) {
    if (isPro) return true;
    final key = planDay(weekStart(start));
    return data.plan.trialWeeks.contains(key) || data.plan.trialWeeks.length < trialWeeks;
  }

  int get trialWeeksUsed => data.plan.trialWeeks.length;

  Future<void> planAdd(String day, Meal meal, PlanEntry e) {
    final d = DateTime.tryParse(day);
    if (d != null && !canPlanWeek(d)) return Future.value();
    if (!isPro) data.plan.trialWeeks.add(_weekKey(day));
    data.plan.add(day, meal, e);
    return _savePlan();
  }

  Future<void> planRemove(String day, Meal meal, int index) {
    data.plan.remove(day, meal, index);
    return _savePlan();
  }

  Future<void> planSetServings(String day, Meal meal, int index, int servings) {
    final l = data.plan.days[day]?[meal];
    if (l != null && index >= 0 && index < l.length) l[index].servings = servings.clamp(1, 99);
    return _savePlan();
  }

  /// Chi prepara la ricetta [id] (o una portata del menù) della voce [index]; '' toglie il nome.
  Future<void> planSetCook(String day, Meal meal, int index, String id, String name) {
    final l = data.plan.days[day]?[meal];
    if (l != null && index >= 0 && index < l.length) l[index].setCook(id, name);
    return _savePlan();
  }

  // ---- Menù degli eventi ----

  /// Menù degli eventi: prima i prossimi (dal più vicino), poi quelli senza data, infine i passati.
  List<MenuEvent> get events {
    final today = planDay(DateTime.now());
    int rank(MenuEvent e) => e.date.isEmpty ? 1 : (e.date.compareTo(today) >= 0 ? 0 : 2);
    return [...data.plan.events]..sort((a, b) {
        final r = rank(a).compareTo(rank(b));
        if (r != 0) return r;
        return rank(a) == 2 ? b.date.compareTo(a.date) : a.date.compareTo(b.date);
      });
  }

  MenuEvent? eventById(String id) => data.plan.events.where((e) => e.id == id).firstOrNull;

  /// Menù che si possono creare senza Pro (una volta sola: eliminarli non libera posti).
  static const int freeEvents = 3;

  int get eventsMadeCount => data.plan.eventsMade.length;

  /// Menù creabili senza Pro: 3, poi 5 con il secondo livello della pubblicità.
  int get eventLimit => freeEvents + AdsRules.extraEvents(data.rewardLevel);

  bool get canCreateEvent => isPro || eventsMadeCount < eventLimit;

  /// Il menù si può modificare (in un gruppo serve un ruolo che non sia «solo lettura»).
  bool canEditEvent(MenuEvent e) => e.bookId == null || canAddTo(e.bookId);

  /// Salva il menù (nuovo o modificato); se è di un gruppo lo manda anche al gruppo. Se prima era in un
  /// altro gruppo, lì viene tolto. Restituisce false se è nuovo e senza Pro non si può creare.
  Future<bool> saveEvent(MenuEvent e) async {
    final i = data.plan.events.indexWhere((x) => x.id == e.id);
    if (i < 0 && !data.plan.eventsMade.contains(e.id)) {
      if (!canCreateEvent) return false;
      data.plan.eventsMade.add(e.id);
    }
    if (!canEditEvent(e)) return false;
    e.updatedAt = DateTime.now().millisecondsSinceEpoch;
    if (e.createdByName.isEmpty) e.createdByName = session?.displayName ?? '';
    // Copia aggiornata delle ricette nei piatti (per chi non le ha).
    for (final d in e.dishes) {
      final r = d.recipeId == null ? null : recipeById(d.recipeId!);
      if (r != null && canOpen(r)) d.copyFrom(r);
    }
    final old = i < 0 ? null : data.plan.events[i];
    i < 0 ? data.plan.events.add(e) : data.plan.events[i] = e;
    if (isCloud) {
      if (old?.bookId != null && old!.bookId != e.bookId) sync.deleteMenu(old.bookId!, e.id);
      if (e.bookId != null) _pushMenu(e);
    }
    await _savePlan();
    return true;
  }

  Future<void> deleteEvent(String id) {
    final e = eventById(id);
    if (e != null && e.bookId != null && isCloud) sync.deleteMenu(e.bookId!, id);
    unsyncedEvents.remove(id);
    data.plan.events.removeWhere((x) => x.id == id);
    return _savePlan();
  }

  /// Menù ricevuto (QR): si aggiunge come nuovo, solo su questo telefono; non conta tra quelli creati.
  Future<MenuEvent> receiveEvent(MenuEvent e) async {
    final copy = MenuEvent.fromJson({...e.toJson(), 'id': newId()})!..bookId = null;
    copy.updatedAt = DateTime.now().millisecondsSinceEpoch;
    data.plan.events.add(copy);
    await _savePlan();
    return copy;
  }

  /// Menù di gruppo che il server ha rifiutato: restano sul telefono, segnati «non sincronizzato».
  final Set<String> unsyncedEvents = {};

  bool isUnsynced(MenuEvent e) => unsyncedEvents.contains(e.id);

  void _pushMenu(MenuEvent e) {
    final bookId = e.bookId;
    if (bookId == null) return;
    sync.pushMenu(bookId, e).then((ok) {
      final changed = ok ? unsyncedEvents.remove(e.id) : unsyncedEvents.add(e.id);
      if (changed) notifyListeners();
    });
  }

  /// Riprova a mandare al gruppo un menù non sincronizzato.
  void retryEvent(MenuEvent e) {
    unsyncedEvents.remove(e.id);
    notifyListeners();
    _pushMenu(e);
  }

  @visibleForTesting
  void debugMergeMenus(String bookId, List<MenuEvent> remote) => _mergeMenus(bookId, remote);

  /// Menù di un gruppo arrivati dal server: sostituiscono quelli del gruppo che ci sono sul telefono,
  /// tranne quelli non sincronizzati (il server non li ha: si perderebbero).
  void _mergeMenus(String bookId, List<MenuEvent> remote) {
    final keep = data.plan.events.where((e) => e.bookId == bookId && unsyncedEvents.contains(e.id)).toList();
    data.plan.events.removeWhere((e) => e.bookId == bookId);
    data.plan.events.addAll(remote.where((r) => !keep.any((k) => k.id == r.id)));
    data.plan.events.addAll(keep);
    for (final r in remote) {
      if (!keep.any((k) => k.id == r.id)) unsyncedEvents.remove(r.id);
    }
    notifyListeners();
    _persist();
  }

  /// Nomi già usati per chi prepara (eventi e pianificazione), da riproporre.
  List<String> get knownCooks {
    final s = {...data.plan.cooks, for (final e in data.plan.events) ...e.cooks};
    return s.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  /// Colazione e spuntini in più (pranzo e cena ci sono sempre).
  Future<void> setExtraMeal(Meal meal, bool on) {
    if (baseMeals.contains(meal)) return Future.value();
    on ? data.plan.extraMeals.add(meal) : data.plan.extraMeals.remove(meal);
    return _savePlan();
  }

  /// Svuota i 7 giorni dal lunedì [start].
  Future<void> planClearWeek(DateTime start) {
    for (var i = 0; i < 7; i++) {
      data.plan.days.remove(planDay(start.add(Duration(days: i))));
    }
    return _savePlan();
  }

  /// Aggiunge le voci (per esempio da un file Excel); i pasti in più usati si attivano.
  /// Senza Pro si importano solo le settimane della prova; restituisce le voci saltate.
  Future<int> planImport(List<({String day, Meal meal, PlanEntry entry})> entries) async {
    var skipped = 0;
    for (final e in entries) {
      // Già nel piano (stesso giorno, pasto e ricetta, per esempio reimportando lo stesso file): si salta.
      if (data.plan.entries(e.day, e.meal).any((x) => x.recipeId == e.entry.recipeId)) continue;
      final d = DateTime.tryParse(e.day);
      if (d == null || !canPlanWeek(d)) {
        skipped++;
        continue;
      }
      if (!isPro) data.plan.trialWeeks.add(_weekKey(e.day));
      data.plan.add(e.day, e.meal, e.entry);
      if (!baseMeals.contains(e.meal)) data.plan.extraMeals.add(e.meal);
    }
    await _savePlan();
    return skipped;
  }

  // ---- Pubblicità (versione gratuita, come MyFleetManager) ----

  bool get rewardsAvailable => AdsService.supported && !isPro && session != null;

  int get rewardLevel => data.rewardLevel;

  int get rewardProgress => data.rewardProgress;

  /// Categoria da scegliere: primo livello raggiunto ma categoria non ancora scelta.
  bool get rewardCategoryPending => !isPro && data.rewardLevel >= 1 && data.rewardCategory == null;

  /// Categorie che si possono sbloccare con il primo livello (non quelle di base, non i vecchi menù).
  List<RecipeCategory> get rewardCategoryCandidates =>
      [for (final c in RecipeCategory.values) if (!freeCategories.contains(c) && c != RecipeCategory.menu) c];

  /// Guarda un video con premio. Esiti: 'none' (niente da sbloccare), 'notReady', 'noReward' (interrotto),
  /// 'counted' (contato), 'unlocked' (nuovo livello).
  Future<String> watchRewardAd() async {
    if (!rewardsAvailable || data.rewardLevel >= AdsRules.maxLevel) return 'none';
    final ads = AdsService.instance;
    if (!ads.rewardedReady) {
      ads.reloadRewarded();
      return 'notReady';
    }
    final earned = await ads.showRewarded();
    if (!earned) return 'noReward';
    return addReward();
  }

  /// Conta un video guardato fino in fondo (separato per i test).
  Future<String> addReward() async {
    final before = data.rewardLevel;
    final r = AdsRules.afterReward(data.rewardLevel, data.rewardProgress);
    data.rewardLevel = r.level;
    data.rewardProgress = r.progress;
    notifyListeners();
    await _persist();
    _saveRewardsCloud();
    return r.level > before ? 'unlocked' : 'counted';
  }

  /// Sceglie (una volta sola) la categoria sbloccata con il primo livello.
  Future<bool> chooseRewardCategory(RecipeCategory c) async {
    if (data.rewardLevel < 1 || data.rewardCategory != null || !rewardCategoryCandidates.contains(c)) return false;
    data.rewardCategory = c;
    notifyListeners();
    await _persist();
    _saveRewardsCloud();
    return true;
  }

  void _saveRewardsCloud() {
    final s = session;
    if (s == null || !isCloud) return;
    sync.saveRewards(s.key, data.rewardLevel, data.rewardProgress, data.rewardCategory?.name).catchError((_) {});
  }

  /// Con l'account online i premi valgono su tutti i telefoni: vince chi ne ha di più.
  Future<void> _loadRewardsCloud(Session s) async {
    try {
      final c = await sync.readRewards(s.key);
      if (!identical(session, s)) return;
      final local = data.rewardLevel * AdsRules.adsPerLevel + data.rewardProgress;
      final cloud = c.level * AdsRules.adsPerLevel + c.progress;
      var changed = false;
      if (cloud > local) {
        data.rewardLevel = c.level.clamp(0, AdsRules.maxLevel);
        data.rewardProgress = c.progress;
        changed = true;
      }
      final cat = RecipeCategory.values.asNameMap()[c.category];
      if (data.rewardCategory == null && cat != null) {
        data.rewardCategory = cat;
        changed = true;
      }
      if (changed) {
        notifyListeners();
        await _persist();
      }
      if (local > cloud || (c.category == null && data.rewardCategory != null)) _saveRewardsCloud();
    } catch (_) {}
  }

  int adsFirstSeen = 0;
  int adsLastShown = 0;
  int adsDay = 0;
  int adsDayCount = 0;

  int get adsShownToday => adsDay == AdsRules.dayKey(DateTime.now()) ? adsDayCount : 0;

  bool get adsAllowed =>
      AdsService.supported &&
      AdsRules.allowed(
        hasSession: session != null,
        pro: isPro,
        locked: false,
        firstSeen: adsFirstSeen,
        lastShown: adsLastShown,
        now: DateTime.now(),
        shownToday: adsShownToday,
      );

  bool get adsPrivacyOption => AdsService.supported && !isPro && AdsService.instance.privacyRequired;

  void _startAds() {
    if (!AdsService.supported || session == null || isPro) return;
    AdsService.instance.onChanged = notifyListeners;
    AdsService.instance.start();
    if (data.rewardLevel < AdsRules.maxLevel) AdsService.instance.preloadRewarded();
  }

  /// Dopo quanto tempo fuori dall'app il ritorno conta come una nuova apertura (con la pubblicità).
  static const Duration restartAfter = Duration(minutes: 20);
  static const Duration _openingValid = Duration(minutes: 2);
  DateTime? _openingAt;
  DateTime? _awaySince;

  void _markOpening() {
    _openingAt = DateTime.now();
    maybeShowAd();
  }

  /// Mostra la pagina della pubblicità all'apertura, se le regole lo permettono.
  void maybeShowAd() {
    final at = _openingAt;
    if (at == null) return;
    if (DateTime.now().difference(at) > _openingValid) {
      _openingAt = null;
      return;
    }
    if (!adsAllowed) {
      if (session != null && !isPro) _startAds();
      return;
    }
    _openingAt = null;
    AdsService.instance.showWhenReady(() {
      final now = DateTime.now();
      adsLastShown = now.millisecondsSinceEpoch;
      adsDayCount = adsShownToday + 1;
      adsDay = AdsRules.dayKey(now);
      _writeSettings().catchError((_) {});
    });
  }

  /// L'app va in secondo piano (non per colpa di un annuncio a schermo intero).
  void onAway() {
    if (AdsService.instance.showing) return;
    _awaySince ??= DateTime.now();
  }

  /// L'app torna in primo piano: dopo [restartAfter] fuori conta come una nuova apertura.
  void onBack() {
    final since = _awaySince;
    _awaySince = null;
    if (since != null && DateTime.now().difference(since) >= restartAfter && session != null) _markOpening();
  }
}

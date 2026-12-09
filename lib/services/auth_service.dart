import 'dart:convert';
import 'dart:io' show Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../firebase_config.dart';
import '../l10n.dart';
import '../models.dart';
import 'local_store.dart';
import 'pc_code.dart';

class AuthException implements Exception {
  final String message;
  AuthException(this.message);
  @override
  String toString() => message;
}

class AuthService {
  final LocalStore store;
  AuthService(this.store);

  bool get cloudAvailable => FirebaseConfig.isConfigured;

  String _hash(String password, String salt) {
    var digest = sha256.convert(utf8.encode('$salt:$password'));
    for (var i = 0; i < 5000; i++) {
      digest = sha256.convert([...digest.bytes, ...utf8.encode(salt)]);
    }
    return digest.toString();
  }

  String _normUser(String u) => u.trim().toLowerCase();

  /// Account solo su questo telefono senza nome utente né password (dalla 1.11.2): sempre lo stesso,
  /// così le ricette restano dove sono anche dopo un'uscita.
  static const String deviceKey = 'device';

  Session deviceSession() => Session(mode: AccountMode.local, key: deviceKey, displayName: tr('login.deviceName'));

  /// Ci sono account con nome utente e password creati con le versioni precedenti.
  Future<bool> hasLocalAccounts() async => (await store.readAccounts()).isNotEmpty;

  Future<Session> registerLocal(String username, String password) async {
    final u = _normUser(username);
    if (u.length < 3) throw AuthException(tr('auth.userShort'));
    if (password.length < 4) throw AuthException(tr('auth.passShort'));
    final accounts = await store.readAccounts();
    if (accounts.containsKey(u)) throw AuthException(tr('auth.userExists'));
    final salt = newId(16);
    accounts[u] = {'salt': salt, 'hash': _hash(password, salt), 'display': username.trim()};
    await store.writeAccounts(accounts);
    return Session(mode: AccountMode.local, key: u, displayName: username.trim());
  }

  Future<Session> loginLocal(String username, String password) async {
    final u = _normUser(username);
    final accounts = await store.readAccounts();
    final a = accounts[u];
    if (a == null) throw AuthException(tr('auth.userNotFound'));
    final m = Map<String, dynamic>.from(a as Map);
    if (_hash(password, m['salt'] as String) != m['hash']) {
      throw AuthException(tr('auth.wrongPass'));
    }
    return Session(
        mode: AccountMode.local, key: u, displayName: (m['display'] as String?) ?? u);
  }

  Session _fromUser(User user) => Session(
        mode: AccountMode.cloud,
        key: user.uid,
        displayName: (user.displayName?.trim().isNotEmpty ?? false)
            ? user.displayName!.trim()
            : (user.email ?? tr('auth.user')),
        email: user.email,
      );

  String _firebaseError(FirebaseAuthException e) => switch (e.code) {
        'invalid-email' => tr('auth.invalidEmail'),
        'user-not-found' || 'wrong-password' || 'invalid-credential' => tr('auth.badCredentials'),
        'email-already-in-use' => tr('auth.emailInUse'),
        'weak-password' => tr('auth.weakPass'),
        'network-request-failed' => tr('auth.network'),
        'operation-not-allowed' => tr('auth.emailDisabled'),
        'too-many-requests' => tr('auth.tooMany'),
        'user-disabled' => tr('auth.userDisabled'),
        _ => tr('auth.generic', {'code': e.code}),
      };

  /// Esegue una chiamata a Firebase Auth traducendo gli errori in [AuthException].
  Future<T> _firebase<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on FirebaseAuthException catch (e) {
      throw AuthException(_firebaseError(e));
    }
  }

  Future<Session> registerCloud(String email, String password) => _firebase(() async {
        final c = await FirebaseAuth.instance.createUserWithEmailAndPassword(email: email.trim(), password: password);
        return _fromUser(c.user!);
      });

  Future<Session> loginCloud(String email, String password) => _firebase(() async {
        final c = await FirebaseAuth.instance.signInWithEmailAndPassword(email: email.trim(), password: password);
        return _fromUser(c.user!);
      });

  Future<void> resetPassword(String email) =>
      _firebase(() => FirebaseAuth.instance.sendPasswordResetEmail(email: email.trim()));

  GoogleSignIn _google() => GoogleSignIn(
        scopes: const ['email'],
        // Su iPhone serve l'ID client iOS; su Android basta quello web (serverClientId).
        clientId: Platform.isIOS && FirebaseConfig.iosClientId.isNotEmpty ? FirebaseConfig.iosClientId : null,
        serverClientId: FirebaseConfig.googleWebClientId.isEmpty
            ? null
            : FirebaseConfig.googleWebClientId,
      );

  Future<Session> loginGoogle() async {
    try {
      final account = await _google().signIn();
      if (account == null) throw AuthException(tr('auth.googleCancelled'));
      final auth = await account.authentication;
      final cred = GoogleAuthProvider.credential(
        idToken: auth.idToken,
        accessToken: auth.accessToken,
      );
      final c = await FirebaseAuth.instance.signInWithCredential(cred);
      return _fromUser(c.user!);
    } on FirebaseAuthException catch (e) {
      throw AuthException(_firebaseError(e));
    } on AuthException {
      rethrow;
    } catch (e) {
      throw AuthException(tr('auth.googleFailed', {'error': e}));
    }
  }

  /// "Accedi con Apple": su iPhone è obbligatorio quando c'è l'accesso con Google (regola App Store 4.8).
  bool get appleAvailable {
    try {
      return Platform.isIOS && cloudAvailable;
    } catch (_) {
      return false;
    }
  }

  AppleAuthProvider _apple() => AppleAuthProvider()
    ..addScope('email')
    ..addScope('name');

  Future<Session> loginApple() async {
    try {
      final c = await FirebaseAuth.instance.signInWithProvider(_apple());
      final user = c.user!;
      // Apple dà il nome solo al primo accesso: lo si salva sul profilo.
      final name = c.additionalUserInfo?.profile?['name'];
      if ((user.displayName ?? '').isEmpty && name is Map) {
        final full = [name['firstName'], name['lastName']].whereType<String>().join(' ').trim();
        if (full.isNotEmpty) await user.updateDisplayName(full);
      }
      return _fromUser(FirebaseAuth.instance.currentUser ?? user);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'canceled' || e.code == 'web-context-canceled') throw AuthException(tr('auth.appleCancelled'));
      throw AuthException(_firebaseError(e));
    } on AuthException {
      rethrow;
    } catch (e) {
      throw AuthException(tr('auth.appleFailed', {'error': e}));
    }
  }

  // ---- Tipo di accesso e codice per il PC (come MyFleetManager 2.7) ----

  /// 'google', 'apple', 'email' o null (account solo sul telefono).
  String? get currentProvider {
    final u = cloudAvailable ? FirebaseAuth.instance.currentUser : null;
    if (u == null) return null;
    final ids = u.providerData.map((p) => p.providerId).toSet();
    if (ids.contains('google.com')) return 'google';
    if (ids.contains('apple.com')) return 'apple';
    if (ids.contains('password')) return 'email';
    return null;
  }

  bool get currentIsSocial {
    final u = cloudAvailable ? FirebaseAuth.instance.currentUser : null;
    return u != null && u.providerData.any((p) => p.providerId == 'google.com' || p.providerId == 'apple.com');
  }

  /// Il codice per il PC serve a chi entra con Google o Apple (sul PC non ci sono).
  bool get pcCodeAvailable => currentIsSocial && (FirebaseAuth.instance.currentUser?.email ?? '').isNotEmpty;

  Future<void> _reauthSocial(User u) async {
    if (u.providerData.any((p) => p.providerId == 'google.com') && !Platform.isWindows) {
      final g = _google();
      final acc = await g.signInSilently() ?? await g.signIn();
      if (acc == null) throw AuthException(tr('auth.googleCancelled'));
      final a = await acc.authentication;
      await u.reauthenticateWithCredential(GoogleAuthProvider.credential(idToken: a.idToken, accessToken: a.accessToken));
      return;
    }
    if (u.providerData.any((p) => p.providerId == 'apple.com') && Platform.isIOS) {
      await u.reauthenticateWithProvider(_apple());
      return;
    }
    throw AuthException(tr('auth.generic', {'code': 'requires-recent-login'}));
  }

  Future<void> _setPassword(User u, String password) async {
    try {
      await u.updatePassword(password);
    } on FirebaseAuthException catch (e) {
      if (e.code != 'requires-recent-login') throw AuthException(_firebaseError(e));
      try {
        await _reauthSocial(u);
        await u.updatePassword(password);
      } on FirebaseAuthException catch (e) {
        throw AuthException(_firebaseError(e));
      }
    }
  }

  /// Nuovo codice: prima si salva `pccodes/{id}`, poi si imposta la password (se fallisce si cancella il
  /// documento); il codice precedente smette di funzionare.
  Future<PcCode> createPcCode({String? previousId}) async {
    final u = cloudAvailable ? FirebaseAuth.instance.currentUser : null;
    final email = u?.email ?? '';
    if (u == null || email.isEmpty || !currentIsSocial) throw AuthException(tr('auth.generic', {'code': 'no-user'}));
    final code = PcCode.generate();
    final db = FirebaseFirestore.instance;
    final ref = db.doc('pccodes/${code.id}');
    await ref.set({'uid': u.uid, 'email': email, 'createdAt': DateTime.now().millisecondsSinceEpoch});
    try {
      await _setPassword(u, code.secret);
    } catch (_) {
      try {
        await ref.delete();
      } catch (_) {}
      rethrow;
    }
    if (previousId != null && previousId != code.id) {
      try {
        await db.doc('pccodes/$previousId').delete();
      } catch (_) {}
    }
    return code;
  }

  /// Revoca: password casuale (nessuno la conosce) e documento cancellato.
  Future<void> revokePcCode(String? id) async {
    final u = cloudAvailable ? FirebaseAuth.instance.currentUser : null;
    if (u == null || !currentIsSocial) return;
    await _setPassword(u, PcCode.generate().text + PcCode.generate().text);
    if (id != null) {
      try {
        await FirebaseFirestore.instance.doc('pccodes/$id').delete();
      } catch (_) {}
    }
  }

  Future<Session> loginPcCode(String raw) async {
    final code = PcCode.parse(raw);
    if (code == null) throw AuthException(tr('pc.codeInvalid'));
    String email;
    try {
      final d = await FirebaseFirestore.instance.doc('pccodes/${code.id}').get();
      email = (d.data()?['email'] as String?) ?? '';
    } catch (_) {
      throw AuthException(tr('auth.network'));
    }
    if (email.isEmpty) throw AuthException(tr('pc.codeInvalid'));
    try {
      final c = await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: code.secret);
      return _fromUser(c.user!);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'wrong-password' || e.code == 'invalid-credential' || e.code == 'user-not-found') {
        throw AuthException(tr('pc.codeInvalid'));
      }
      throw AuthException(_firebaseError(e));
    }
  }

  bool cloudSessionValid(Session s) {
    if (!cloudAvailable) return false;
    final u = FirebaseAuth.instance.currentUser;
    return u != null && u.uid == s.key;
  }

  Future<void> deleteCloudAccount() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return;
    try {
      // Con Apple, cancellando l'account va revocato anche l'accesso dato all'app (regola App Store).
      if (u.providerData.any((p) => p.providerId == 'apple.com')) {
        final c = await u.reauthenticateWithProvider(_apple());
        final code = c.additionalUserInfo?.authorizationCode;
        if (code != null) await FirebaseAuth.instance.revokeTokenWithAuthorizationCode(code);
      }
      await u.delete();
    } on FirebaseAuthException catch (e) {
      if (e.code == 'requires-recent-login') throw AuthException(tr('account.relogin'));
      throw AuthException(_firebaseError(e));
    }
  }

  Future<void> logout(Session? s) async {
    if (s?.mode == AccountMode.cloud && cloudAvailable) {
      try {
        await _google().signOut();
      } catch (_) {}
      await FirebaseAuth.instance.signOut();
    }
  }
}

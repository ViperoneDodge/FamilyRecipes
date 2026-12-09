import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../platform.dart';
import '../models.dart';

class LocalStore {
  Directory? _dir;

  // Sul PC i dati dell'app vanno nella sua cartella (AppData), non in Documenti (come MyFleetManager).
  Future<Directory> _base() async =>
      _dir ??= isWindows ? await getApplicationSupportDirectory() : await getApplicationDocumentsDirectory();

  Future<File> _file(String name) async => File('${(await _base()).path}/$name');

  Future<Map<String, dynamic>?> _readJson(String name) async {
    try {
      final f = await _file(name);
      if (!await f.exists()) return null;
      final txt = await f.readAsString();
      if (txt.trim().isEmpty) return null;
      return Map<String, dynamic>.from(jsonDecode(txt) as Map);
    } catch (_) {
      return null;
    }
  }

  /// Scritture in corso per file: una alla volta, così due salvataggi ravvicinati dello stesso file non si
  /// rubano il file temporaneo (il secondo falliva con «Cannot rename file»).
  final Map<String, Future<void>> _writing = {};

  Future<void> _writeJson(String name, Map<String, dynamic> data) {
    final text = jsonEncode(data); // si fotografano i dati adesso, non quando tocca a questa scrittura
    final prev = _writing[name] ?? Future<void>.value();
    final next = prev.catchError((_) {}).then((_) async {
      final f = await _file(name);
      final tmp = await _file('$name.tmp');
      await tmp.writeAsString(text, flush: true);
      await tmp.rename(f.path);
    });
    _writing[name] = next;
    next.whenComplete(() {
      if (identical(_writing[name], next)) _writing.remove(name);
    }).catchError((_) {});
    return next;
  }

  Future<Map<String, dynamic>> readAccounts() async =>
      await _readJson('accounts.json') ?? <String, dynamic>{};

  Future<void> writeAccounts(Map<String, dynamic> a) =>
      _writeJson('accounts.json', a);

  Future<Session?> readSession() async =>
      Session.fromJson(await _readJson('session.json'));

  Future<void> writeSession(Session? s) async {
    if (s == null) {
      final f = await _file('session.json');
      if (await f.exists()) await f.delete();
      return;
    }
    await _writeJson('session.json', s.toJson());
  }

  Future<Map<String, dynamic>?> readSettings() => _readJson('settings.json');

  Future<void> writeSettings(Map<String, dynamic> s) => _writeJson('settings.json', s);

  Future<Directory> photosDir() async {
    final d = Directory('${(await _base()).path}/foto');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  String _dataFile(Session s) => 'data_${s.storageKey}.json';

  Future<UserData> readUserData(Session s) async {
    var name = _dataFile(s);
    if (s.legacyStorageKey != s.storageKey && !await (await _file(name)).exists()) {
      // File salvato con il nome di prima della 1.10.1: lo si copia nel nome nuovo.
      final old = await _file('data_${s.legacyStorageKey}.json');
      if (await old.exists()) await old.copy((await _file(name)).path);
    }
    final j = await _readJson(name);
    if (j == null) return UserData();
    try {
      return UserData.fromJson(j);
    } catch (_) {
      // Contenuto inatteso: si mette da parte il file (non lo si sovrascrive) e si riparte vuoti.
      try {
        final f = await _file(name);
        await f.copy('${f.path}.illeggibile-${DateTime.now().millisecondsSinceEpoch}');
      } catch (_) {}
      return UserData();
    }
  }

  Future<void> deleteUserData(Session s) async {
    try {
      final f = await _file(_dataFile(s));
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  Future<void> writeUserData(Session s, UserData d) =>
      _writeJson(_dataFile(s), d.toJson());
}

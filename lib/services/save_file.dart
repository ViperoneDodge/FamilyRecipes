import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n.dart';
import '../platform.dart';
import '../widgets/common.dart';

/// «Salva con nome». Sul PC `FilePicker.saveFile` restituisce solo il percorso senza scrivere il file:
/// i byte li scrive l'app (come MyFleetManager).
Future<String?> saveBytesAs(String fileName, Uint8List bytes) async {
  final path = await FilePicker.saveFile(fileName: fileName, bytes: bytes);
  if (path == null || kIsWeb || isMobile) return path;
  await File(path).writeAsBytes(bytes, flush: true);
  return path;
}

/// Sul telefono apre «Condividi»; sul PC (dove condividere un file non c'è) lo salva dove si sceglie.
Future<void> shareOrSaveFile(BuildContext context, String path, String mime, {String? text}) async {
  if (isWindows) {
    final name = path.split(RegExp(r'[\\/]')).last;
    final saved = await saveBytesAs(name, await File(path).readAsBytes());
    if (saved != null && context.mounted) showSnack(context, tr('shop.saved', {'name': name}));
    return;
  }
  await SharePlus.instance.share(ShareParams(files: [XFile(path, mimeType: mime)], text: text));
}

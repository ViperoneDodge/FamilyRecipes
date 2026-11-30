import 'dart:convert';
import 'dart:io' show gzip;

import '../models.dart';

/// Menù di un evento dentro un QR (senza internet): JSON compresso in base64, con un prefisso riconoscibile.
/// Se con gli ingredienti non ci sta, si mandano solo i piatti (chi lo riceve non avrà la spesa di quelli
/// che non ha nel suo ricettario).
class MenuQr {
  static const String prefix = 'familyrecipes:menu:1:';

  /// Byte massimi in un QR (versione 40, correzione L, modalità byte).
  static const int maxLength = 2900;

  /// Testo del QR, o null se il menù è troppo grande anche senza ingredienti. [full] dice se ci sono anche
  /// gli ingredienti.
  static ({String data, bool full})? encode(MenuEvent e) {
    for (final full in [true, false]) {
      final j = e.toJson(withIngredients: full)
        ..remove('id')
        ..remove('bookId');
      final data = prefix + base64Url.encode(gzip.encode(utf8.encode(jsonEncode(j)))).replaceAll('=', '');
      if (data.length <= maxLength) return (data: data, full: full);
    }
    return null;
  }

  /// Il menù letto da un QR, o null se non è un QR di un menù (o è rovinato).
  static MenuEvent? decode(String? raw) {
    final t = raw?.trim() ?? '';
    if (!t.startsWith(prefix)) return null;
    try {
      var b = t.substring(prefix.length);
      b = b.padRight((b.length + 3) ~/ 4 * 4, '=');
      final bytes = gzip.decode(base64Url.decode(b));
      if (bytes.length > 200000) return null;
      final j = jsonDecode(utf8.decode(bytes));
      if (j is! Map<String, dynamic>) return null;
      return MenuEvent.fromJson({...j, 'id': 'qr'})?..bookId = null;
    } catch (_) {
      return null;
    }
  }
}

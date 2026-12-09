// Codice per il PC (come MyFleetManager): 10 caratteri di identificativo + 15 di segreto, a gruppi di 5.
// Il telefono lo genera, imposta il segreto come password dell'account (Google/Apple) e salva
// `pccodes/{id}` = {uid, email}; il PC legge l'email e accede con email e segreto.
import 'dart:math';

class PcCode {
  static const String alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const int idLength = 10;
  static const int secretLength = 15;

  final String id;
  final String secret;
  const PcCode(this.id, this.secret);

  static PcCode generate([Random? random]) {
    final r = random ?? Random.secure();
    String pick(int n) => List.generate(n, (_) => alphabet[r.nextInt(alphabet.length)]).join();
    return PcCode(pick(idLength), pick(secretLength));
  }

  String get text {
    final all = id + secret;
    return [for (var i = 0; i < all.length; i += 5) all.substring(i, i + 5)].join('-');
  }

  static PcCode? parse(String? raw) {
    final t = (raw ?? '').toUpperCase().replaceAll(RegExp(r'[\s\-_.]'), '');
    if (t.length != idLength + secretLength) return null;
    for (final c in t.split('')) {
      if (!alphabet.contains(c)) return null;
    }
    return PcCode(t.substring(0, idLength), t.substring(idLength));
  }
}

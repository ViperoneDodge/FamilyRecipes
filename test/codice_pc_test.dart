import 'dart:math';

import 'package:familyrecipes/services/pc_code.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('codice per il PC: 25 caratteri a gruppi di 5, letto anche con spazi e minuscole', () {
    final c = PcCode.generate(Random(1));
    expect(c.id.length, 10);
    expect(c.secret.length, 15);
    expect(c.text.split('-').length, 5);
    final back = PcCode.parse(' ${c.text.toLowerCase().replaceAll('-', ' ')} ');
    expect(back?.id, c.id);
    expect(back?.secret, c.secret);
    expect(PcCode.parse('ABC'), isNull);
    expect(PcCode.parse('${c.text.substring(0, 28)}O'), isNull); // la O non è nell'alfabeto
  });
}

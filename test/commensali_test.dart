import 'package:familyrecipes/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('commensale nuovo non confermato; JSON conserva la conferma', () {
    final e = MenuEvent(people: [EventGuest('Anna'), EventGuest('Luca', confirmed: true)], guests: 2);
    expect(EventGuest('Marco').confirmed, isFalse);
    final back = MenuEvent.fromJson(e.toJson())!;
    expect(back.people.map((p) => p.name), ['Anna', 'Luca']);
    expect(back.people.map((p) => p.confirmed), [false, true]);
    expect(back.confirmedCount, 1);
  });

  test('accetta i nomi semplici delle prime prove', () {
    final back = MenuEvent.fromJson({'id': 'x', 'people': ['Anna', ' ', 'Luca']})!;
    expect(back.people.map((p) => p.name), ['Anna', 'Luca']);
    expect(back.confirmedCount, 0);
  });
}

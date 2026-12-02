// Salvataggi ravvicinati dello stesso file (es. menù dei gruppi che arrivano a raffica): uno alla volta,
// nessun errore, e sul disco resta l'ultimo.
import 'package:familyrecipes/models.dart';
import 'package:familyrecipes/services/local_store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'mfm_aiuti.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  cartellaDocumentiFinta('salvataggi_docs');

  test("10 salvataggi insieme dello stesso file: nessun errore, vince l'ultimo", () async {
    final store = LocalStore();
    final s = Session(mode: AccountMode.local, key: 'fila', displayName: 'Fila', email: '');
    await Future.wait([
      for (var i = 0; i < 10; i++) store.writeUserData(s, UserData(recipes: [Recipe(id: 'r$i', title: 'Ricetta $i')])),
    ]);
    final back = await store.readUserData(s);
    expect(back.recipes.single.id, 'r9');
  });
}

import 'package:familyrecipes/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('chi rientra col codice (sola lettura) non resta amministratore', () {
    final g = FamilyGroup(id: 'G', name: 'G', ownerUid: 'O', admins: {'O', 'A'}, viewers: {'A'});
    expect(g.roleOf('A'), GroupRole.viewer);
    expect(g.roleOf('O'), GroupRole.admin);
    g.viewers.remove('A');
    expect(g.roleOf('A'), GroupRole.admin);
    expect(g.roleOf('E'), GroupRole.editor);
  });
}

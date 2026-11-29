// Editor del menù: le portate si scelgono da tutte le ricette (anche di altri ricettari) o si scrivono a nome.
import 'package:familyrecipes/l10n.dart';
import 'package:familyrecipes/main.dart';
import 'package:familyrecipes/models.dart';
import 'package:familyrecipes/screens/recipe_edit_screen.dart';
import 'package:familyrecipes/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'mfm_aiuti.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  cartellaDocumentiFinta('menu_portate_docs');
  setUpAll(caricaCaratteriVeri);

  testWidgets('aggiungi portata: ricetta di un altro ricettario e piatto scritto a nome', (t) async {
    await t.runAsync(() => L10n.load('it'));
    final dolce = Recipe(id: 'd', category: RecipeCategory.dolci, title: 'Tiramisù', bookId: 'gruppo-1');
    final menu = Recipe(id: 'm', category: RecipeCategory.menu, title: 'Pranzo');
    appState = statoFinto(ricette: [dolce, menu])..purchasedPro = true;
    t.view.physicalSize = const Size(400, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final work = menu.copy();
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(ThemeSettings(), Brightness.light),
      home: RecipeEditScreen(recipe: work),
    ));
    await t.pump(const Duration(milliseconds: 300));
    Future<void> openPicker() async {
      final add = find.text(tr('edit.addCourse'));
      await t.scrollUntilVisible(add, 200, scrollable: find.byType(Scrollable).first);
      await t.tap(add);
      await t.pump(); await t.pump(const Duration(seconds: 1));
    }

    await openPicker();
    expect(find.text('Tiramisù'), findsOneWidget);
    await t.tap(find.text('Tiramisù'));
    await t.pump(); await t.pump(const Duration(seconds: 1));
    expect(work.menuCourses.single.id, 'd');

    await openPicker();
    await t.enterText(find.byType(TextField).last, 'Pane di zia Rosa');
    await t.pump();
    await t.tap(find.text(tr('edit.courseUseName', {'name': 'Pane di zia Rosa'})));
    await t.pump(); await t.pump(const Duration(seconds: 1));
    expect(work.menuCourses.map((c) => c.key), ['d', '~Pane di zia Rosa']);
    expect(find.text('Pane di zia Rosa'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}

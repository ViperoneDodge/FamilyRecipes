// Modulo Excel: oltre alle ricette anche la pianificazione (foglio «Settimana») e i menù degli eventi
// (un foglio per menù), all'esportazione, nel modulo vuoto e all'importazione.
import 'package:familyrecipes/l10n.dart';
import 'package:familyrecipes/models.dart';
import 'package:familyrecipes/services/excel_form.dart';
import 'package:familyrecipes/services/xlsx.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final lingua in ['it', 'en', 'ja']) {
    test('$lingua: esporta e reimporta ricette, settimana e menù', () async {
      await L10n.load(lingua);
      final lasagne = Recipe(id: 'p', title: 'Lasagne', servings: 4, ingredients: [Ingredient(name: 'Ragù', amount: '400 g')]);
      final tiramisu = Recipe(id: 'd', category: RecipeCategory.dolci, title: 'Tiramisù', servings: 8);
      final plan = [
        (day: '2026-12-07', meal: Meal.pranzo, entry: PlanEntry(recipeId: 'p', servings: 4)),
        (day: '2026-12-09', meal: Meal.cena, entry: PlanEntry(recipeId: 'd', servings: 2)),
      ];
      final menu = MenuEvent(
        title: 'Cena di Natale',
        date: '2026-12-24',
        location: 'Casa della nonna',
        guests: 8,
        notes: 'Portare le sedie',
        dishes: [
          EventDish(recipeId: 'p', title: 'Lasagne', cook: 'Maria'),
          EventDish(title: 'Pane di zia Rosa', cook: 'Rosa'),
        ],
      );
      final bytes = ExcelForm.export([lasagne, tiramisu], plan: plan, events: [menu]);

      expect(ExcelForm.importRecipes(bytes).map((r) => r.recipe.title), ['Lasagne', 'Tiramisù']);
      expect(ExcelForm.countExtras(bytes), (menus: 1, meals: 2));

      // Nuovo telefono: le ricette importate hanno id nuovi, i piatti si ritrovano per titolo.
      final nuove = [
        Recipe(id: 'P2', title: 'Lasagne', servings: 4, ingredients: [Ingredient(name: 'Ragù', amount: '400 g')]),
        Recipe(id: 'D2', category: RecipeCategory.dolci, title: 'Tiramisù', servings: 8),
      ];
      final menus = ExcelForm.importMenus(bytes, nuove);
      expect(menus, hasLength(1));
      final m = menus.single;
      expect((m.title, m.date, m.location, m.guests, m.notes), ('Cena di Natale', '2026-12-24', 'Casa della nonna', 8, 'Portare le sedie'));
      expect(m.dishes.map((d) => (d.recipeId, d.title, d.cook)), [('P2', 'Lasagne', 'Maria'), (null, 'Pane di zia Rosa', 'Rosa')]);
      expect(m.dishes.first.ingredients.single.name, 'Ragù'); // copia per la spesa

      final week = ExcelForm.importWeek(bytes, nuove);
      expect(week.missing, 0);
      expect(week.entries.map((e) => (e.day, e.meal, e.entry.recipeId, e.entry.servings)),
          [('2026-12-07', Meal.pranzo, 'P2', 4), ('2026-12-09', Meal.cena, 'D2', 2)]);
    });
  }

  test('il modulo vuoto ha gli esempi di ricetta, settimana e menù, e si reimporta', () async {
    await L10n.load('it');
    final bytes = ExcelForm.template();
    final sheets = Xlsx.read(bytes).keys.toList();
    expect(sheets, contains(tr('xls.sheetWeek')));
    expect(sheets.where((s) => s.startsWith(tr('xls.menu'))), hasLength(1));
    final recipes = [for (final r in ExcelForm.importRecipes(bytes)) r.recipe];
    expect(ExcelForm.countExtras(bytes), (menus: 1, meals: 2));
    final m = ExcelForm.importMenus(bytes, recipes).single;
    expect(m.title, tr('xls.exampleMenu'));
    expect(m.dishes.map((d) => d.title), [tr('xls.exampleTitle'), tr('xls.exampleDish')]);
    expect(ExcelForm.importWeek(bytes, recipes).entries, hasLength(2));
  });

  test('un file di sole ricette non ha menù né settimana; senza ricette si può importare il resto', () async {
    await L10n.load('it');
    final solo = ExcelForm.export([Recipe(title: 'Pasta')]);
    expect(ExcelForm.countExtras(solo), (menus: 0, meals: 0));
    final soloMenu = ExcelForm.export(const [], events: [MenuEvent(title: 'Grigliata', dishes: [EventDish(title: 'Salsicce')])]);
    expect(() => ExcelForm.importRecipes(soloMenu), throwsFormatException);
    expect(ExcelForm.importRecipes(soloMenu, allowEmpty: true), isEmpty);
    expect(ExcelForm.importMenus(soloMenu, const []).single.dishes.single.title, 'Salsicce');
  });
}

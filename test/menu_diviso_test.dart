import 'package:familyrecipes/models.dart';
import 'package:familyrecipes/services/shopping_list.dart';
import 'package:flutter_test/flutter_test.dart';

/// Menù nella pianificazione: le portate entrano nella spesa e si possono dividere tra più persone.
void main() {
  final primo = Recipe(id: 'p', title: 'Lasagne', servings: 4, ingredients: [
    Ingredient(name: 'Ragù', amount: '400 g'),
    Ingredient(name: 'Uova', amount: '2'),
  ]);
  final dolce = Recipe(id: 'd', category: RecipeCategory.dolci, title: 'Tiramisù', servings: 8, ingredients: [
    Ingredient(name: 'Mascarpone', amount: '500 g'),
    Ingredient(name: 'Uova', amount: '4'),
  ]);
  final menu = Recipe(
      id: 'm', category: RecipeCategory.menu, title: 'Pranzo di Natale', servings: 4, courses: ['p', 'd', 'sparita'], ingredients: [
    Ingredient(name: 'Pane', amount: '1 pagnotta'),
  ]);
  Recipe? byId(String id) => {'p': primo, 'd': dolce, 'm': menu}[id];

  test('un menù nel piano porta nella spesa gli ingredienti delle portate, sulle porzioni del pasto', () {
    final l = ShoppingList.build([PlanEntry(recipeId: 'm', servings: 8)], byId);
    expect(l.firstWhere((i) => i.name == 'Ragù').amounts, ['800 g']);
    expect(l.firstWhere((i) => i.name == 'Mascarpone').amounts, ['500 g']);
    expect(l.firstWhere((i) => i.name == 'Uova').amounts, ['8']); // 4 + 4
    expect(l.firstWhere((i) => i.name == 'Pane').amounts, ['2 pagnotta']);
  });

  test('menù diviso: ognuno ha la sua lista, la portata senza nome va a chi prepara il menù', () {
    final e = PlanEntry(recipeId: 'm', servings: 8)
      ..setCook('d', 'Anna')
      ..setCook('m', ' Marco ');
    final plan = [e];
    expect(ShoppingList.cooks(plan, byId), ['Anna', 'Marco']);
    final anna = ShoppingList.build(plan, byId, cook: 'Anna');
    expect(anna.map((i) => i.name), containsAll(['Mascarpone', 'Uova']));
    expect(anna.any((i) => i.name == 'Ragù'), isFalse);
    final marco = ShoppingList.build(plan, byId, cook: 'Marco');
    expect(marco.map((i) => i.name), containsAll(['Ragù', 'Pane', 'Uova']));
    expect(ShoppingList.build(plan, byId, cook: ''), isEmpty);
    // Tutti insieme: come senza divisione.
    expect(ShoppingList.build(plan, byId).firstWhere((i) => i.name == 'Uova').amounts, ['8']);
  });

  test('senza chi prepara il menù, le portate non assegnate restano «senza nome»', () {
    final plan = [PlanEntry(recipeId: 'm', servings: 4)..setCook('p', 'Anna')];
    final rest = ShoppingList.build(plan, byId, cook: '');
    expect(rest.map((i) => i.name), containsAll(['Mascarpone', 'Pane']));
    expect(rest.any((i) => i.name == 'Ragù'), isFalse);
  });

  test('chi prepara si salva nel piano (e nei backup) e un nome vuoto lo toglie', () {
    final p = MealPlan()..add('2026-12-25', Meal.pranzo, PlanEntry(recipeId: 'm', servings: 8)..setCook('d', 'Anna'));
    final back = MealPlan.fromJson(p.toJson());
    final e = back.entries('2026-12-25', Meal.pranzo).single;
    expect(e.cookOf('d'), 'Anna');
    expect(back.cooks, ['Anna']);
    e.setCook('d', '  ');
    expect(e.cooks, isEmpty);
    expect(e.toJson().containsKey('cooks'), isFalse);
    // Vecchi piani senza "cooks" e valori sbagliati.
    expect(PlanEntry.fromJson({'recipe': 'x', 'servings': 2, 'cooks': {'a': 3, 'b': 'Bea'}})!.cooks, {'b': 'Bea'});
  });

  test('portate scritte solo a nome: niente spesa, ma nel modulo dei menù con la persona', () {
    final m = Recipe(id: 'm2', category: RecipeCategory.menu, title: 'Cena', servings: 4, menuCourses: [
      const MenuCourse(id: 'p', title: 'Lasagne'),
      const MenuCourse(title: 'Pane di zia Rosa'),
      const MenuCourse(id: 'di-un-altro', title: 'Arrosto della nonna'),
    ]);
    Recipe? look(String id) => {'p': primo, 'm2': m}[id];
    final e = PlanEntry(recipeId: 'm2', servings: 4)..setCook('~Pane di zia Rosa', 'Rosa');
    final plan = [(day: '2026-12-24', meal: Meal.cena, entry: e)];
    expect(ShoppingList.cooks([e], look), ['Rosa']);
    expect(ShoppingList.build([e], look, cook: 'Rosa'), isEmpty);
    final rows = ShoppingList.menuRows(plan, look);
    expect(rows.map((r) => r.course), ['Lasagne', 'Pane di zia Rosa', 'Arrosto della nonna']);
    expect(rows.map((r) => r.cook), ['', 'Rosa', '']);
    expect(rows.first.day, '2026-12-24');
    expect(rows.first.menu, 'Cena');
  });

  test('menù: le portate con il nome si salvano, i vecchi menù (solo id) si leggono ancora', () {
    final m = Recipe(id: 'm3', category: RecipeCategory.menu, menuCourses: [
      const MenuCourse(id: 'p', title: 'Lasagne'),
      const MenuCourse(title: 'Pane'),
    ]);
    final j = m.toJson();
    expect(j['courses'], ['p']); // per le versioni precedenti
    final back = Recipe.fromJson(j);
    expect(back.menuCourses.map((c) => c.key), ['p', '~Pane']);
    final old = Recipe.fromJson({'id': 'x', 'category': 'menu', 'courses': ['p', '', 'd']});
    expect(old.menuCourses.map((c) => c.id), ['p', 'd']);
  });
}

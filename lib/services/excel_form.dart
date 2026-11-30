import 'dart:typed_data';

import '../l10n.dart';
import '../models.dart';
import 'recipe_import.dart';
import 'recipe_words.dart';
import 'shopping_list.dart';
import 'xlsx.dart';

/// Modulo Excel delle ricette e della settimana, da compilare al computer e importare (o esportare per
/// modificarlo e reimportarlo).
///
/// Ricette: **un foglio per ricetta** (il nome del foglio è il titolo), sempre con questa forma:
/// - righe 1–10, in colonna B: Titolo, Categoria, Porzioni, Difficoltà, Costo, Preparazione (min),
///   Cottura (min), Autore, Introduzione, Consigli (in colonna A le etichette);
/// - riga 12: intestazione degli ingredienti (Ingrediente · Quantità), poi un ingrediente per riga;
/// - una riga con «N.» in colonna A: intestazione dei passaggi, poi un passaggio per riga (N. · Testo).
/// Per aggiungere una ricetta basta copiare un foglio. L'ultimo foglio («Valori») elenca categorie,
/// difficoltà, costi e pasti ammessi.
///
/// Settimana (file della Pianificazione e foglio «Settimana» del modulo): Giorno (AAAA-MM-GG) · Pasto ·
/// Ricetta · Porzioni.
///
/// Menù degli eventi: **un foglio per menù**: righe 1–5 in colonna B: Nome, Data, Luogo, Commensali, Note;
/// poi una riga con «#» in colonna A (intestazione dei piatti: # · Piatto · Categoria · Chi prepara) e un
/// piatto per riga. Un piatto con il titolo di una ricetta del ricettario diventa quella ricetta; gli altri
/// restano scritti a nome.
class ExcelForm {
  /// Etichette delle righe 1–10 di ogni foglio ricetta.
  static List<String> get _fieldLabels => [
        tr('xls.title'),
        tr('recipe.category'),
        tr('recipe.servings'),
        tr('recipe.difficulty'),
        tr('recipe.cost'),
        '${tr('recipe.prep')} (min)',
        '${tr('recipe.cook')} (min)',
        tr('xls.author'),
        tr('xls.intro'),
        tr('recipe.tips'),
      ];

  /// Riga (0 = prima) dell'intestazione degli ingredienti.
  static const int _ingHeaderRow = 11;

  /// Marcatore della riga d'intestazione dei passaggi (colonna A), uguale in tutte le lingue.
  static const String _stepsMark = 'N.';

  static String _sheetName(String title, Set<String> used) {
    var base = title.replaceAll(RegExp(r'[:\\/?*\[\]]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (base.isEmpty) base = tr('xls.recipeTitle');
    if (base.length > 25) base = base.substring(0, 25).trim(); // con " (99)" resta entro i 31 caratteri di Excel
    var name = base;
    var i = 2;
    while (used.contains(name.toLowerCase())) {
      name = '$base ($i)';
      i++;
    }
    used.add(name.toLowerCase());
    return name;
  }

  static XlsxSheet _recipeSheet(Recipe r, Set<String> used) {
    final labels = _fieldLabels;
    final values = <Object?>[
      r.title,
      categoryLabel(r.category),
      r.servings,
      difficultyLabel(r.difficulty),
      costLabel(r.cost),
      r.prepMinutes,
      r.cookMinutes,
      r.createdByName,
      r.intro,
      r.tips,
    ];
    return XlsxSheet(
      _sheetName(r.displayTitle, used),
      [
        for (var i = 0; i < labels.length; i++) [labels[i], values[i]],
        [],
        [tr('xls.ingredient'), tr('xls.amount')],
        for (final g in r.ingredients) [g.name, g.amount],
        [],
        [_stepsMark, tr('xls.stepText')],
        for (var n = 0; n < r.steps.length; n++) [n + 1, r.steps[n].text],
      ],
      widths: const [26, 70],
      boldRows: {_ingHeaderRow, _ingHeaderRow + 2 + r.ingredients.length},
      boldFirstColumn: true,
      freezeHeader: false,
    );
  }

  static List<XlsxSheet> _recipeSheets(List<Recipe> recipes, [Set<String>? used]) {
    used ??= <String>{tr('xls.sheetValues').toLowerCase(), tr('xls.sheetWeek').toLowerCase()};
    return [for (final r in recipes) if (!r.deleted) _recipeSheet(r, used)];
  }

  static XlsxSheet _planSheet(List<({String day, Meal meal, PlanEntry entry})> plan, Recipe? Function(String) byId) =>
      XlsxSheet(tr('xls.sheetWeek'), [
        [tr('xls.day'), tr('xls.meal'), tr('xls.recipeTitle'), tr('recipe.servings')],
        for (final p in plan)
          if (byId(p.entry.recipeId) case final r?) [p.day, mealLabel(p.meal), r.displayTitle, p.entry.servings],
      ], widths: const [14, 16, 34, 10]);

  /// Marcatore della riga d'intestazione dei piatti di un menù (colonna A), uguale in tutte le lingue.
  static const String _dishesMark = '#';

  /// Righe 1–5 dei fogli menù.
  static List<String> get _menuLabels =>
      [tr('event.name'), tr('event.date'), tr('event.location'), tr('event.guests'), tr('event.notes')];

  static XlsxSheet _menuSheet(MenuEvent e, Recipe? Function(String id) byId, Set<String> used) {
    final labels = _menuLabels;
    final values = <Object?>[e.displayTitle, e.date, e.location, e.guests, e.notes];
    return XlsxSheet(
      _sheetName('${tr('xls.menu')} ${e.displayTitle}', used),
      [
        for (var i = 0; i < labels.length; i++) [labels[i], values[i]],
        [],
        [_dishesMark, tr('event.dish'), tr('recipe.category'), tr('plan.cooks')],
        for (final (n, d) in e.dishes.indexed)
          if (d.recipeWith(byId) case final r?)
            [n + 1, r.displayTitle, categoryLabel(r.category), d.cook]
          else
            [n + 1, d.title, d.category == null ? '' : categoryLabel(d.category!), d.cook],
      ],
      widths: const [16, 40, 20, 24],
      boldRows: {labels.length + 1},
      boldFirstColumn: true,
      freezeHeader: false,
    );
  }

  static XlsxSheet _valuesSheet() {
    final cols = <List<String>>[
      [for (final c in RecipeCategory.values) categoryLabel(c)],
      [for (final d in Difficulty.values) difficultyLabel(d)],
      [for (final c in Cost.values) costLabel(c)],
      [for (final m in Meal.values) mealLabel(m)],
    ];
    final n = cols.map((c) => c.length).reduce((a, b) => a > b ? a : b);
    return XlsxSheet(tr('xls.sheetValues'), [
      [tr('recipe.category'), tr('recipe.difficulty'), tr('recipe.cost'), tr('xls.meal')],
      for (var i = 0; i < n; i++) [for (final c in cols) i < c.length ? c[i] : ''],
    ], widths: const [22, 16, 14, 18]);
  }

  /// Ricette e, se ci sono, la pianificazione (foglio «Settimana») e i menù degli eventi (un foglio per
  /// menù) in un file .xlsx.
  static Uint8List export(
    List<Recipe> recipes, {
    List<({String day, Meal meal, PlanEntry entry})> plan = const [],
    List<MenuEvent> events = const [],
    Recipe? Function(String id)? byId,
  }) {
    final look = byId ?? (String id) => recipes.where((r) => r.id == id).firstOrNull;
    final used = <String>{tr('xls.sheetValues').toLowerCase(), tr('xls.sheetWeek').toLowerCase()};
    return Xlsx.write([
      ..._recipeSheets(recipes, used),
      if (plan.isNotEmpty) _planSheet(plan, look),
      for (final e in events) _menuSheet(e, e.dishLookup(look), used),
      _valuesSheet(),
    ]);
  }

  /// Modulo vuoto con una ricetta d'esempio, da compilare.
  static Uint8List template() {
    final example = Recipe(
      title: tr('xls.exampleTitle'),
      category: RecipeCategory.primi,
      servings: 4,
      prepMinutes: 15,
      cookMinutes: 20,
      ingredients: [
        Ingredient(name: tr('xls.exampleIng1'), amount: '320 g'),
        Ingredient(name: tr('xls.exampleIng2'), amount: '400 g'),
      ],
      steps: [RecipeStep(text: tr('xls.exampleStep1')), RecipeStep(text: tr('xls.exampleStep2'))],
    );
    // Esempi di settimana (prossimo lunedì) e di menù, da copiare e cambiare.
    final monday = weekStart(DateTime.now()).add(const Duration(days: 7));
    final menu = MenuEvent(
      title: tr('xls.exampleMenu'),
      date: planDay(monday.add(const Duration(days: 5))),
      location: tr('xls.exampleLocation'),
      guests: 8,
      dishes: [
        EventDish(recipeId: example.id, title: example.title, cook: tr('xls.exampleCook')),
        EventDish(title: tr('xls.exampleDish')),
      ],
    );
    return export(
      [example],
      plan: [
        (day: planDay(monday), meal: Meal.pranzo, entry: PlanEntry(recipeId: example.id, servings: 4)),
        (day: planDay(monday.add(const Duration(days: 2))), meal: Meal.cena, entry: PlanEntry(recipeId: example.id, servings: 2)),
      ],
      events: [menu],
    );
  }

  /// Menù di un evento in un file .xlsx: il menù (dati dell'evento e piatti con chi li prepara) e la lista
  /// della spesa, un foglio per persona se a preparare sono in più ([shopping]: persona → voci).
  static Uint8List exportEvent(
    MenuEvent event,
    Recipe? Function(String id) byId,
    Map<String?, List<ShoppingItem>> shopping,
    String Function(String? cook) cookLabel,
  ) {
    final names = <String>{};
    String unique(String n) {
      var s = n.length > 31 ? n.substring(0, 31) : n;
      for (var i = 2; !names.add(s.toLowerCase()); i++) {
        s = '${n.length > 28 ? n.substring(0, 28) : n} $i';
      }
      return s;
    }

    return Xlsx.write([
      XlsxSheet(unique(tr('xls.menu')), [
        [tr('event.name'), event.displayTitle],
        [tr('event.date'), event.date],
        [tr('event.location'), event.location],
        [tr('event.guests'), event.guests],
        [],
        [tr('event.dish'), tr('recipe.category'), tr('plan.cooks')],
        for (final d in event.dishes)
          if (d.recipeId != null && byId(d.recipeId!) != null)
            [byId(d.recipeId!)!.displayTitle, categoryLabel(byId(d.recipeId!)!.category), d.cook]
          else
            [d.title, '', d.cook],
        if (event.notes.trim().isNotEmpty) ...[
          [],
          [tr('event.notes'), event.notes.trim()],
        ],
      ], widths: const [34, 22, 24], freezeHeader: false, boldFirstColumn: true, boldRows: const {5}),
      for (final e in shopping.entries)
        if (e.value.isNotEmpty)
          XlsxSheet(unique(e.key == null ? tr('shop.title') : cookLabel(e.key)), [
            [tr('xls.ingredient'), tr('xls.amount'), tr('shop.usedIn')],
            for (final i in e.value) [i.name, i.amountText, i.recipes.join(', ')],
          ], widths: const [28, 22, 50]),
    ]);
  }

  /// Settimana e lista della spesa in un file .xlsx.
  static Uint8List exportWeek(
    List<({String day, Meal meal, PlanEntry entry})> plan,
    Recipe? Function(String id) byId, {
    bool comma = true,
    String? cook,
    String Function(String? cook)? cookLabel,
  }) {
    final entries = [for (final p in plan) p.entry];
    List<ShoppingItem> shop(String? who) => ShoppingList.build(entries, byId,
        comma: comma, pantryLabel: tr('shop.pantry'), eggsLabel: tr('shop.eggs'), cook: who);
    XlsxSheet sheet(String name, List<ShoppingItem> items) => XlsxSheet(name, [
          [tr('xls.ingredient'), tr('xls.amount'), tr('shop.usedIn')],
          for (final i in items) [i.name, i.amountText, i.recipes.join(', ')],
        ], widths: const [28, 22, 50]);
    String label(String? c) => cookLabel?.call(c) ?? c ?? '';
    // Menù diviso tra più persone: oltre alla lista di tutti, un foglio per persona.
    final cooks = cook == null ? ShoppingList.cooks(entries, byId) : const <String>[];
    final names = <String>{};
    String unique(String n) {
      var s = n.length > 31 ? n.substring(0, 31) : n;
      for (var i = 2; !names.add(s.toLowerCase()); i++) {
        s = '${n.length > 28 ? n.substring(0, 28) : n} $i';
      }
      return s;
    }

    final menus = ShoppingList.menuRows(plan, byId);
    return Xlsx.write([
      _planSheet(plan, byId),
      // Modulo dei menù: solo date, titoli e persone.
      if (menus.isNotEmpty && cook == null)
        XlsxSheet(unique(tr('xls.menu')), [
          [tr('xls.day'), tr('xls.meal'), tr('xls.menu'), tr('recipe.servings'), tr('xls.course'), tr('plan.cooks')],
          for (final r in menus) [r.day, mealLabel(r.meal), r.menu, r.servings, r.course, r.cook.isEmpty ? label('') : r.cook],
        ], widths: const [14, 16, 28, 10, 30, 22]),
      sheet(unique(cook == null ? tr('shop.title') : label(cook)), shop(cook)),
      for (final c in [...cooks, if (cooks.isNotEmpty) ''])
        if (shop(c).isNotEmpty) sheet(unique(label(c)), shop(c)),
    ]);
  }

  // ---- Importazione ----

  static String _cell(List<String> row, int i) => i < row.length ? row[i].trim() : '';

  static int _num(String s) {
    final m = RegExp(r'\d+').firstMatch(s);
    return m == null ? 0 : (int.tryParse(m[0]!) ?? 0).clamp(0, 100000);
  }

  static RecipeCategory? _category(String s) {
    if (s.isEmpty) return null;
    final f = foldForSearch(s);
    for (final c in RecipeCategory.values) {
      if (foldForSearch(categoryLabel(c)) == f) return c;
    }
    return RecipeWords.categoryFromLabel(s);
  }

  static T? _match<T>(String s, List<T> values, String Function(T) label) {
    final f = foldForSearch(s);
    for (final v in values) {
      if (foldForSearch(label(v)) == f) return v;
    }
    return null;
  }

  /// Ricette del modulo: un foglio per ricetta (vedi sopra); gli altri fogli si saltano. Lancia
  /// [FormatException] se il file non è un .xlsx o (senza [allowEmpty]) non contiene ricette.
  static List<ImportedRecipe> importRecipes(Uint8List bytes, {bool allowEmpty = false}) {
    final book = Xlsx.read(bytes);
    final out = <ImportedRecipe>[];
    for (final rows in book.values) {
      final r = _readRecipeSheet(rows);
      if (r != null) out.add(ImportedRecipe(r, null));
    }
    if (out.isEmpty && !allowEmpty) throw const FormatException('no recipes');
    return out;
  }

  /// Menù del modulo: un foglio per menù (vedi sopra). I piatti con il titolo di una ricetta di [recipes]
  /// diventano quella ricetta (con la sua copia per la spesa); gli altri restano scritti a nome.
  static List<MenuEvent> importMenus(Uint8List bytes, List<Recipe> recipes) {
    final book = Xlsx.read(bytes);
    final byTitle = <String, Recipe>{
      for (final r in recipes.reversed)
        if (!r.deleted && r.category != RecipeCategory.menu) foldForSearch(r.title.trim()): r,
    };
    final out = <MenuEvent>[];
    for (final rows in book.values) {
      final mark = rows.indexWhere((r) => _cell(r, 0) == _dishesMark);
      if (mark < 0) continue;
      String field(int i) => i < mark ? _cell(rows[i], 1) : '';
      final guests = _num(field(3));
      final e = MenuEvent(
        title: field(0),
        date: _day(field(1)) ?? '',
        location: field(2),
        guests: guests == 0 ? 4 : guests.clamp(1, 999),
        notes: field(4),
      );
      for (final row in rows.skip(mark + 1)) {
        final title = _cell(row, 1);
        if (title.isEmpty) continue;
        final cook = _cell(row, 3);
        final r = byTitle[foldForSearch(title)];
        final d = r != null ? (EventDish()..copyFrom(r)) : EventDish(title: title, category: _category(_cell(row, 2)));
        d.cook = cook.length > 40 ? cook.substring(0, 40) : cook;
        e.dishes.add(d);
      }
      if (e.title.isNotEmpty || e.dishes.isNotEmpty) out.add(e);
    }
    return out;
  }

  /// Quanti fogli menù e quante righe della settimana ci sono nel file (per chiedere se importarli).
  static ({int menus, int meals}) countExtras(Uint8List bytes) {
    final book = Xlsx.read(bytes);
    var menus = 0;
    for (final rows in book.values) {
      if (rows.any((r) => _cell(r, 0) == _dishesMark)) menus++;
    }
    final week = _weekRows(book);
    final meals = week.skip(1).where((r) => _day(_cell(r, 0)) != null && _cell(r, 2).isNotEmpty).length;
    return (menus: menus, meals: meals);
  }

  static List<List<String>> _weekRows(Map<String, List<List<String>>> book) => book.values.firstWhere(
        (rows) => rows.skip(1).any((r) => _day(_cell(r, 0)) != null),
        orElse: () => const [],
      );

  static Recipe? _readRecipeSheet(List<List<String>> rows) {
    // Un foglio ricetta ha la riga «N.» dei passaggi e il titolo in B1.
    final stepsRow = rows.indexWhere((r) => _cell(r, 0) == _stepsMark);
    if (stepsRow < 0 || rows.isEmpty) return null;
    String field(int i) => i < rows.length ? _cell(rows[i], 1) : '';
    final title = field(0);
    if (title.isEmpty) return null;
    final servings = _num(field(2));
    final r = Recipe(
      title: title,
      category: _category(field(1)) ?? RecipeWords.guessCategory(title),
      servings: servings == 0 ? 4 : servings.clamp(1, 99),
      difficulty: _match(field(3), Difficulty.values, difficultyLabel) ?? RecipeWords.difficulty(field(3)) ?? Difficulty.easy,
      cost: _match(field(4), Cost.values, costLabel) ?? RecipeWords.cost(field(4)) ?? Cost.low,
      prepMinutes: _num(field(5)),
      cookMinutes: _num(field(6)),
      intro: field(8),
      tips: field(9),
    )..createdByName = field(7);
    for (var i = _ingHeaderRow + 1; i < stepsRow && i < rows.length; i++) {
      final name = _cell(rows[i], 0), amount = _cell(rows[i], 1);
      if (name.isNotEmpty || amount.isNotEmpty) r.ingredients.add(Ingredient(name: name, amount: amount));
    }
    final steps = <(int, int, String)>[];
    for (var i = stepsRow + 1; i < rows.length; i++) {
      final text = _cell(rows[i], 1).isNotEmpty ? _cell(rows[i], 1) : _cell(rows[i], 0);
      if (text.isEmpty || RegExp(r'^\d+$').hasMatch(text)) continue;
      final n = int.tryParse(_cell(rows[i], 0));
      steps.add((n ?? 100000 + i, i, text));
    }
    steps.sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
    r.steps = [for (final s in steps) RecipeStep(text: s.$3)];
    return r;
  }

  /// Voci della settimana del modulo: le ricette si cercano per titolo tra [recipes]; quelle che non si
  /// trovano sono contate in `missing`.
  static ({List<({String day, Meal meal, PlanEntry entry})> entries, int missing}) importWeek(
      Uint8List bytes, List<Recipe> recipes) {
    // Il foglio della settimana: quello con una data nella prima colonna (dalla seconda riga).
    final rows = _weekRows(Xlsx.read(bytes));
    final byTitle = <String, Recipe>{for (final r in recipes.reversed) if (!r.deleted) foldForSearch(r.title.trim()): r};
    final out = <({String day, Meal meal, PlanEntry entry})>[];
    var missing = 0;
    for (final row in rows.skip(1)) {
      final day = _day(_cell(row, 0));
      final meal = _match(_cell(row, 1), Meal.values, mealLabel) ?? mealFrom(_cell(row, 1).toLowerCase());
      final title = _cell(row, 2);
      if (day == null || meal == null || title.isEmpty) continue;
      final r = byTitle[foldForSearch(title)];
      if (r == null) {
        missing++;
        continue;
      }
      final n = _num(_cell(row, 3));
      out.add((day: day, meal: meal, entry: PlanEntry(recipeId: r.id, servings: n == 0 ? (r.servings > 0 ? r.servings : 2) : n.clamp(1, 99))));
    }
    return (entries: out, missing: missing);
  }

  /// "2026-11-30", "30/11/2026" o un numero di serie di Excel → "2026-11-30".
  static String? _day(String s) {
    final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(s);
    if (iso != null) return planDay(DateTime(int.parse(iso[1]!), int.parse(iso[2]!), int.parse(iso[3]!)));
    final eu = RegExp(r'^(\d{1,2})[/.](\d{1,2})[/.](\d{4})$').firstMatch(s);
    if (eu != null) return planDay(DateTime(int.parse(eu[3]!), int.parse(eu[2]!), int.parse(eu[1]!)));
    final serial = int.tryParse(s);
    if (serial != null && serial > 20000 && serial < 80000) {
      return planDay(DateTime(1899, 12, 30).add(Duration(days: serial)));
    }
    return null;
  }
}

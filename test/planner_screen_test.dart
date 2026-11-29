// Schermate della pianificazione: settimana con tutti i 6 pasti e lista della spesa, su un telefono stretto
// con il testo grande, in tutte le lingue.
import 'package:familyrecipes/l10n.dart';
import 'package:familyrecipes/main.dart';
import 'package:familyrecipes/models.dart';
import 'package:familyrecipes/screens/planner_screen.dart';
import 'package:familyrecipes/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'mfm_aiuti.dart';

Widget _app(Widget home) => MaterialApp(
      locale: GlobalMaterialLocalizations.delegate.isSupported(Locale(L10n.code)) ? Locale(L10n.code) : const Locale('en'),
      supportedLocales: [
        for (final c in L10n.available)
          if (GlobalMaterialLocalizations.delegate.isSupported(Locale(c))) Locale(c),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: buildTheme(ThemeSettings(), Brightness.light),
      home: home,
    );

List<String> _errori(WidgetTester t) {
  final out = <String>[];
  Object? e;
  while ((e = t.takeException()) != null) {
    out.add('$e'.split('\n').first);
  }
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  cartellaDocumentiFinta('planner_docs');
  final pp = Recipe(id: 'pp', title: 'Pasta e patate ${'lunghissima ' * 8}', servings: 4, ingredients: [
    Ingredient(name: 'Patate', amount: '400 g'),
    Ingredient(name: 'Pasta mista', amount: '320 g'),
  ]);
  final pf = Recipe(id: 'pf', title: 'Patate al forno', servings: 2, ingredients: [Ingredient(name: 'patate', amount: '1 kg')]);
  final menu = Recipe(id: 'mm', category: RecipeCategory.menu, title: 'Pranzo della domenica', servings: 4, courses: ['pp', 'pf']);
  appState = statoFinto(ricette: [pp, pf, menu])..purchasedPro = true;
  setUpAll(caricaCaratteriVeri);

  for (final lingua in L10n.available) {
    testWidgets('$lingua, 320 px, testo ×1.3: settimana con 6 pasti e lista della spesa senza overflow', (t) async {
      await t.runAsync(() => L10n.load(lingua));
      appState.data.plan = MealPlan();
      final start = weekStart(DateTime.now());
      for (final m in Meal.values) {
        appState.plan.extraMeals.add(m);
        appState.plan.add(planDay(start), m, PlanEntry(recipeId: 'pp', servings: 12));
      }
      appState.plan.add(planDay(start.add(const Duration(days: 2))), Meal.cena, PlanEntry(recipeId: 'pf', servings: 4));
      // Menù diviso tra due persone (nomi lunghi).
      appState.plan.add(planDay(start), Meal.pranzo,
          PlanEntry(recipeId: 'mm', servings: 8)..setCook('mm', 'Maria Antonietta')..setCook('pf', 'Gianfranco Bartolomeo'));
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpWidget(_app(const Scaffold(body: PlannerTab())));
      await t.pump(const Duration(milliseconds: 300));
      final errori = _errori(t);
      expect(find.byType(InputChip), findsWidgets);
      // Scheda della voce del menù: porzioni e chi prepara ogni portata.
      final chip = find.ancestor(of: find.textContaining('Pranzo della domenica'), matching: find.byType(InputChip));
      await t.tap(chip);
      await t.pump(const Duration(milliseconds: 400));
      errori.addAll(_errori(t).map((e) => 'voce: $e'));
      expect(find.text(tr('plan.wholeMenu')), findsOneWidget);
      expect(find.text('Gianfranco Bartolomeo'), findsOneWidget);
      Navigator.of(t.element(find.text(tr('plan.wholeMenu')))).pop();
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpWidget(_app(ShoppingScreen(start: start)));
      await t.pump(const Duration(milliseconds: 300));
      errori.addAll(_errori(t).map((e) => 'spesa: $e'));
      // Menù diviso: la lista è divisa per persona.
      expect(find.text('Patate'), findsWidgets);
      expect(find.text(tr('shop.forCook', {'name': 'Gianfranco Bartolomeo'})), findsOneWidget);
      // Lista di una sola persona: solo le patate al forno.
      await t.tap(find.widgetWithText(ChoiceChip, 'Gianfranco Bartolomeo'));
      await t.pump(const Duration(milliseconds: 300));
      errori.addAll(_errori(t).map((e) => 'spesa persona: $e'));
      expect(find.text('Patate'), findsOneWidget);
      expect(find.text('Pasta mista'), findsNothing);
      expect(errori, isEmpty, reason: errori.join('\n'));
    });
  }
}

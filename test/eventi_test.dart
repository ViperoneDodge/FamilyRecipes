// Menù degli eventi: separati dalle ricette, con piatti dell'app o scritti a nome, chi li prepara,
// commensali, luogo e data; esportazione con il menù e poi la lista della spesa.
import 'package:familyrecipes/l10n.dart';
import 'package:familyrecipes/main.dart';
import 'package:familyrecipes/models.dart';
import 'package:familyrecipes/screens/events_screen.dart';
import 'package:familyrecipes/services/excel_form.dart';
import 'package:familyrecipes/services/pdf_export.dart';
import 'package:familyrecipes/services/xlsx.dart';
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
      home: Scaffold(body: home),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  cartellaDocumentiFinta('eventi_docs');
  final lasagne = Recipe(id: 'p', title: 'Lasagne', servings: 4, ingredients: [
    Ingredient(name: 'Ragù', amount: '400 g'),
    Ingredient(name: 'Uova', amount: '2'),
  ]);
  final tiramisu = Recipe(id: 'd', category: RecipeCategory.dolci, title: 'Tiramisù', servings: 8, ingredients: [
    Ingredient(name: 'Mascarpone', amount: '500 g'),
    Ingredient(name: 'Uova', amount: '4'),
  ]);
  MenuEvent natale() => MenuEvent(
        id: 'e1',
        title: 'Cena di Natale',
        date: '2026-12-24',
        location: 'Casa della nonna, via Roma 1',
        guests: 8,
        dishes: [
          EventDish(recipeId: 'p', title: 'Lasagne', cook: 'Maria'),
          EventDish(recipeId: 'd', title: 'Tiramisù', cook: 'Gianfranco Bartolomeo'),
          EventDish(title: 'Pane di zia Rosa'),
        ],
        notes: 'Portare le sedie.',
      );
  appState = statoFinto(ricette: [lasagne, tiramisu])..purchasedPro = true;
  setUpAll(caricaCaratteriVeri);

  test('il menù si salva con la pianificazione (e nei backup) e si rilegge', () {
    final p = MealPlan()..events.add(natale());
    final back = MealPlan.fromJson(p.toJson());
    final e = back.events.single;
    expect(e.title, 'Cena di Natale');
    expect(e.guests, 8);
    expect(e.dishes.map((d) => d.recipeId), ['p', 'd', null]);
    expect(e.dishes.last.title, 'Pane di zia Rosa');
    expect(e.cooks, ['Gianfranco Bartolomeo', 'Maria']);
  });

  test('spesa del menù: porzioni = commensali, divisa per persona se a preparare sono in più', () async {
    await L10n.load('it');
    final e = natale();
    final shop = eventShopping(e);
    expect(shop.keys, ['Gianfranco Bartolomeo', 'Maria', '']);
    expect(shop['Maria']!.firstWhere((i) => i.name == 'Ragù').amounts, ['800 g']);
    expect(shop['Gianfranco Bartolomeo']!.any((i) => i.name == 'Ragù'), isFalse);
    expect(shop['']!, isEmpty); // il pane è scritto a nome: niente ingredienti
    // Una sola persona (o nessuna): tutta insieme.
    e.dishes[1].cook = 'Maria';
    final one = eventShopping(e);
    expect(one.keys, [null]);
    expect(one[null]!.firstWhere((i) => i.name == 'Uova').amounts, ['8']); // 4 + 4
  });

  test('esportazione: PDF (menù e poi spesa) ed Excel (foglio del menù e uno per persona)', () async {
    await L10n.load('it');
    final e = natale();
    String label(String? c) => c ?? 'Tutti';
    final pdf = await PdfExport.buildEvent(event: e, byId: appState.recipeById, shopping: eventShopping(e), cookLabel: label);
    expect(pdf.length, greaterThan(1000));
    final xls = ExcelForm.exportEvent(e, appState.recipeById, eventShopping(e), label);
    final book = Xlsx.read(xls);
    expect(book.keys.first, tr('xls.menu'));
    expect(book.keys, containsAll(['Maria', 'Gianfranco Bartolomeo']));
    final menu = book.values.first.map((r) => r.join('|')).join('\n');
    expect(menu, contains('Pane di zia Rosa'));
    expect(menu, contains('Casa della nonna'));
  });

  for (final lingua in L10n.available) {
    testWidgets('$lingua, 320 px, testo ×1.3: elenco dei menù e scheda del menù senza overflow', (t) async {
      await t.runAsync(() => L10n.load(lingua));
      appState.data.plan.events
        ..clear()
        ..addAll([natale(), MenuEvent(id: 'e2', title: 'Grigliata', date: '2020-06-01'), MenuEvent(id: 'e3')]);
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpWidget(_app(const EventsTab()));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Cena di Natale'), findsOneWidget);
      final errori = <String>[];
      Object? ex;
      while ((ex = t.takeException()) != null) {
        errori.add('elenco: ${'$ex'.split('\n').first}');
      }
      await t.pumpWidget(_app(EventEditScreen(event: natale())));
      await t.pump(const Duration(milliseconds: 300));
      await t.scrollUntilVisible(find.text('Pane di zia Rosa'), 200, scrollable: find.byType(Scrollable).first);
      await t.pump();
      expect(find.text('Gianfranco Bartolomeo'), findsOneWidget);
      while ((ex = t.takeException()) != null) {
        errori.add('scheda: ${'$ex'.split('\n').first}');
      }
      expect(errori, isEmpty, reason: errori.join('\n'));
    });
  }
}

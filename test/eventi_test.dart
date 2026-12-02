// Menù degli eventi: separati dalle ricette, con piatti dell'app o scritti a nome, chi li prepara,
// commensali, luogo e data; esportazione con il menù e poi la lista della spesa.
import 'dart:math';

import 'package:familyrecipes/l10n.dart';
import 'package:familyrecipes/main.dart';
import 'package:familyrecipes/models.dart';
import 'package:familyrecipes/screens/events_screen.dart';
import 'package:familyrecipes/services/app_state.dart';
import 'package:familyrecipes/services/excel_form.dart';
import 'package:familyrecipes/services/menu_qr.dart';
import 'package:familyrecipes/services/pdf_export.dart';
import 'package:familyrecipes/services/shopping_list.dart';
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

  test('QR del menù: andata e ritorno, con gli ingredienti (spesa anche senza le ricette)', () async {
    await L10n.load('it');
    final e = natale();
    for (final d in e.dishes) {
      final r = d.recipeId == null ? null : appState.recipeById(d.recipeId!);
      if (r != null) d.copyFrom(r);
    }
    final qr = MenuQr.encode(e)!;
    expect(qr.full, isTrue);
    expect(qr.data.length, lessThan(MenuQr.maxLength));
    final back = MenuQr.decode(qr.data)!;
    expect(back.title, 'Cena di Natale');
    expect(back.location, 'Casa della nonna, via Roma 1');
    expect(back.dishes.map((d) => d.cook), ['Maria', 'Gianfranco Bartolomeo', '']);
    // Chi lo riceve non ha le ricette: la spesa si fa con le copie nei piatti.
    final shop = ShoppingListHelper.build(back, (_) => null);
    expect(shop.firstWhere((i) => i.name == 'Ragù').amounts, ['800 g']);
    expect(MenuQr.decode('ciao'), isNull);
    expect(MenuQr.decode('${MenuQr.prefix}rotto!!'), isNull);
  });

  test('QR: un menù enorme perde gli ingredienti, poi non ci sta più', () {
    final big = MenuEvent(title: 'Festa', dishes: [
      for (var i = 0; i < 30; i++)
        EventDish(recipeId: 'r$i', title: 'Piatto numero $i', servings: 4, ingredients: [
          for (var k = 0; k < 15; k++) Ingredient(name: 'ingrediente $i-$k ${'x' * (k % 5)}', amount: '${k * 7 + i} g'),
        ]),
    ]);
    final qr = MenuQr.encode(big);
    expect(qr, isNotNull);
    expect(qr!.full, isFalse);
    expect(MenuQr.decode(qr.data)!.dishes.length, 30);
    // Testo poco comprimibile (lettere a caso).
    final rnd = Random(1);
    String caso(int n) => String.fromCharCodes([for (var k = 0; k < n; k++) 97 + rnd.nextInt(26)]);
    final huge = MenuEvent(title: 'Enorme', dishes: [for (var i = 0; i < 200; i++) EventDish(title: caso(40))]);
    expect(MenuQr.encode(huge), isNull);
  });

  test('senza Pro: al massimo 3 menù creati, anche eliminandoli; ricevuti e modifiche non contano', () async {
    final s = statoFinto(ricette: [lasagne]);
    expect(s.isPro, isFalse);
    for (var i = 0; i < AppState.freeEvents; i++) {
      expect(await s.saveEvent(MenuEvent(title: 'Menù $i')), isTrue);
    }
    expect(s.canCreateEvent, isFalse);
    expect(await s.saveEvent(MenuEvent(title: 'Quarto')), isFalse);
    // Modificare uno esistente va bene.
    final first = s.events.first..title = 'Cambiato';
    expect(await s.saveEvent(first), isTrue);
    // Eliminarlo non libera il posto.
    await s.deleteEvent(first.id);
    expect(s.canCreateEvent, isFalse);
    // Un menù ricevuto con il QR si aggiunge.
    await s.receiveEvent(natale());
    expect(s.events.length, AppState.freeEvents);
    s.purchasedPro = true;
    expect(await s.saveEvent(MenuEvent(title: 'Con Pro')), isTrue);
  });

  test('menù di un gruppo: chi è «solo lettura» non lo modifica', () {
    final g = FamilyGroup(id: 'g1', name: 'Famiglia', ownerUid: 'altro', members: {'altro': 'Altro', 'mario': 'Mario'}, viewers: {'mario'});
    final s = statoFinto(gruppi: [g], mode: AccountMode.cloud);
    expect(s.canEditEvent(MenuEvent(bookId: 'g1')), isFalse);
    expect(s.canEditEvent(MenuEvent()), isTrue);
  });

  test('reimportare la stessa settimana non crea doppioni', () async {
    final s = statoFinto(ricette: [lasagne])..purchasedPro = true;
    final day = planDay(DateTime.now());
    final entries = [(day: day, meal: Meal.pranzo, entry: PlanEntry(recipeId: 'p', servings: 4))];
    await s.planImport(entries);
    await s.planImport([(day: day, meal: Meal.pranzo, entry: PlanEntry(recipeId: 'p', servings: 4))]);
    expect(s.plan.entries(day, Meal.pranzo), hasLength(1));
  });

  test('menù non sincronizzato: resta sul telefono quando arrivano i menù del gruppo', () {
    final s = statoFinto(ricette: [lasagne])..purchasedPro = true;
    final mio = MenuEvent(id: 'm1', title: 'Il mio', bookId: 'g1');
    final altro = MenuEvent(id: 'm2', title: 'Di Anna', bookId: 'g1');
    s.data.plan.events.addAll([mio, MenuEvent(id: 'vecchio', bookId: 'g1')]);
    s.unsyncedEvents.add('m1');
    s.debugMergeMenus('g1', [altro]);
    expect(s.events.map((e) => e.id), unorderedEquals(['m1', 'm2']));
    expect(s.isUnsynced(mio), isTrue);
    // Quando il server lo ha, non è più «non sincronizzato».
    s.unsyncedEvents.clear();
    s.debugMergeMenus('g1', [altro, MenuEvent(id: 'm1', title: 'Il mio', bookId: 'g1')]);
    expect(s.events.map((e) => e.id), unorderedEquals(['m1', 'm2']));
  });

  for (final lingua in L10n.available) {
    testWidgets('$lingua, 320 px, testo ×1.3: elenco dei menù e scheda del menù senza overflow', (t) async {
      await t.runAsync(() => L10n.load(lingua));
      appState.data.plan.events
        ..clear()
        ..addAll([natale(), MenuEvent(id: 'e2', title: 'Grigliata', date: '2020-06-01'), MenuEvent(id: 'e3')]);
      // Un menù non sincronizzato: icona nell'elenco e avviso con «Riprova» nella scheda.
      appState.unsyncedEvents
        ..clear()
        ..add('e1');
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
      expect(find.text(tr('event.retry')), findsOneWidget);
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

/// Spesa di un menù con una ricerca delle ricette data (per provare chi non ha le ricette).
class ShoppingListHelper {
  static List<ShoppingItem> build(MenuEvent e, Recipe? Function(String id) byId) =>
      ShoppingList.build(e.shoppingEntries, e.dishLookup(byId));
}

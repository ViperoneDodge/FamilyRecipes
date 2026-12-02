// Screenshot delle schermate principali (per Play Store e controlli grafici).
// Esecuzione: flutter test tool/screenshots/screenshots_test.dart --update-goldens
import 'dart:io';

import 'package:familyrecipes/l10n.dart';
import 'package:familyrecipes/main.dart';
import 'package:familyrecipes/models.dart';
import 'package:familyrecipes/screens/events_screen.dart';
import 'package:familyrecipes/screens/family_screen.dart';
import 'package:familyrecipes/screens/home_screen.dart';
import 'package:familyrecipes/screens/intro_screen.dart';
import 'package:familyrecipes/screens/planner_screen.dart';
import 'package:familyrecipes/screens/pro_screen.dart';
import 'package:familyrecipes/screens/recipe_detail_screen.dart';
import 'package:familyrecipes/screens/recipe_edit_screen.dart';
import 'package:familyrecipes/screens/settings_screen.dart';
import 'package:familyrecipes/services/app_state.dart';
import 'package:familyrecipes/services/pdf_export.dart';
import 'package:familyrecipes/theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart' show ProductDetails;

const me = 'demo-me';
late Directory docs;

Future<void> loadFonts() async {
  final sdk = Platform.environment['FLUTTER_ROOT']!;
  Future<void> f(String family, List<String> files) async {
    final l = FontLoader(family);
    for (final p in files) {
      final b = File(p).readAsBytesSync();
      l.addFont(Future.value(ByteData.view(b.buffer)));
    }
    await l.load();
  }

  final m = '$sdk/bin/cache/artifacts/material_fonts';
  await f('Roboto', ['$m/Roboto-Regular.ttf', '$m/Roboto-Medium.ttf', '$m/Roboto-Bold.ttf']);
  await f('MaterialIcons', ['$m/MaterialIcons-Regular.otf']);
  await f('PatrickHand', ['assets/fonts/PatrickHand-Regular.ttf']);
}

Recipe recipe(String id, RecipeCategory c, String title,
    {String? book, String by = me, String byName = 'Marco', int prep = 20, int cook = 30, Difficulty d = Difficulty.easy}) =>
    Recipe(
      id: id,
      category: c,
      title: title,
      bookId: book,
      createdBy: by,
      createdByName: byName,
      createdAt: id.codeUnitAt(1),
      prepMinutes: prep,
      cookMinutes: cook,
      difficulty: d,
    );

void setupData() {
  // Dati d'esempio nella lingua delle schermate (inglese per le schede store in inglese).
  final it = L10n.code == 'it';
  String t(String i, String e) => it ? i : e;
  appState.session = Session(mode: AccountMode.cloud, key: me, displayName: 'Marco Rossi', email: 'marco.rossi@example.com');
  appState.loading = false;
  appState.purchasedPro = true; // schermate pulite, senza avvisi della versione gratuita
  appState.syncStatus = SyncStatus.online;
  final fam = FamilyGroup(id: 'FAM7Q2K9XW', name: t('Famiglia Rossi', 'Rossi Family'), ownerUid: me, members: {
    me: 'Marco Rossi',
    'u2': t('Nonna Lucia', 'Grandma Lucia'),
    'u3': 'Giulia Rossi',
  }, admins: {me}, viewers: {'u3'});
  final nonna = t('Nonna Lucia', 'Grandma Lucia');
  final carbonara = recipe('r1', RecipeCategory.primi, 'Spaghetti alla carbonara', prep: 15, cook: 10)
    ..coverPhoto = 'COVER1'
    ..servings = 4
    ..cost = Cost.low
    ..intro = t(
        'La carbonara di casa: pochi ingredienti, tutti di qualità. '
            'Il segreto è mantecare fuori dal fuoco, così la crema resta liscia e vellutata.',
        'Our family carbonara: few ingredients, all of them good. '
            'The secret is to toss it off the heat, so the sauce stays smooth and silky.')
    ..ingredients = [
      Ingredient(name: 'Spaghetti', amount: '320 g'),
      Ingredient(name: t('Guanciale', 'Guanciale (cured pork cheek)'), amount: '150 g'),
      Ingredient(name: t('Tuorli', 'Egg yolks'), amount: '6'),
      Ingredient(name: t('Pecorino romano DOP', 'Pecorino Romano PDO'), amount: '50 g'),
      Ingredient(name: t('Pepe nero', 'Black pepper'), amount: t('q.b.', 'to taste')),
    ]
    ..steps = [
      RecipeStep(
          text: t('Tagliate il guanciale prima a fette e poi a listarelle spesse circa 1 cm.',
              'Slice the guanciale, then cut it into strips about 1 cm thick.'),
          photos: ['STEP1']),
      RecipeStep(
          text: t('Rosolatelo in padella senza olio per 15 minuti a fuoco medio, finché diventa croccante.',
              'Brown it in a pan without oil for 15 minutes over medium heat, until crispy.'),
          photos: ['STEP2', 'STEP1']),
      RecipeStep(
          text: t('In una ciotola sbattete i tuorli con il pecorino e abbondante pepe.',
              'In a bowl, whisk the yolks with the pecorino and plenty of pepper.')),
      RecipeStep(
          text: t('Scolate la pasta al dente, versatela nella padella e mantecate fuori dal fuoco con la crema.',
              'Drain the pasta al dente, add it to the pan and toss it off the heat with the egg cream.')),
    ]
    ..tips = t(
        'Niente panna e niente pancetta: solo guanciale. Se la crema è troppo densa aggiungete un mestolino di acqua di cottura.',
        'No cream and no bacon: only guanciale. If the sauce is too thick, add a ladle of pasta water.');
  List<Ingredient> ing(List<(String, String, String)> l) => [for (final x in l) Ingredient(name: t(x.$1, x.$2), amount: x.$3)];
  appState.data = UserData(
    personalBookId: me,
    groups: [fam],
    recipes: [
      carbonara,
      recipe('r2', RecipeCategory.dolci, t('Tiramisù della nonna', "Grandma's tiramisù"), by: 'u2', byName: nonna, book: fam.id, prep: 40, cook: 0)
        ..coverPhoto = 'COVER2'
        ..servings = 8
        ..ingredients = ing([('Mascarpone', 'Mascarpone', '500 g'), ('Uova', 'Eggs', '4'), ('Savoiardi', 'Ladyfingers', '300 g'),
          ('Caffè', 'Coffee', '300 ml'), ('Zucchero', 'Sugar', '100 g'), ('Cacao amaro', 'Cocoa powder', t('q.b.', 'to taste'))]),
      recipe('r3', RecipeCategory.antipasti, t('Crostini toscani', 'Tuscan crostini'), prep: 20, cook: 15)
        ..servings = 4
        ..ingredients = ing([('Fegatini di pollo', 'Chicken livers', '300 g'), ('Pane toscano', 'Tuscan bread', '1'),
          ('Cipolla', 'Onion', '1'), ('Capperi', 'Capers', t('1 cucchiaio', '1 tbsp'))]),
      recipe('r4', RecipeCategory.secondi, t('Arrosto di vitello al latte', 'Veal roast in milk'), prep: 20, cook: 90, d: Difficulty.medium)
        ..servings = 6
        ..ingredients = ing([('Vitello', 'Veal', t('1,2 kg', '1.2 kg')), ('Latte', 'Milk', '1 l'), ('Burro', 'Butter', '50 g'), ('Rosmarino', 'Rosemary', t('2 rametti', '2 sprigs'))]),
      recipe('r5', RecipeCategory.conserve, t('Passata di pomodoro', 'Tomato passata'), prep: 60, cook: 45),
      recipe('r6', RecipeCategory.liquori, 'Limoncello', prep: 30, cook: 0, d: Difficulty.veryEasy),
      recipe('r7', RecipeCategory.primi, t('Lasagne alla bolognese', 'Lasagne bolognese'), by: 'u2', byName: nonna, book: fam.id,
          prep: 60, cook: 40, d: Difficulty.medium)
        ..servings = 6
        ..ingredients = ing([('Sfoglia all\'uovo', 'Egg pasta sheets', '500 g'), ('Ragù', 'Bolognese sauce', '800 g'),
          ('Besciamella', 'Béchamel', '700 ml'), ('Parmigiano', 'Parmesan', '120 g'), ('Uova', 'Eggs', '2')]),
      recipe('r8', RecipeCategory.contorni, 'Peperonata', book: fam.id, prep: 15, cook: 40)
        ..servings = 4
        ..ingredients = ing([('Peperoni', 'Peppers', '4'), ('Cipolle', 'Onions', '2'), ('Pomodori', 'Tomatoes', '300 g')]),
      recipe('r10', RecipeCategory.aperitivi, 'Spritz', prep: 5, cook: 0, d: Difficulty.veryEasy),
    ],
  );
  // Settimana in corso e menù degli eventi.
  final mon = weekStart(DateTime.now());
  String d(int i) => planDay(mon.add(Duration(days: i)));
  final p = appState.data.plan;
  p.add(d(0), Meal.pranzo, PlanEntry(recipeId: 'r1', servings: 4));
  p.add(d(0), Meal.cena, PlanEntry(recipeId: 'r8', servings: 4));
  p.add(d(1), Meal.cena, PlanEntry(recipeId: 'r3', servings: 4));
  p.add(d(2), Meal.pranzo, PlanEntry(recipeId: 'r7', servings: 6));
  p.add(d(3), Meal.cena, PlanEntry(recipeId: 'r4', servings: 4));
  p.add(d(4), Meal.pranzo, PlanEntry(recipeId: 'r1', servings: 2));
  p.add(d(5), Meal.cena, PlanEntry(recipeId: 'r10', servings: 6));
  p.add(d(6), Meal.pranzo, PlanEntry(recipeId: 'r4', servings: 6));
  p.add(d(6), Meal.pranzo, PlanEntry(recipeId: 'r2', servings: 6));
  EventDish dish(String id, String cook) => EventDish(cook: cook)..copyFrom(appState.data.recipes.firstWhere((r) => r.id == id));
  final year = DateTime.now().year;
  p.events.addAll([
    MenuEvent(
      id: 'ev1',
      title: t('Cena della Vigilia', 'Christmas Eve dinner'),
      date: '$year-12-24',
      location: t('Casa di nonna Lucia', "Grandma Lucia's house"),
      guests: 10,
      bookId: fam.id,
      createdByName: 'Marco Rossi',
      dishes: [
        dish('r3', 'Marco'),
        dish('r7', nonna),
        dish('r4', 'Giulia'),
        dish('r8', 'Marco'),
        dish('r2', nonna),
        EventDish(title: t('Panettone e spumante', 'Panettone and sparkling wine'), cook: 'Giulia'),
      ],
      notes: t('Portare le sedie del garage e il tavolo pieghevole.', 'Bring the folding table and the chairs from the garage.'),
    ),
    MenuEvent(
      id: 'ev2',
      title: t('Compleanno del nonno', "Grandpa's birthday"),
      date: '${year + 1}-01-18',
      location: t('Da noi', 'At our place'),
      guests: 8,
      dishes: [dish('r1', 'Marco'), dish('r2', nonna)],
    ),
    MenuEvent(
      id: 'ev3',
      title: t('Grigliata d\'estate', 'Summer barbecue'),
      date: '$year-07-12',
      location: t('Al lago', 'At the lake'),
      guests: 14,
      dishes: [dish('r8', 'Giulia'), EventDish(title: t('Salsicce e costine', 'Sausages and ribs'), cook: 'Marco')],
    ),
  ]);
  p.eventsMade.addAll(['ev1', 'ev2', 'ev3']);
}

Future<void> precacheAll(WidgetTester tester) async {
  await tester.runAsync(() async {
    final ctx = tester.element(find.byType(Scaffold).first);
    await precacheImage(const AssetImage('assets/gian_trip_logo.png'), ctx);
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  await tester.pump();
  await tester.pumpAndSettle();
}

String _outDir = 'out';

Future<void> shot(WidgetTester tester, Widget home, String name, {Future<void> Function()? then, bool settle = true}) async {
  await tester.runAsync(() async {
    for (final p in ['COVER1', 'COVER2', 'STEP1', 'STEP2']) {
      await appState.photos.load(p);
    }
  });
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(ListenableBuilder(
    listenable: appState,
    builder: (_, __) => MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: Locale(L10n.code),
      supportedLocales: const [Locale('en'), Locale('it')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: buildTheme(appState.theme, Brightness.light),
      darkTheme: buildTheme(appState.theme, Brightness.dark),
      themeMode: appState.theme.mode,
      home: home,
    ),
  ));
  await tester.pumpAndSettle();
  await precacheAll(tester);
  if (then != null) {
    await then();
    if (settle) {
      await tester.pumpAndSettle();
      await precacheAll(tester);
    }
  }
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('$_outDir/${L10n.code}/$name.png'));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  docs = Directory.systemTemp.createTempSync('familyrecipes');
  final photos = Directory('${docs.path}/foto')..createSync();
  for (final f in Directory('tool/screenshots/photos').listSync().whereType<File>()) {
    f.copySync('${photos.path}/${f.uri.pathSegments.last}');
  }
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/path_provider'),
    (call) async => docs.path,
  );
  debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  appState = AppState();
  debugDefaultTargetPlatformOverride = null;
  // SHOTS=ios: schermate per l'App Store (iPhone 6,7", 1290×2796) in out_ios/.
  final ios = Platform.environment['SHOTS'] == 'ios';
  _outDir = ios ? 'out_ios' : 'out';
  final phone = ios ? const Size(1290, 2796) : const Size(1080, 1920);
  final ratio = ios ? 3.0 : 2.625;
  for (final lang in ['it', 'en']) {
    group(lang, () {
      setUp(() async {
        await L10n.load(lang);
        setupData();
      });
      testWidgets('screens', (tester) async {
        await tester.runAsync(loadFonts);
        tester.view.physicalSize = phone;
        tester.view.devicePixelRatio = ratio;
        addTearDown(tester.view.reset);
        debugDisableShadows = false;

        await shot(tester, const IntroScreen(), '00_intro');
        await shot(tester, const HomeScreen(), '01_mine');
        await shot(tester, const RecipeDetailScreen(recipeId: 'r1'), '02_recipe');
        await shot(tester, const RecipeDetailScreen(recipeId: 'r1'), '03_steps', then: () async {
          await tester.drag(find.byType(ListView).first, const Offset(0, -900));
        });
        await shot(tester, const HomeScreen(), '04_category', then: () async {
          await tester.tap(find.text(tr('cat.antipasti')).first);
        });
        await shot(tester, const HomeScreen(), '05_groups', then: () async {
          await tester.tap(find.text(tr('tab.family')).last);
        });
        await shot(tester, const GroupScreen(groupId: 'FAM7Q2K9XW'), '06_members', then: () async {
          await tester.drag(find.byType(ListView).first, const Offset(0, -560));
        });
        await shot(tester, RecipeEditScreen(recipe: appState.recipeById('r1')!.copy()), '07_edit', then: () async {
          await tester.drag(find.byType(ListView).first, const Offset(0, -1300));
        });
        await shot(tester, const SettingsScreen(), '08_settings', then: () async {
          await tester.drag(find.byType(ListView).first, const Offset(0, -300));
        });
        await shot(tester, const HomeScreen(), '20_events', then: () async {
          await tester.tap(find.byIcon(Icons.restaurant_menu_outlined).last);
        });
        await shot(tester, EventEditScreen(event: MenuEvent.fromJson(appState.eventById('ev1')!.toJson())!), '21_event');
        await shot(tester, EventEditScreen(event: MenuEvent.fromJson(appState.eventById('ev1')!.toJson())!), '22_event_dishes',
            then: () async {
          await tester.drag(find.byType(ListView).first, const Offset(0, -700));
        });
        await shot(tester, const HomeScreen(), '23_plan', then: () async {
          await tester.tap(find.byIcon(Icons.calendar_month_outlined).last);
        });
        await shot(tester, ShoppingScreen(start: weekStart(DateTime.now())), '24_shopping');
        // Schermata Pro per la revisione dell'acquisto in-app (versione gratuita, con il prezzo).
        appState.purchasedPro = false;
        appState.pro
          ..storeAvailable = true
          ..product = ProductDetails(
            id: 'familyrecipes_pro',
            title: 'FamilyRecipes Pro',
            description: '',
            price: L10n.code == 'it' ? '3,99 €' : '€3.99',
            rawPrice: 3.99,
            currencyCode: 'EUR',
          );
        await shot(tester, const ProScreen(), '25_pro');
        appState.pro.product = null;
        appState.purchasedPro = true;
        appState.favRecipes = {'r1', 'r3'};
        appState.favGroups = {'FAM7Q2K9XW'};
        await shot(tester, const HomeScreen(), '19_favorites', then: () async {
          await tester.tap(find.byIcon(Icons.star_outline).first);
        });
        appState.favRecipes = {};
        appState.favGroups = {};
        const seq = ['r1', 'r2', 'r3'];
        await shot(tester, const RecipeDetailScreen(recipeId: 'r1', sequence: seq), '16_flip_next', settle: false,
            then: () async {
          await tester.fling(find.byType(ListView).first, const Offset(-400, 0), 1500);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 220));
        });
        await shot(tester, const RecipeDetailScreen(recipeId: 'r2', sequence: seq), '17_flip_prev', settle: false,
            then: () async {
          await tester.fling(find.byType(ListView).first, const Offset(400, 0), 1500);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 240));
        });
        await shot(tester, const RecipeDetailScreen(recipeId: 'r1', sequence: seq), '18_after_flip', then: () async {
          await tester.fling(find.byType(ListView).first, const Offset(-400, 0), 1500);
        });
        appState.theme = ThemeSettings(mode: ThemeMode.dark, palette: 3, paper: PaperStyle.quadretti);
        await shot(tester, const RecipeDetailScreen(recipeId: 'r1'), '10_dark');
        appState.theme = ThemeSettings(mode: ThemeMode.dark);
        await shot(tester, const HomeScreen(), '15_dark_tabs');
        appState.theme = ThemeSettings();
        await shot(tester, const HomeScreen(), '14_suggest', then: () async {
          await tester.tap(find.byIcon(Icons.soup_kitchen_outlined));
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(find.byIcon(Icons.casino_outlined), 200, scrollable: find.byType(Scrollable).last);
          await tester.tap(find.byIcon(Icons.casino_outlined));
          await tester.pumpAndSettle();
          await tester.drag(find.byType(ListView).first, const Offset(0, -700));
        });
        appState.theme = ThemeSettings(tabs: TabsStyle.right);
        await shot(tester, const HomeScreen(), '16_ingredients', then: () async {
          await tester.tap(find.byIcon(Icons.soup_kitchen_outlined));
          await tester.pumpAndSettle();
          await tester.tap(find.text(tr('suggest.modeIng')));
          await tester.pumpAndSettle();
          for (final i in ['guanciale', 'pecorino']) {
            await tester.enterText(find.byType(TextField).last, i);
            await tester.testTextInput.receiveAction(TextInputAction.done);
            await tester.pumpAndSettle();
          }
          await tester.tap(find.text(tr('suggest.ingSearch')));
          await tester.pumpAndSettle();
          await tester.drag(find.byType(ListView).first, const Offset(0, -260));
        });
        await shot(tester, const HomeScreen(), '17_web', then: () async {
          await tester.tap(find.byIcon(Icons.soup_kitchen_outlined));
          await tester.pumpAndSettle();
          await tester.tap(find.text(tr('suggest.modeWeb')));
        });
        await shot(tester, const HomeScreen(), '11_tabs_right');
        appState.theme = ThemeSettings(tabs: TabsStyle.none);
        await shot(tester, const HomeScreen(), '12_tabs_none');
        appState.theme = ThemeSettings(tabs: TabsStyle.right);
        tester.view.physicalSize = const Size(2560, 1600);
        tester.view.devicePixelRatio = 2;
        await shot(tester, const HomeScreen(), '13_tablet_right', then: () async {
          await tester.tap(find.text(L10n.code == 'it' ? 'Arrosto di vitello al latte' : 'Veal roast in milk').first);
        });
        tester.view.physicalSize = phone;
        tester.view.devicePixelRatio = ratio;
        appState.theme = ThemeSettings();
        await tester.runAsync(() async {
          Future<Uint8List?> photo(Recipe r, String p) => appState.photos.load(p);
          final one = await PdfExport.build(title: 'Carbonara', recipes: [appState.recipeById('r1')!], photo: photo);
          File('tool/screenshots/out/${L10n.code}/recipe.pdf').writeAsBytesSync(one);
          final book = await PdfExport.build(
            title: L10n.code == 'it' ? 'Famiglia Rossi' : 'Rossi Family',
            recipes: appState.allRecipes,
            photo: photo,
            lookup: {for (final r in appState.recipes) r.id: r},
          );
          File('tool/screenshots/out/${L10n.code}/book.pdf').writeAsBytesSync(book);
        });
        debugDisableShadows = true;
      });
    });
  }
}

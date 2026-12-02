// Pubblicità (come MyFleetManager): pagina scura all'apertura e video con premio.
// 10 video = +1 ricetta per categoria e una categoria a scelta; 20 video = altre 2 ricette e 2 menù.
import 'package:familyrecipes/l10n.dart';
import 'package:familyrecipes/main.dart';
import 'package:familyrecipes/models.dart';
import 'package:familyrecipes/screens/pro_screen.dart';
import 'package:familyrecipes/services/ads_service.dart';
import 'package:familyrecipes/theme.dart';
import 'package:familyrecipes/widgets/ad_interlude.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  cartellaDocumentiFinta('pubblicita_docs');
  Recipe r(String id, RecipeCategory c, int at) => Recipe(id: id, title: id, category: c)..createdAt = at;
  final ricette = [
    for (var i = 0; i < 7; i++) r('primo$i', RecipeCategory.primi, i),
    for (var i = 0; i < 3; i++) r('anti$i', RecipeCategory.antipasti, i),
  ];
  appState = statoFinto(ricette: ricette);
  setUpAll(caricaCaratteriVeri);
  setUp(() {
    appState.purchasedPro = false;
    appState.data
      ..rewardLevel = 0
      ..rewardProgress = 0
      ..rewardCategory = null;
    appState.notifyListeners();
  });

  test('regole: 10 video per livello, al massimo 2 livelli', () {
    var s = (level: 0, progress: 0);
    for (var i = 0; i < 9; i++) {
      s = AdsRules.afterReward(s.level, s.progress);
    }
    expect(s, (level: 0, progress: 9));
    s = AdsRules.afterReward(s.level, s.progress);
    expect(s, (level: 1, progress: 0));
    for (var i = 0; i < 10; i++) {
      s = AdsRules.afterReward(s.level, s.progress);
    }
    expect(s, (level: 2, progress: 0));
    expect(AdsRules.afterReward(2, 0), (level: 2, progress: 0));
    expect([for (var l = 0; l <= 2; l++) AdsRules.extraRecipes(l)], [0, 1, 3]);
    expect([for (var l = 0; l <= 2; l++) AdsRules.extraEvents(l)], [0, 0, 2]);
  });

  test('i premi sbloccano ricette, una categoria a scelta (una volta sola) e i menù', () async {
    final s = appState;
    bool aperta(String id) => s.withinFree(s.recipeById(id)!);
    // Gratis: 3 primi, nessun antipasto, 3 menù.
    expect([for (var i = 0; i < 7; i++) aperta('primo$i')].where((x) => x).length, 3);
    expect(aperta('anti0'), isFalse);
    expect(s.eventLimit, 3);
    expect(s.rewardCategoryPending, isFalse);
    // 10 video: primo livello.
    for (var i = 0; i < 9; i++) {
      expect(await s.addReward(), 'counted');
    }
    expect(await s.addReward(), 'unlocked');
    expect(s.recipeLimit, 4);
    expect([for (var i = 0; i < 7; i++) aperta('primo$i')].where((x) => x).length, 4);
    expect(s.rewardCategoryPending, isTrue);
    expect(s.rewardCategoryCandidates, isNot(contains(RecipeCategory.primi)));
    expect(s.rewardCategoryCandidates, isNot(contains(RecipeCategory.menu)));
    expect(await s.chooseRewardCategory(RecipeCategory.primi), isFalse); // già tra le gratuite
    expect(await s.chooseRewardCategory(RecipeCategory.antipasti), isTrue);
    expect(await s.chooseRewardCategory(RecipeCategory.contorni), isFalse); // scelta definitiva
    expect(s.categoryOpen(RecipeCategory.antipasti), isTrue);
    expect(s.categoryOpen(RecipeCategory.contorni), isFalse);
    expect([for (var i = 0; i < 3; i++) aperta('anti$i')], [true, true, true]);
    // 20 video: secondo livello.
    for (var i = 0; i < 10; i++) {
      await s.addReward();
    }
    expect(s.rewardLevel, 2);
    expect(s.recipeLimit, 6);
    expect([for (var i = 0; i < 7; i++) aperta('primo$i')].where((x) => x).length, 6);
    expect(s.eventLimit, 5);
    // I premi si salvano con i dati dell'utente.
    final back = UserData.fromJson(s.data.toJson());
    expect((back.rewardLevel, back.rewardProgress, back.rewardCategory), (2, 0, RecipeCategory.antipasti));
  });

  for (final lingua in L10n.available) {
    testWidgets('$lingua, 320 px, testo ×1.3: schermata Pro con i premi e pagina della pubblicità', (t) async {
      await t.runAsync(() => L10n.load(lingua));
      debugShowRewards = true;
      appState.data.rewardLevel = 1;
      appState.data.rewardProgress = 4;
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final errori = <String>[];
      void raccogli(String dove) {
        Object? ex;
        while ((ex = t.takeException()) != null) {
          errori.add('$dove: ${'$ex'.split('\n').first}');
        }
      }

      await t.pumpWidget(_app(const ProScreen()));
      await t.pump(const Duration(milliseconds: 300));
      await t.scrollUntilVisible(find.text(tr('reward.chooseTitle')), 200, scrollable: find.byType(Scrollable).first);
      await t.pump();
      raccogli('pro');
      expect(find.text(tr('reward.watch', {'done': 4, 'total': 10})), findsOneWidget);
      await t.pumpWidget(_app(const AdInterlude(content: ColoredBox(color: Colors.white))));
      await t.pump(const Duration(milliseconds: 300));
      raccogli('pagina');
      expect(find.text(tr('ad.closeIn', {'n': 3})), findsOneWidget);
      await t.pump(const Duration(seconds: 4));
      expect(find.text(tr('common.close')), findsOneWidget);
      raccogli('pagina chiudi');
      expect(errori, isEmpty, reason: errori.join('\n'));
      debugShowRewards = false;
    });
  }
}

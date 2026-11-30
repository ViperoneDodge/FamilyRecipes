// Schermata principale con 5 schede (ricette, gruppi, suggerimento, menù, settimana) e, nelle ricette,
// i pulsanti «Nuovo menù» e «Nuova ricetta» uno accanto all'altro: su un telefono stretto, testo grande.
import 'package:familyrecipes/l10n.dart';
import 'package:familyrecipes/main.dart';
import 'package:familyrecipes/models.dart';
import 'package:familyrecipes/screens/events_screen.dart';
import 'package:familyrecipes/screens/home_screen.dart';
import 'package:familyrecipes/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'mfm_aiuti.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  cartellaDocumentiFinta('home5_docs');
  appState = statoFinto(ricette: [Recipe(id: 'p', title: 'Lasagne')])..purchasedPro = true;
  setUpAll(caricaCaratteriVeri);

  for (final lingua in L10n.available) {
    testWidgets('$lingua, 320 px, testo ×1.3: 5 schede e due pulsanti senza overflow', (t) async {
      await t.runAsync(() => L10n.load(lingua));
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpWidget(MaterialApp(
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
        home: const HomeScreen(),
      ));
      await t.pump(const Duration(milliseconds: 300));
      final errori = <String>[];
      void raccogli(String dove) {
        Object? ex;
        while ((ex = t.takeException()) != null) {
          errori.add('$dove: ${'$ex'.split('\n').first}');
        }
      }

      raccogli('ricette');
      expect(find.text(tr('event.new')), findsOneWidget);
      expect(find.text(tr('recipe.new')), findsOneWidget);
      // Scheda dei menù.
      await t.tap(find.bySemanticsLabel(tr('event.tab')));
      await t.pump(const Duration(milliseconds: 300));
      raccogli('menù');
      expect(find.byType(EventsTab), findsOneWidget);
      expect(errori, isEmpty, reason: errori.join('\n'));
    });
  }
}

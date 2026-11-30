// Gli avvisi in basso (es. «Salvato sul telefono… Condividi» dopo un'esportazione PDF/Excel) si chiudono da soli.
import 'package:familyrecipes/l10n.dart';
import 'package:familyrecipes/screens/planner_screen.dart';
import 'package:familyrecipes/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() => L10n.load('it'));

  testWidgets('dopo l\'esportazione l\'avviso con «Condividi» sparisce dopo 8 secondi', (t) async {
    late BuildContext ctx;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    }))));
    showSavedSnack(ctx, true, 'prova.pdf', () {});
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text(tr('backup.share')), findsOneWidget);
    await t.pump(const Duration(seconds: 9));
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('gli avvisi semplici spariscono dopo 4 secondi', (t) async {
    late BuildContext ctx;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    }))));
    showSnack(ctx, tr('pdf.creating'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(SnackBar), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(SnackBar), findsNothing);
  });
}

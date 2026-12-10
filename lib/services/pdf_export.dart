import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'save_file.dart';
import '../platform.dart';
import '../l10n.dart';
import '../models.dart';
import 'shopping_list.dart';
import '../widgets/common.dart' show fmtDate;

/// Carica i byte di una foto della ricetta (telefono o cloud).
typedef PhotoLoader = Future<Uint8List?> Function(Recipe r, String photoId);

/// PDF in stile ricettario: una ricetta per pagina (o più pagine se lunga),
/// con indice per categoria quando le ricette sono più di una.
class PdfExport {
  static const PdfColor _paper = PdfColor.fromInt(0xFFFFF7E4);
  static const PdfColor _ink = PdfColor.fromInt(0xFF3B2A1E);
  static const PdfColor _accent = PdfColor.fromInt(0xFFB4532A);
  static const PdfColor _line = PdfColor.fromInt(0xFFE6D3AE);
  static const PdfColor _muted = PdfColor.fromInt(0xFF7A6552);

  /// Testo normale e paragrafi (introduzione, passaggi, consigli).
  static const pw.TextStyle _body = pw.TextStyle(fontSize: 10.5, color: _ink);
  static const pw.TextStyle _paragraph = pw.TextStyle(fontSize: 10.5, color: _ink, lineSpacing: 2);

  static Future<pw.Font> _asset(String name) async =>
      pw.Font.ttf(await rootBundle.load('assets/fonts/$name'));

  static const Set<String> _latin = {
    'it', 'en', 'fr', 'de', 'es', 'pt', 'nl', 'hr', 'sl', 'pl', 'cs', 'sk', 'hu', 'ro', 'sv', 'da', 'nb', //
    'fi', 'is', 'et', 'lv', 'lt', 'mt', 'ga', 'tr', 'id', 'vi',
  };

  /// Font di riserva per le scritture che Noto Sans non copre (devanagari, thai, cinese, giapponese, coreano).
  static Future<List<pw.Font>> _fallback() async {
    final out = <pw.Font>[
      await _asset('NotoSansDevanagari-Regular.ttf'),
      await _asset('NotoSansThai-Regular.ttf'),
    ];
    try {
      switch (L10n.code) {
        case 'zh':
          out.insert(0, await PdfGoogleFonts.notoSansSCRegular());
        case 'ja':
          out.insert(0, await PdfGoogleFonts.notoSansJPRegular());
        case 'ko':
          out.insert(0, await PdfGoogleFonts.notoSansKRRegular());
      }
    } catch (_) {}
    return out;
  }

  static String fileName(String title) {
    final safe = title.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    final day = DateFormat('yyyyMMdd').format(DateTime.now());
    return 'FamilyRecipes${safe.isEmpty ? '' : '-$safe'}-$day.pdf';
  }

  static Future<void> share({
    required String title,
    required List<Recipe> recipes,
    required PhotoLoader photo,
    Map<String, Recipe> lookup = const {},
  }) async {
    final bytes = await build(title: title, recipes: recipes, photo: photo, lookup: lookup);
    if (isWindows) {
      await saveBytesAs(fileName(title), bytes);
      return;
    }
    await Printing.sharePdf(bytes: bytes, filename: fileName(title));
  }

  static Future<Uint8List> build({
    required String title,
    required List<Recipe> recipes,
    required PhotoLoader photo,
    Map<String, Recipe> lookup = const {},
  }) async {
    final base = await _asset('NotoSans-Regular.ttf');
    final bold = await _asset('NotoSans-Bold.ttf');
    // Il font a mano ha solo l'alfabeto latino: per le altre scritture i titoli usano Noto.
    final hand = _latin.contains(L10n.code) ? await _asset('PatrickHand-Regular.ttf') : bold;
    final theme = pw.ThemeData.withFont(base: base, bold: bold, fontFallback: await _fallback());
    final doc = pw.Document(title: title, creator: 'FamilyRecipes', theme: theme);

    final images = <String, pw.ImageProvider>{};
    for (final r in recipes) {
      for (final p in r.photoIds) {
        try {
          final b = await photo(r, p);
          if (b != null) images[p] = pw.MemoryImage(b);
        } catch (_) {}
      }
    }

    final ordered = List.of(recipes)
      ..sort((a, b) {
        final c = a.category.index.compareTo(b.category.index);
        return c != 0 ? c : a.displayTitle.toLowerCase().compareTo(b.displayTitle.toLowerCase());
      });

    pw.PageTheme pageTheme() => pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.fromLTRB(46, 40, 36, 36),
          buildBackground: (ctx) => pw.FullPage(
            ignoreMargins: true,
            child: pw.Container(
              color: _paper,
              child: pw.Stack(children: [
                pw.Positioned(
                  left: 30,
                  top: 0,
                  bottom: 0,
                  child: pw.Container(width: 1, color: const PdfColor.fromInt(0xFFE39A84)),
                ),
              ]),
            ),
          ),
        );

    pw.Widget footer(pw.Context ctx) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 8),
          child: pw.Text('$title · ${ctx.pageNumber} / ${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 8, color: _muted)),
        );

    if (ordered.length > 1) {
      doc.addPage(pw.MultiPage(
        pageTheme: pageTheme(),
        footer: footer,
        build: (ctx) => _index(title, ordered, hand),
      ));
    }
    for (final r in ordered) {
      doc.addPage(pw.MultiPage(
        pageTheme: pageTheme(),
        footer: footer,
        build: (ctx) => _recipe(r, images, hand, lookup),
      ));
    }
    return doc.save();
  }

  /// Voce della lista della spesa, con la casella da spuntare.
  static pw.Widget _shopItem(ShoppingItem i) => pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 5),
        decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.6))),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Container(
            width: 10,
            height: 10,
            margin: const pw.EdgeInsets.only(top: 2, right: 8),
            decoration: pw.BoxDecoration(border: pw.Border.all(color: _muted, width: 0.8)),
          ),
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(i.name, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: _ink)),
              pw.Text(i.recipes.join(', '), style: const pw.TextStyle(fontSize: 8, color: _muted)),
            ]),
          ),
          pw.SizedBox(width: 8),
          pw.Text(i.amountText, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: _ink)),
        ]),
      );

  /// PDF del menù di un evento: prima il menù (data, luogo, commensali, piatti e chi li prepara), poi la
  /// lista della spesa dei piatti presi dall'app, divisa per persona se a preparare sono in più.
  /// [shopping]: persona ('' = senza nome, null = tutti insieme) → voci.
  static Future<Uint8List> buildEvent({
    required MenuEvent event,
    required Recipe? Function(String id) byId,
    required Map<String?, List<ShoppingItem>> shopping,
    required String Function(String? cook) cookLabel,
  }) async {
    final base = await _asset('NotoSans-Regular.ttf');
    final bold = await _asset('NotoSans-Bold.ttf');
    final hand = _latin.contains(L10n.code) ? await _asset('PatrickHand-Regular.ttf') : bold;
    final theme = pw.ThemeData.withFont(base: base, bold: bold, fontFallback: await _fallback());
    final title = event.displayTitle;
    final doc = pw.Document(title: title, creator: 'FamilyRecipes', theme: theme);
    final pageTheme = pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(36, 32, 36, 30),
      buildBackground: (ctx) => pw.FullPage(ignoreMargins: true, child: pw.Container(color: _paper)),
    );
    pw.Widget footer(pw.Context ctx) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 6),
          child: pw.Text('$title · ${ctx.pageNumber} / ${ctx.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: _muted)),
        );
    String when() {
      final d = event.day;
      if (d == null) return tr('event.noDate');
      try {
        return DateFormat('EEEE d MMMM y', L10n.code).format(d);
      } catch (_) {
        return fmtDate(d);
      }
    }

    pw.Widget info(String label, String value) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 3),
          child: pw.RichText(
            text: pw.TextSpan(children: [
              pw.TextSpan(text: '$label: ', style: pw.TextStyle(fontSize: 11, color: _muted, fontWeight: pw.FontWeight.bold)),
              pw.TextSpan(text: value, style: const pw.TextStyle(fontSize: 11, color: _ink)),
            ]),
          ),
        );
    pw.Widget cell(String t, {bool head = false}) => pw.Padding(
          padding: const pw.EdgeInsets.all(5),
          child: pw.Text(t, style: pw.TextStyle(fontSize: head ? 10 : 11, color: _ink, fontWeight: head ? pw.FontWeight.bold : null)),
        );

    doc.addPage(pw.MultiPage(
      pageTheme: pageTheme,
      footer: footer,
      build: (ctx) => [
        pw.Text(title, style: pw.TextStyle(font: hand, fontSize: 32, color: _accent)),
        pw.SizedBox(height: 6),
        info(tr('event.date'), when()),
        if (event.location.trim().isNotEmpty) info(tr('event.location'), event.location.trim()),
        info(tr('event.guests'), [
          '${event.guests}',
          if (event.people.isNotEmpty) tr('event.confirmed', {'n': event.confirmedCount, 'tot': event.people.length}),
        ].join(' – ')),
        if (event.people.isNotEmpty)
          info(tr('event.names'), [for (final p in event.people) p.confirmed ? '${p.name} (OK)' : p.name].join(', ')),
        pw.SizedBox(height: 10),
        pw.Table(
          border: pw.TableBorder.all(color: _line, width: 0.8),
          columnWidths: const {0: pw.FlexColumnWidth(3), 1: pw.FlexColumnWidth(1.5), 2: pw.FlexColumnWidth(1.6)},
          children: [
            pw.TableRow(decoration: const pw.BoxDecoration(color: _line), children: [
              cell(tr('event.dish'), head: true),
              cell(tr('recipe.category'), head: true),
              cell(tr('plan.cooks'), head: true),
            ]),
            for (final d in event.dishes)
              pw.TableRow(children: [
                cell(d.recipeId != null && byId(d.recipeId!) != null ? byId(d.recipeId!)!.displayTitle : d.title),
                cell(d.recipeId != null && byId(d.recipeId!) != null ? categoryLabel(byId(d.recipeId!)!.category) : ''),
                cell(d.cook.isEmpty ? '' : d.cook),
              ]),
          ],
        ),
        if (event.notes.trim().isNotEmpty) ...[
          pw.SizedBox(height: 12),
          for (final part in _chunks(event.notes.trim())) pw.Text(part, style: _paragraph),
        ],
      ],
    ));
    for (final e in shopping.entries) {
      if (e.value.isEmpty) continue;
      doc.addPage(pw.MultiPage(
        pageTheme: pageTheme,
        footer: footer,
        build: (ctx) => [
          pw.Text(e.key == null ? tr('shop.title') : tr('shop.forCook', {'name': cookLabel(e.key)}),
              style: pw.TextStyle(font: hand, fontSize: 28, color: _accent)),
          pw.Text('$title · ${tr('recipe.people', {'n': event.guests})}', style: const pw.TextStyle(fontSize: 10, color: _muted)),
          pw.SizedBox(height: 10),
          for (final i in e.value) _shopItem(i),
        ],
      ));
    }
    return doc.save();
  }

  /// PDF della settimana: tabella giorni × pasti e lista della spesa (con le caselle da spuntare).
  static Future<Uint8List> buildWeek({
    required String title,
    required DateTime start,
    required List<Meal> meals,
    required MealPlan plan,
    required Recipe? Function(String id) byId,
    required List<ShoppingItem>? shopping,
    bool includePlan = true,
    Map<String, List<ShoppingItem>> byCook = const {},
    String Function(String? cook)? cookLabel,
    List<({String day, Meal meal, String menu, int servings, String course, String cook})> menuRows = const [],
  }) async {
    final base = await _asset('NotoSans-Regular.ttf');
    final bold = await _asset('NotoSans-Bold.ttf');
    final hand = _latin.contains(L10n.code) ? await _asset('PatrickHand-Regular.ttf') : bold;
    final theme = pw.ThemeData.withFont(base: base, bold: bold, fontFallback: await _fallback());
    final doc = pw.Document(title: title, creator: 'FamilyRecipes', theme: theme);
    pw.PageTheme pageTheme(PdfPageFormat f) => pw.PageTheme(
          pageFormat: f,
          margin: const pw.EdgeInsets.fromLTRB(30, 28, 30, 28),
          buildBackground: (ctx) => pw.FullPage(ignoreMargins: true, child: pw.Container(color: _paper)),
        );
    pw.Widget footer(pw.Context ctx) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 6),
          child: pw.Text('$title · ${ctx.pageNumber} / ${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 8, color: _muted)),
        );
    final days = [for (var i = 0; i < 7; i++) start.add(Duration(days: i))];
    final dayFmt = DateFormat('EEE d', L10n.code);
    String dayLabel(DateTime d) {
      try {
        return dayFmt.format(d);
      } catch (_) {
        return fmtDate(d);
      }
    }

    if (includePlan) {
      doc.addPage(pw.MultiPage(
        pageTheme: pageTheme(PdfPageFormat.a4.landscape),
        footer: footer,
        build: (ctx) => [
          pw.Text(title, style: pw.TextStyle(font: hand, fontSize: 28, color: _accent)),
          pw.SizedBox(height: 8),
          pw.Table(
            border: pw.TableBorder.all(color: _line, width: 0.8),
            columnWidths: {0: const pw.FixedColumnWidth(70)},
            defaultVerticalAlignment: pw.TableCellVerticalAlignment.top,
            children: [
              pw.TableRow(decoration: const pw.BoxDecoration(color: _line), children: [
                pw.SizedBox(),
                for (final d in days)
                  pw.Padding(
                    padding: const pw.EdgeInsets.all(4),
                    child: pw.Text(dayLabel(d), style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _ink)),
                  ),
              ]),
              for (final m in meals)
                pw.TableRow(children: [
                  pw.Padding(
                    padding: const pw.EdgeInsets.all(4),
                    child: pw.Text(mealLabel(m), style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: _accent)),
                  ),
                  for (final d in days)
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(4),
                      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                        for (final e in plan.entries(planDay(d), m))
                          if (byId(e.recipeId) case final r?)
                            pw.Padding(
                              padding: const pw.EdgeInsets.only(bottom: 3),
                              child: pw.Text(
                                  '${r.displayTitle} (${e.servings})${e.cooks.isEmpty ? '' : ' – ${{...e.cooks.values}.join(', ')}'}',
                                  style: const pw.TextStyle(fontSize: 8.5, color: _ink)),
                            ),
                      ]),
                    ),
                ]),
            ],
          ),
          pw.SizedBox(height: 6),
          pw.Text(tr('plan.pdfNote'), style: const pw.TextStyle(fontSize: 8, color: _muted)),
        ],
      ));
    }
    // Una pagina per la lista di tutti e, se il menù è diviso, una per ogni persona.
    void shoppingPage(String heading, List<ShoppingItem> shopping) => doc.addPage(pw.MultiPage(
      pageTheme: pageTheme(PdfPageFormat.a4),
      footer: footer,
      build: (ctx) => [
        pw.Text(heading, style: pw.TextStyle(font: hand, fontSize: 28, color: _accent)),
        pw.Text(title, style: const pw.TextStyle(fontSize: 10, color: _muted)),
        pw.SizedBox(height: 10),
        if (shopping.isEmpty) pw.Text(tr('shop.empty'), style: _body),
        for (final i in shopping)
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 5),
            decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.6))),
            child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Container(
                width: 10,
                height: 10,
                margin: const pw.EdgeInsets.only(top: 2, right: 8),
                decoration: pw.BoxDecoration(border: pw.Border.all(color: _muted, width: 0.8)),
              ),
              pw.Expanded(
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Text(i.name, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: _ink)),
                  pw.Text(i.recipes.join(', '), style: const pw.TextStyle(fontSize: 8, color: _muted)),
                ]),
              ),
              pw.SizedBox(width: 8),
              pw.Text(i.amountText, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: _ink)),
            ]),
          ),
      ],
    ));
    // Modulo dei menù: solo titoli, date e persone, senza ingredienti.
    if (menuRows.isNotEmpty) {
      String day(String d) {
        final t = DateTime.tryParse(d);
        if (t == null) return d;
        try {
          return DateFormat('EEE d MMM', L10n.code).format(t);
        } catch (_) {
          return fmtDate(t);
        }
      }

      pw.Widget cell(String t, {bool bold = false}) => pw.Padding(
            padding: const pw.EdgeInsets.all(4),
            child: pw.Text(t,
                style: pw.TextStyle(fontSize: 9.5, color: _ink, fontWeight: bold ? pw.FontWeight.bold : null)),
          );
      doc.addPage(pw.MultiPage(
        pageTheme: pageTheme(PdfPageFormat.a4),
        footer: footer,
        build: (ctx) => [
          pw.Text(tr('plan.menuForm'), style: pw.TextStyle(font: hand, fontSize: 28, color: _accent)),
          pw.Text(title, style: const pw.TextStyle(fontSize: 10, color: _muted)),
          pw.SizedBox(height: 10),
          pw.Table(
            border: pw.TableBorder.all(color: _line, width: 0.8),
            columnWidths: const {
              0: pw.FlexColumnWidth(1.3),
              1: pw.FlexColumnWidth(1.6),
              2: pw.FlexColumnWidth(2.6),
              3: pw.FlexColumnWidth(1.6),
            },
            children: [
              pw.TableRow(decoration: const pw.BoxDecoration(color: _line), children: [
                cell(tr('xls.day'), bold: true),
                cell(tr('xls.menu'), bold: true),
                cell(tr('xls.course'), bold: true),
                cell(tr('plan.cooks'), bold: true),
              ]),
              for (final (i, r) in menuRows.indexed)
                pw.TableRow(children: [
                  // Data, pasto e menù solo sulla prima riga di ogni menù.
                  cell(i > 0 && menuRows[i - 1].day == r.day && menuRows[i - 1].meal == r.meal && menuRows[i - 1].menu == r.menu
                      ? ''
                      : '${day(r.day)}\n${mealLabel(r.meal)}'),
                  cell(i > 0 && menuRows[i - 1].day == r.day && menuRows[i - 1].meal == r.meal && menuRows[i - 1].menu == r.menu
                      ? ''
                      : '${r.menu} (${r.servings})',
                      bold: true),
                  cell(r.course),
                  cell(r.cook.isEmpty ? (cookLabel?.call('') ?? '') : r.cook),
                ]),
            ],
          ),
        ],
      ));
    }
    if (shopping != null) shoppingPage(tr('shop.title'), shopping);
    var pages = 0;
    for (final c in byCook.entries) {
      if (c.value.isEmpty) continue;
      pages++;
      shoppingPage(tr('shop.forCook', {'name': cookLabel?.call(c.key) ?? c.key}), c.value);
    }
    if (shopping == null && pages == 0) shoppingPage(tr('shop.title'), const []);
    return doc.save();
  }

  static List<pw.Widget> _index(String title, List<Recipe> recipes, pw.Font hand) {
    final out = <pw.Widget>[
      pw.Text('FamilyRecipes', style: const pw.TextStyle(fontSize: 10, color: _muted)),
      pw.Text(title, style: pw.TextStyle(font: hand, fontSize: 34, color: _accent)),
      pw.Text(
          '${tr('pdf.generated', {'date': fmtDate(DateTime.now())})} · ${trn('book.recipes', recipes.length)}',
          style: const pw.TextStyle(fontSize: 10, color: _muted)),
      pw.Container(height: 1.5, color: _accent, margin: const pw.EdgeInsets.only(top: 8, bottom: 6)),
      pw.Text(tr('pdf.index'), style: pw.TextStyle(font: hand, fontSize: 24, color: _ink)),
    ];
    for (final c in RecipeCategory.values) {
      final list = recipes.where((r) => r.category == c).toList();
      if (list.isEmpty) continue;
      out.add(pw.Padding(
        padding: const pw.EdgeInsets.only(top: 10, bottom: 2),
        child: pw.Text(categoryLabel(c), style: pw.TextStyle(font: hand, fontSize: 19, color: _accent)),
      ));
      for (final r in list) {
        out.add(pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.6))),
          child: pw.Row(children: [
            pw.Expanded(child: pw.Text(r.displayTitle, style: _body)),
            pw.Text(
                [
                  difficultyLabel(r.difficulty),
                  if (r.totalMinutes > 0) fmtMinutes(r.totalMinutes),
                ].join(' · '),
                style: const pw.TextStyle(fontSize: 9, color: _muted)),
          ]),
        ));
      }
    }
    return out;
  }

  static List<pw.Widget> _recipe(
      Recipe r, Map<String, pw.ImageProvider> images, pw.Font hand, Map<String, Recipe> lookup) {
    pw.Widget info(String label, String value) => pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: _line, width: 0.8),
            borderRadius: pw.BorderRadius.circular(4),
          ),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(label.toUpperCase(), style: const pw.TextStyle(fontSize: 7, color: _muted, letterSpacing: 0.6)),
            pw.Text(value, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _ink)),
          ]),
        );

    pw.Widget section(String t) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 14, bottom: 4),
          child: pw.Text(t, style: pw.TextStyle(font: hand, fontSize: 22, color: _accent)),
        );

    final cover = r.coverPhoto == null ? null : images[r.coverPhoto];
    final out = <pw.Widget>[
      pw.Text(categoryLabel(r.category).toUpperCase(),
          style: const pw.TextStyle(fontSize: 9, color: _accent, letterSpacing: 1.2)),
      pw.Text(r.displayTitle, style: pw.TextStyle(font: hand, fontSize: 32, color: _ink)),
      if (r.createdByName.isNotEmpty)
        pw.Text(tr('recipe.by', {'name': r.createdByName}), style: const pw.TextStyle(fontSize: 9, color: _muted)),
      pw.SizedBox(height: 8),
      if (cover != null)
        pw.ClipRRect(
          horizontalRadius: 6,
          verticalRadius: 6,
          child: pw.Container(
            height: 220,
            width: double.infinity,
            child: pw.Image(cover, fit: pw.BoxFit.cover),
          ),
        ),
      pw.SizedBox(height: 8),
      pw.Wrap(spacing: 6, runSpacing: 6, children: [
        info(tr('recipe.difficulty'), difficultyLabel(r.difficulty)),
        if (r.prepMinutes > 0) info(tr('recipe.prep'), fmtMinutes(r.prepMinutes)),
        if (r.cookMinutes > 0) info(tr('recipe.cook'), fmtMinutes(r.cookMinutes)),
        if (r.servings > 0) info(tr('recipe.servings'), tr('recipe.people', {'n': r.servings})),
        info(tr('recipe.cost'), costLabel(r.cost)),
      ]),
      // Testi lunghi a pezzi: un unico blocco più alto di una pagina non si può stampare.
      for (final (i, part) in _chunks(r.intro).indexed)
        pw.Padding(
          padding: pw.EdgeInsets.only(top: i == 0 ? 10 : 4),
          child: pw.Text(part, style: _paragraph),
        ),
    ];

    if (r.category == RecipeCategory.menu && r.menuCourses.isNotEmpty) {
      out.add(section(tr('recipe.courses')));
      for (final mc in r.menuCourses) {
        final c = mc.id == null ? null : lookup[mc.id];
        final valid = c != null && c.id != r.id && c.category != RecipeCategory.menu;
        if (!valid && mc.title.isEmpty) continue;
        out.add(pw.Bullet(
          text: valid ? '${c.displayTitle}  (${categoryLabel(c.category)})' : mc.title,
          style: _body,
          bulletColor: _accent,
        ));
      }
    }

    if (r.ingredients.isNotEmpty) {
      out.add(section(tr('recipe.ingredients')));
      if (r.servings > 0) {
        out.add(pw.Text(tr('recipe.dosesFor', {'n': r.servings}),
            style: const pw.TextStyle(fontSize: 9, color: _muted)));
      }
      out.add(pw.Table(
        columnWidths: const {0: pw.FlexColumnWidth(3), 1: pw.FlexColumnWidth(1.4)},
        children: [
          for (final i in r.ingredients)
            pw.TableRow(
              decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.6))),
              children: [
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 3),
                  child: pw.Text(i.name, style: _body),
                ),
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 3),
                  child: pw.Text(i.amount,
                      textAlign: pw.TextAlign.right,
                      style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold, color: _ink)),
                ),
              ],
            ),
        ],
      ));
    }

    if (r.steps.isNotEmpty) {
      out.add(section(tr('recipe.steps')));
      for (var n = 0; n < r.steps.length; n++) {
        final s = r.steps[n];
        final pics = s.photos.map((p) => images[p]).whereType<pw.ImageProvider>().toList();
        final parts = _chunks(s.text);
        out.add(pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 8),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Container(
              width: 20,
              height: 20,
              alignment: pw.Alignment.center,
              decoration: const pw.BoxDecoration(color: _accent, shape: pw.BoxShape.circle),
              child: pw.Text('${n + 1}',
                  style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.white)),
            ),
            pw.SizedBox(width: 8),
            pw.Expanded(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                if (parts.isNotEmpty) pw.Text(parts.first, style: _paragraph),
                if (pics.isNotEmpty && parts.length <= 1)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(top: 5),
                    child: pw.Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final p in pics)
                        pw.ClipRRect(
                          horizontalRadius: 4,
                          verticalRadius: 4,
                          child: pw.Image(p, width: 120, height: 90, fit: pw.BoxFit.cover),
                        ),
                    ]),
                  ),
              ]),
            ),
          ]),
        ));
        // Il resto di un passaggio lungo, allineato al testo del passaggio.
        for (final part in parts.skip(1)) {
          out.add(pw.Padding(
            padding: const pw.EdgeInsets.only(left: 28, bottom: 6),
            child: pw.Text(part, style: _paragraph),
          ));
        }
        if (pics.isNotEmpty && parts.length > 1) {
          out.add(pw.Padding(
            padding: const pw.EdgeInsets.only(left: 28, bottom: 8),
            child: pw.Wrap(spacing: 6, runSpacing: 6, children: [
              for (final p in pics)
                pw.ClipRRect(
                  horizontalRadius: 4,
                  verticalRadius: 4,
                  child: pw.Image(p, width: 120, height: 90, fit: pw.BoxFit.cover),
                ),
            ]),
          ));
        }
      }
    }

    if (r.tips.trim().isNotEmpty) {
      out.add(section(tr('recipe.tips')));
      for (final part in _chunks(r.tips)) {
        out.add(pw.Container(
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(
            color: const PdfColor.fromInt(0xFFFBEBC8),
            borderRadius: pw.BorderRadius.circular(4),
          ),
          child: pw.Text(part, style: _paragraph),
        ));
      }
    }
    return out;
  }

  /// Divide un testo in pezzi da stampare uno dopo l'altro: per paragrafi e, se un paragrafo è
  /// lunghissimo, ogni [maxWords] parole (così nessun pezzo supera l'altezza di una pagina).
  static List<String> _chunks(String text, {int maxWords = 120}) {
    final out = <String>[];
    for (final para in text.trim().split(RegExp(r'\n\s*\n|\n'))) {
      final words = para.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
      for (var i = 0; i < words.length; i += maxWords) {
        var piece = words.sublist(i, (i + maxWords).clamp(0, words.length)).join(' ');
        // Una "parola" enorme (testo senza spazi) va spezzata anche lei.
        while (piece.length > 1500) {
          out.add(piece.substring(0, 1500));
          piece = piece.substring(1500);
        }
        if (piece.isNotEmpty) out.add(piece);
      }
    }
    return out;
  }
}

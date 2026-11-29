import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n.dart';
import '../main.dart';
import '../models.dart';
import '../services/app_state.dart';
import '../services/dose_scaler.dart';
import '../services/excel_form.dart';
import '../services/pdf_export.dart';
import '../services/shopping_list.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'pro_screen.dart';

bool get _comma => !decimalPointLanguages.contains(L10n.code);

String _dayLabel(DateTime d, {bool long = false}) {
  try {
    return DateFormat(long ? 'EEEE d MMMM' : 'EEE d MMM', L10n.code).format(d);
  } catch (_) {
    return fmtDate(d);
  }
}

String weekTitle(DateTime start) =>
    tr('plan.weekOf', {'from': _dayLabel(start), 'to': _dayLabel(start.add(const Duration(days: 6)))});

List<({String day, Meal meal, PlanEntry entry})> _weekEntries(DateTime start) => appState.plan.range(start, 7);

/// Scheda "Pianificazione": i pasti della settimana, giorno per giorno, con la lista della spesa.
class PlannerTab extends StatefulWidget {
  const PlannerTab({super.key});

  @override
  State<PlannerTab> createState() => _PlannerTabState();
}

class _PlannerTabState extends State<PlannerTab> {
  // Resta sulla settimana scelta finché l'app è aperta.
  static DateTime? _week;

  DateTime get _start => _week ??= weekStart(DateTime.now());

  void _move(int weeks) => setState(() => _week = _start.add(Duration(days: 7 * weeks)));

  /// Settimana non pianificabile (senza Pro, oltre le settimane di prova): solo lettura.
  bool _locked = false;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final nb = NotebookColors.of(context);
        _locked = !appState.canPlanWeek(_start);
        final today = planDay(DateTime.now());
        final meals = appState.plan.meals;
        return ListView(padding: const EdgeInsets.fromLTRB(4, 6, 10, 96), children: [
          Row(children: [
            IconButton(tooltip: tr('plan.prevWeek'), icon: const Icon(Icons.chevron_left), onPressed: () => _move(-1)),
            Expanded(
              child: InkWell(
                onTap: () => setState(() => _week = weekStart(DateTime.now())),
                child: Text(weekTitle(_start),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: handFont, fontSize: 22, color: nb.ink)),
              ),
            ),
            IconButton(tooltip: tr('plan.nextWeek'), icon: const Icon(Icons.chevron_right), onPressed: () => _move(1)),
          ]),
          Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
            FilledButton.icon(
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => ShoppingScreen(start: _start))),
              icon: const Icon(Icons.shopping_cart_outlined),
              label: Text(tr('shop.title')),
            ),
            OutlinedButton.icon(
              onPressed: () => exportWeek(context, _start),
              icon: const Icon(Icons.ios_share),
              label: Text(tr('shop.export')),
            ),
            PopupMenuButton<String>(
              tooltip: tr('plan.more'),
              onSelected: (v) => switch (v) {
                'import' => _importExcel(context),
                'meals' => _chooseMeals(context),
                'clear' => _clear(context),
                _ => null,
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'import', child: _menuRow(Icons.file_open_outlined, tr('plan.importExcel'))),
                PopupMenuItem(value: 'meals', child: _menuRow(Icons.tune, tr('plan.meals'))),
                PopupMenuItem(value: 'clear', child: _menuRow(Icons.delete_sweep_outlined, tr('plan.clear'))),
              ],
              child: const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.more_horiz)),
            ),
          ]),
          if (!appState.isPro) ...[
            const SizedBox(height: 6),
            if (_locked)
              ProTeaser(icon: Icons.calendar_month_outlined, text: tr('plan.trialOver', {'n': AppState.trialWeeks}))
            else
              Card(
                margin: const EdgeInsets.symmetric(vertical: 4),
                child: ListTile(
                  dense: true,
                  leading: Icon(Icons.hourglass_bottom, color: nb.accent),
                  title: Text(tr('plan.trial', {'n': appState.trialWeeksUsed, 'max': AppState.trialWeeks})),
                  trailing: TextButton(onPressed: () => openPro(context), child: const Text('Pro')),
                ),
              ),
          ],
          const SizedBox(height: 6),
          for (var i = 0; i < 7; i++) _day(context, _start.add(Duration(days: i)), meals, today),
        ]);
      },
    );
  }

  Widget _menuRow(IconData icon, String text) =>
      Row(children: [Icon(icon, size: 20), const SizedBox(width: 10), Flexible(child: Text(text))]);

  Widget _day(BuildContext context, DateTime d, List<Meal> meals, String today) {
    final nb = NotebookColors.of(context);
    final key = planDay(d);
    final isToday = key == today;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 5),
      shape: isToday
          ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: nb.accent, width: 1.5))
          : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 6, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_dayLabel(d, long: true),
              style: TextStyle(fontFamily: handFont, fontSize: 21, color: isToday ? nb.accent : nb.ink)),
          for (final m in meals) _meal(context, key, m),
        ]),
      ),
    );
  }

  Widget _meal(BuildContext context, String day, Meal meal) {
    final scheme = Theme.of(context).colorScheme;
    final entries = appState.plan.entries(day, meal);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 92,
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(mealLabel(meal),
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant)),
          ),
        ),
        Expanded(
          child: Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            for (var i = 0; i < entries.length; i++) _entryChip(context, day, meal, i, entries[i]),
            if (!_locked)
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: tr('plan.add'),
                icon: const Icon(Icons.add_circle_outline),
                onPressed: () => _add(context, day, meal),
              ),
          ]),
        ),
      ]),
    );
  }

  Widget _entryChip(BuildContext context, String day, Meal meal, int i, PlanEntry e) {
    final r = appState.recipeById(e.recipeId);
    final who = cooksText(e);
    return InputChip(
      label: Text(
          '${r?.displayTitle ?? tr('plan.gone')} · ${trn('plan.portions', e.servings)}${who.isEmpty ? '' : ' · $who'}',
          overflow: TextOverflow.ellipsis),
      avatar: who.isEmpty ? null : const Icon(Icons.person_outline, size: 18),
      onPressed: r == null || _locked
          ? null
          : () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => _EntrySheet(day: day, meal: meal, index: i),
              ),
      onDeleted: () => appState.planRemove(day, meal, i),
      deleteButtonTooltipMessage: tr('common.delete'),
    );
  }

  Future<void> _add(BuildContext context, String day, Meal meal) async {
    final r = await pickRecipe(context);
    if (r == null || !context.mounted) return;
    final n = await askServings(context, r.servings > 0 ? r.servings : 2);
    if (n == null) return;
    await appState.planAdd(day, meal, PlanEntry(recipeId: r.id, servings: n));
  }

  Future<void> _chooseMeals(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        builder: (ctx) => ListenableBuilder(
          listenable: appState,
          builder: (ctx, _) => SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Text(tr('plan.meals'), style: const TextStyle(fontFamily: handFont, fontSize: 24)),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(tr('plan.mealsInfo'), style: TextStyle(color: Theme.of(ctx).colorScheme.onSurfaceVariant)),
              ),
              for (final m in Meal.values)
                CheckboxListTile(
                  title: Text(mealLabel(m)),
                  value: baseMeals.contains(m) || appState.plan.extraMeals.contains(m),
                  onChanged: baseMeals.contains(m) ? null : (v) => appState.setExtraMeal(m, v == true),
                ),
            ]),
          ),
        ),
      );

  Future<void> _clear(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('plan.clearTitle')),
        content: Text(weekTitle(_start)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('common.cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('common.delete'))),
        ],
      ),
    );
    if (ok == true) await appState.planClearWeek(_start);
  }

  Future<void> _importExcel(BuildContext context) async {
    try {
      final res = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['xlsx'], withData: true);
      final f = res?.files.single;
      final bytes = f?.bytes ?? (f?.path == null ? null : await File(f!.path!).readAsBytes());
      if (bytes == null) return;
      final r = ExcelForm.importWeek(bytes, appState.recipes.where(appState.canOpen).toList());
      final skipped = await appState.planImport(r.entries);
      if (context.mounted) {
        showSnack(context, tr('plan.imported', {'n': r.entries.length - skipped, 'missing': r.missing}));
        if (skipped > 0) await showProOffer(context, tr('plan.trialOver', {'n': AppState.trialWeeks}));
      }
    } catch (_) {
      if (context.mounted) showSnack(context, tr('import.badFile'));
    }
  }
}

/// Nomi di chi prepara qualcosa nella voce, senza ripetizioni ("Anna, Marco").
String cooksText(PlanEntry e) => {...e.cooks.values}.join(', ');

/// Voce del piano: porzioni e chi prepara cosa (per un menù, portata per portata).
class _EntrySheet extends StatelessWidget {
  final String day;
  final Meal meal;
  final int index;
  const _EntrySheet({required this.day, required this.meal, required this.index});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final list = appState.plan.entries(day, meal);
        if (index >= list.length) return const SizedBox.shrink();
        final e = list[index];
        final r = appState.recipeById(e.recipeId);
        if (r == null) return const SizedBox.shrink();
        final courses = r.category == RecipeCategory.menu ? r.menuCourses : const <MenuCourse>[];
        final scheme = Theme.of(context).colorScheme;
        Widget who(String id, String title, {String inherited = ''}) {
          final name = e.cookOf(id);
          return ListTile(
            dense: true,
            leading: const Icon(Icons.person_outline),
            title: Text(title),
            trailing: Text(
              name.isNotEmpty ? name : (inherited.isNotEmpty ? inherited : tr('plan.cookNone')),
              style: TextStyle(
                fontWeight: name.isNotEmpty ? FontWeight.w700 : FontWeight.normal,
                color: name.isNotEmpty ? null : scheme.onSurfaceVariant,
              ),
            ),
            onTap: () async {
              final n = await askCook(context, name);
              if (n != null) await appState.planSetCook(day, meal, index, id, n);
            },
          );
        }

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(8, 16, 8, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(r.displayTitle, style: const TextStyle(fontFamily: handFont, fontSize: 24)),
              ),
              ListTile(
                leading: const Icon(Icons.people_outline),
                title: Text(tr('plan.portionsTitle')),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    onPressed: e.servings > 1 ? () => appState.planSetServings(day, meal, index, e.servings - 1) : null,
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text('${e.servings}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                  IconButton(
                    onPressed: e.servings < 99 ? () => appState.planSetServings(day, meal, index, e.servings + 1) : null,
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ]),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(tr('plan.cooks'), style: TextStyle(fontWeight: FontWeight.w700, color: NotebookColors.of(context).accent)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
                child: Text(tr(courses.isEmpty ? 'plan.cookInfo' : 'plan.cooksInfo'),
                    style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant)),
              ),
              if (courses.isEmpty)
                who(r.id, tr('plan.cookTitle'))
              else ...[
                who(r.id, tr('plan.wholeMenu')),
                for (final c in courses) who(c.key, c.titleWith(appState.courseRecipe(c)), inherited: e.cookOf(r.id)),
              ],
            ]),
          ),
        );
      },
    );
  }
}

/// Nome di chi prepara: si scrive o si sceglie tra quelli già usati. '' = nessuno; null = annullato.
Future<String?> askCook(BuildContext context, String initial) {
  final c = TextEditingController(text: initial);
  final known = appState.plan.cooks;
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('plan.cookTitle')),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        TextField(
          controller: c,
          autofocus: known.isEmpty,
          maxLength: 40,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(hintText: tr('plan.cookHint')),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        if (known.isNotEmpty)
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final n in known) ActionChip(label: Text(n), onPressed: () => Navigator.pop(ctx, n)),
          ]),
      ]),
      actions: [
        if (initial.isNotEmpty) TextButton(onPressed: () => Navigator.pop(ctx, ''), child: Text(tr('plan.cookNone'))),
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('common.cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text(tr('common.ok'))),
      ],
    ),
  );
}

/// Elenco delle ricette (apribili) con la ricerca, per scegliere quella del pasto.
Future<Recipe?> pickRecipe(BuildContext context) => showModalBottomSheet<Recipe>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => const FractionallySizedBox(heightFactor: 0.85, child: _RecipePicker()),
    );

class _RecipePicker extends StatefulWidget {
  const _RecipePicker();

  @override
  State<_RecipePicker> createState() => _RecipePickerState();
}

class _RecipePickerState extends State<_RecipePicker> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final all = appState.sortedForList(appState.recipes.where(appState.canOpen));
    final list = all.where((r) => r.matchesSearch(_q.text)).toList()
      ..sort((a, b) => a.category.index.compareTo(b.category.index));
    return SafeArea(
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            controller: _q,
            autofocus: false,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: tr('plan.pickHint')),
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? Center(child: Text(all.isEmpty ? tr('plan.noRecipes') : tr('search.none')))
              : ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (ctx, i) {
                    final r = list[i];
                    final head = i == 0 || list[i - 1].category != r.category;
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (head)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                          child: Text(categoryLabel(r.category),
                              style: TextStyle(fontWeight: FontWeight.w700, color: NotebookColors.of(ctx).accent)),
                        ),
                      ListTile(
                        dense: true,
                        leading: RecipeThumb(recipe: r, size: 40),
                        title: Text(r.displayTitle),
                        subtitle: r.servings > 0 ? Text(tr('recipe.people', {'n': r.servings})) : null,
                        onTap: () => Navigator.pop(ctx, r),
                      ),
                    ]);
                  },
                ),
        ),
      ]),
    );
  }
}

/// Porzioni da 1 a 99 con − e +.
Future<int?> askServings(BuildContext context, int initial) {
  var n = initial.clamp(1, 99);
  return showDialog<int>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(tr('plan.portionsTitle')),
        content: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton.filledTonal(onPressed: n > 1 ? () => set(() => n--) : null, icon: const Icon(Icons.remove)),
          SizedBox(
            width: 64,
            child: Text('$n', textAlign: TextAlign.center, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w600)),
          ),
          IconButton.filledTonal(onPressed: n < 99 ? () => set(() => n++) : null, icon: const Icon(Icons.add)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('common.cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, n), child: Text(tr('common.ok'))),
        ],
      ),
    ),
  );
}

List<ShoppingItem> _shopping(DateTime start, {String? cook}) => ShoppingList.build(
      [for (final e in _weekEntries(start)) e.entry],
      appState.recipeById,
      comma: _comma,
      pantryLabel: tr('shop.pantry'),
      eggsLabel: tr('shop.eggs'),
      cook: cook,
    );

List<String> _cooks(DateTime start) => ShoppingList.cooks([for (final e in _weekEntries(start)) e.entry], appState.recipeById);

/// Nome della lista per [cook]: null = tutti, '' = la parte che non prepara ancora nessuno.
String cookLabel(String? cook) =>
    cook == null ? tr('shop.all') : (cook.isEmpty ? tr('shop.unassigned') : cook);

/// Un solo pulsante "Esporta": poi si sceglie il formato (PDF o Excel).
Future<void> exportWeek(BuildContext context, DateTime start,
    {bool includePlan = true, String? cook, bool split = false}) async {
  final format = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(tr('shop.exportWhich'), style: const TextStyle(fontFamily: handFont, fontSize: 24)),
        ),
        ListTile(
          leading: const Icon(Icons.picture_as_pdf_outlined),
          title: const Text('PDF'),
          subtitle: Text(includePlan ? tr('plan.pdf') : tr('shop.title')),
          onTap: () => Navigator.pop(ctx, 'pdf'),
        ),
        ListTile(
          leading: const Icon(Icons.table_chart_outlined),
          title: const Text('Excel'),
          subtitle: Text(tr('shop.excelInfo')),
          onTap: () => Navigator.pop(ctx, 'xlsx'),
        ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (!context.mounted || format == null) return;
  format == 'pdf'
      ? await _sharePdf(context, start, includePlan: includePlan, cook: cook, split: split)
      : await _shareExcel(context, start, cook: cook);
}

const String _xlsxMime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

Future<void> _sharePdf(BuildContext context, DateTime start,
    {bool includePlan = true, String? cook, bool split = false}) async {
  showSnack(context, tr('pdf.creating'));
  final title = cook == null ? weekTitle(start) : '${weekTitle(start)} · ${cookLabel(cook)}';
  final cooks = cook == null ? _cooks(start) : const <String>[];
  // Menù diviso tra più persone: la spesa è divisa per persona (anche nel PDF della settimana).
  final perCook = cooks.isNotEmpty && (split || includePlan);
  try {
    final bytes = await PdfExport.buildWeek(
      title: title,
      start: start,
      meals: appState.plan.meals,
      plan: appState.plan,
      byId: appState.recipeById,
      shopping: perCook ? null : _shopping(start, cook: cook),
      includePlan: includePlan,
      byCook: perCook ? {for (final c in [...cooks, '']) c: _shopping(start, cook: c)} : const {},
      cookLabel: cookLabel,
      menuRows: cook == null ? ShoppingList.menuRows(_weekEntries(start), appState.recipeById) : const [],
    );
    if (!context.mounted) return;
    final name = includePlan ? tr('plan.title') : tr('shop.title');
    await saveThenOfferShare(context, bytes, PdfExport.fileName(cook == null ? name : '$name ${cookLabel(cook)}'),
        'application/pdf', title);
  } catch (e) {
    if (context.mounted) showSnack(context, tr('pdf.error', {'error': e}));
  }
}

Future<void> _shareExcel(BuildContext context, DateTime start, {String? cook}) async {
  try {
    final bytes = ExcelForm.exportWeek(_weekEntries(start), appState.recipeById,
        comma: _comma, cook: cook, cookLabel: cookLabel);
    await saveThenOfferShare(context, bytes, 'FamilyRecipes-${planDay(start)}.xlsx', _xlsxMime, weekTitle(start));
  } catch (_) {
    if (context.mounted) showSnack(context, tr('export.failed'));
  }
}

/// Prima salva il file sul telefono (si sceglie dove), poi offre di condividerlo. Se il salvataggio
/// non è disponibile o viene annullato, si può comunque condividere.
Future<void> saveThenOfferShare(
    BuildContext context, Uint8List bytes, String fileName, String mime, String text) async {
  Future<void> share() async {
    final f = File('${(await getTemporaryDirectory()).path}/$fileName');
    await f.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: mime)], text: text));
  }

  String? saved;
  try {
    saved = await FilePicker.saveFile(fileName: fileName, bytes: bytes);
  } catch (_) {}
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      duration: const Duration(seconds: 8),
      content: Text(saved != null ? tr('shop.saved', {'name': fileName}) : tr('shop.notSaved')),
      action: SnackBarAction(label: tr('backup.share'), onPressed: () => share()),
    ));
}

/// Lista della spesa della settimana: ingredienti sommati, da spuntare mentre si compra.
class ShoppingScreen extends StatefulWidget {
  final DateTime start;
  const ShoppingScreen({super.key, required this.start});

  @override
  State<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends State<ShoppingScreen> {
  final Set<String> _done = {};

  /// Cosa si vede: null = divisa per persona (se il menù è diviso) o tutta insieme; [_together] = tutto
  /// sommato; un nome (o '' = senza nome) = la lista di quella persona.
  String? _sel;
  static const String _together = '\u0000all';

  @override
  Widget build(BuildContext context) {
    final cooks = _cooks(widget.start);
    if (_sel != null && _sel != _together && _sel!.isNotEmpty && !cooks.contains(_sel)) _sel = null;
    final split = cooks.isNotEmpty && _sel == null;
    final single = _sel == null || _sel == _together ? null : _sel;
    // Gruppi da mostrare: (persona o null per tutti, voci).
    final groups = <(String?, List<ShoppingItem>)>[
      if (split)
        for (final c in [...cooks, '']) (c, _shopping(widget.start, cook: c))
      else
        (single, _shopping(widget.start, cook: single)),
    ]..removeWhere((g) => split && g.$2.isEmpty);
    final empty = groups.every((g) => g.$2.isEmpty);
    final scheme = Theme.of(context).colorScheme;
    final nb = NotebookColors.of(context);
    return TableclothBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: Text(tr('shop.title'))),
        // Esportazione sempre in vista, in basso.
        bottomNavigationBar: empty
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                  child: FilledButton.icon(
                    onPressed: () => exportWeek(context, widget.start, includePlan: false, cook: single, split: split),
                    icon: const Icon(Icons.ios_share),
                    label: Text(tr('shop.export')),
                  ),
                ),
              ),
        body: NotebookPage(
          child: ListView(padding: const EdgeInsets.fromLTRB(4, 8, 10, 24), children: [
            Text(weekTitle(widget.start),
                textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurfaceVariant)),
            if (cooks.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                child: Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 4, children: [
                  for (final c in <String?>[null, _together, ...cooks, ''])
                    ChoiceChip(
                      avatar: c == null
                          ? const Icon(Icons.groups_outlined, size: 18)
                          : (c == _together ? null : const Icon(Icons.person_outline, size: 18)),
                      label: Text(c == null ? tr('shop.split') : (c == _together ? tr('shop.together') : cookLabel(c))),
                      selected: _sel == c,
                      onSelected: (_) => setState(() => _sel = c),
                    ),
                ]),
              ),
            const SizedBox(height: 6),
            if (empty) EmptyState(icon: Icons.shopping_cart_outlined, title: tr('shop.empty'), hint: tr('shop.emptyHint')),
            for (final g in groups) ...[
              if (split)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 14, 12, 2),
                  child: Row(children: [
                    Icon(Icons.person_outline, color: nb.accent),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(tr('shop.forCook', {'name': cookLabel(g.$1)}),
                          style: TextStyle(fontFamily: handFont, fontSize: 22, color: nb.accent)),
                    ),
                  ]),
                ),
              for (final i in g.$2) _item(i, '${g.$1}|${i.name}', scheme),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _item(ShoppingItem i, String key, ColorScheme scheme) => CheckboxListTile(
        controlAffinity: ListTileControlAffinity.leading,
        value: _done.contains(key),
        onChanged: (v) => setState(() => v == true ? _done.add(key) : _done.remove(key)),
        title: Text(i.name,
            style: TextStyle(decoration: _done.contains(key) ? TextDecoration.lineThrough : null, fontWeight: FontWeight.w600)),
        subtitle: Text(i.recipes.join(', '), maxLines: i.pantry ? 6 : 2, overflow: TextOverflow.ellipsis),
        secondary: i.pantry
            ? Icon(Icons.kitchen_outlined, color: scheme.onSurfaceVariant)
            : Text(i.amountText, style: const TextStyle(fontWeight: FontWeight.w700)),
      );
}

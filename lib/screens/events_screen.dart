import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n.dart';
import '../main.dart';
import '../models.dart';
import '../services/dose_scaler.dart';
import '../services/excel_form.dart';
import '../services/pdf_export.dart';
import '../services/shopping_list.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/dish_picker.dart';
import 'planner_screen.dart' show saveThenOfferShare;

String _eventDay(MenuEvent e, {bool long = false}) {
  final d = e.day;
  if (d == null) return tr('event.noDate');
  try {
    return DateFormat(long ? 'EEEE d MMMM y' : 'EEE d MMM y', L10n.code).format(d);
  } catch (_) {
    return fmtDate(d);
  }
}

/// Apre un menù nuovo (vuoto) da compilare.
Future<void> newEventFlow(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute(builder: (_) => EventEditScreen(event: MenuEvent(), isNew: true)));

/// Scheda "Menù": i menù degli eventi (una cena, una festa), separati dalle ricette e dalla settimana.
class EventsTab extends StatelessWidget {
  const EventsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final list = appState.events;
        if (list.isEmpty) {
          return ListView(padding: const EdgeInsets.fromLTRB(8, 24, 12, 96), children: [
            EmptyState(
              icon: Icons.restaurant_menu,
              title: tr('event.empty'),
              hint: tr('event.emptyHint'),
              action: FilledButton.icon(
                onPressed: () => newEventFlow(context),
                icon: const Icon(Icons.add),
                label: Text(tr('event.new')),
              ),
            ),
          ]);
        }
        final today = planDay(DateTime.now());
        return ListView(padding: const EdgeInsets.fromLTRB(4, 8, 10, 96), children: [
          for (final (i, e) in list.indexed) ...[
            // Divisore prima del primo menù passato.
            if (e.date.isNotEmpty && e.date.compareTo(today) < 0 && (i == 0 || !(list[i - 1].date.isNotEmpty && list[i - 1].date.compareTo(today) < 0)))
              HandHeader(tr('event.past'), icon: Icons.history),
            _card(context, e),
          ],
        ]);
      },
    );
  }

  Widget _card(BuildContext context, MenuEvent e) {
    final scheme = Theme.of(context).colorScheme;
    final details = [
      _eventDay(e),
      if (e.location.trim().isNotEmpty) e.location.trim(),
      tr('recipe.people', {'n': e.guests}),
    ].join(' · ');
    final who = e.cooks;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 5),
      child: ListTile(
        leading: CircleAvatar(child: Icon(Icons.restaurant_menu, color: scheme.primary)),
        title: Text(e.displayTitle, style: const TextStyle(fontFamily: handFont, fontSize: 21)),
        subtitle: Text(
          [
            details,
            trn('event.dishes', e.dishes.length),
            if (who.isNotEmpty) who.join(', '),
          ].join('\n'),
        ),
        isThreeLine: true,
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => EventEditScreen(event: MenuEvent.fromJson(e.toJson()) ?? e))),
      ),
    );
  }
}

/// Menù di un evento: nome, data, luogo, commensali e piatti (ricette dell'app o solo nomi), ognuno con chi
/// lo prepara. Si salva uscendo; da qui si esporta il menù con la lista della spesa.
class EventEditScreen extends StatefulWidget {
  /// Copia di lavoro.
  final MenuEvent event;
  final bool isNew;
  const EventEditScreen({super.key, required this.event, this.isNew = false});

  @override
  State<EventEditScreen> createState() => _EventEditScreenState();
}

class _EventEditScreenState extends State<EventEditScreen> {
  MenuEvent get e => widget.event;
  late final _title = TextEditingController(text: e.title);
  late final _location = TextEditingController(text: e.location);
  late final _notes = TextEditingController(text: e.notes);
  bool _deleted = false;

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _collect() {
    e.title = _title.text.trim();
    e.location = _location.text.trim();
    e.notes = _notes.text.trim();
  }

  bool get _isEmpty => e.title.isEmpty && e.location.isEmpty && e.notes.isEmpty && e.dishes.isEmpty && e.date.isEmpty;

  Future<void> _save() async {
    if (_deleted) return;
    _collect();
    // Un menù nuovo lasciato vuoto non si salva.
    if (widget.isNew && _isEmpty) return;
    await appState.saveEvent(e);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: e.day ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 5),
    );
    if (d != null) setState(() => e.date = planDay(d));
  }

  Future<void> _addDish() async {
    final chosen = {for (final d in e.dishes) d.recipeId};
    final options = appState.sortedForList(appState.recipes.where(
        (r) => !r.deleted && r.category != RecipeCategory.menu && appState.canOpen(r) && !chosen.contains(r.id)));
    final picked = await showModalBottomSheet<MenuCourse>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => FractionallySizedBox(heightFactor: 0.85, child: DishPicker(options: options)),
    );
    if (picked != null) setState(() => e.dishes.add(EventDish(recipeId: picked.id, title: picked.title)));
  }

  Future<void> _setCook(EventDish d) async {
    final n = await askCook(context, d.cook);
    if (n != null) setState(() => d.cook = n);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('event.deleteTitle')),
        content: Text(e.displayTitle),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('common.cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('common.delete'))),
        ],
      ),
    );
    if (ok != true) return;
    _deleted = true;
    await appState.deleteEvent(e.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final nb = NotebookColors.of(context);
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _save();
      },
      child: TableclothBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            title: Text(widget.isNew ? tr('event.new') : tr('event.edit')),
            actions: [
              IconButton(
                tooltip: tr('shop.export'),
                icon: const Icon(Icons.ios_share),
                onPressed: () {
                  _collect();
                  exportEvent(context, e);
                },
              ),
              if (!widget.isNew)
                IconButton(tooltip: tr('common.delete'), icon: const Icon(Icons.delete_outline), onPressed: _delete),
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
              child: FilledButton.icon(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.check),
                label: Text(tr('common.save')),
              ),
            ),
          ),
          body: NotebookPage(
            child: ListView(padding: const EdgeInsets.fromLTRB(8, 8, 12, 24), children: [
              TextField(
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 80,
                style: const TextStyle(fontFamily: handFont, fontSize: 24),
                decoration: InputDecoration(labelText: tr('event.name'), hintText: tr('event.nameHint'), counterText: ''),
              ),
              const SizedBox(height: 8),
              Card(
                margin: const EdgeInsets.symmetric(vertical: 4),
                child: Column(children: [
                  ListTile(
                    leading: const Icon(Icons.event_outlined),
                    title: Text(tr('event.date')),
                    subtitle: Text(_eventDay(e, long: true)),
                    trailing: e.date.isEmpty
                        ? null
                        : IconButton(
                            tooltip: tr('common.remove'),
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() => e.date = ''),
                          ),
                    onTap: _pickDate,
                  ),
                  ListTile(
                    leading: const Icon(Icons.people_outline),
                    title: Text(tr('event.guests')),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        onPressed: e.guests > 1 ? () => setState(() => e.guests--) : null,
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                      Text('${e.guests}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                      IconButton(
                        onPressed: e.guests < 999 ? () => setState(() => e.guests++) : null,
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 4),
              TextField(
                controller: _location,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 120,
                decoration: InputDecoration(
                    labelText: tr('event.location'), prefixIcon: const Icon(Icons.place_outlined), counterText: ''),
              ),
              HandHeader(tr('event.dishesTitle'), icon: Icons.restaurant_menu),
              Text(tr('event.dishesHint'), style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant)),
              const SizedBox(height: 6),
              ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                onReorder: (a, b) => setState(() {
                  if (b > a) b--;
                  e.dishes.insert(b, e.dishes.removeAt(a));
                }),
                children: [
                  for (final (i, d) in e.dishes.indexed) _dish(context, i, d, nb, scheme),
                ],
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(onPressed: _addDish, icon: const Icon(Icons.add), label: Text(tr('event.addDish'))),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _notes,
                minLines: 2,
                maxLines: 6,
                maxLength: 2000,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: tr('event.notes'), counterText: ''),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _dish(BuildContext context, int i, EventDish d, NotebookColors nb, ColorScheme scheme) {
    final r = d.recipeId == null ? null : appState.recipeById(d.recipeId!);
    final open = r != null && appState.canOpen(r) ? r : null;
    return Card(
      key: ObjectKey(d),
      margin: const EdgeInsets.symmetric(vertical: 3),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 0, 4),
        child: Row(children: [
          ReorderableDragStartListener(
            index: i,
            child: Padding(padding: const EdgeInsets.all(8), child: Icon(Icons.drag_indicator, color: scheme.onSurfaceVariant)),
          ),
          if (open != null) RecipeThumb(recipe: open, size: 40) else const SizedBox(width: 40, child: Icon(Icons.restaurant_outlined)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(open?.displayTitle ?? (d.title.isEmpty ? tr('plan.gone') : d.title),
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(open != null ? categoryLabel(open.category) : tr('edit.courseByName'),
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
              const SizedBox(height: 4),
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.person_outline, size: 18),
                label: Text(d.cook.isEmpty ? tr('plan.cookTitle') : d.cook, overflow: TextOverflow.ellipsis),
                onPressed: () => _setCook(d),
              ),
            ]),
          ),
          IconButton(
            tooltip: tr('common.remove'),
            icon: const Icon(Icons.close),
            onPressed: () => setState(() => e.dishes.removeAt(i)),
          ),
        ]),
      ),
    );
  }
}

/// Lista della spesa del menù: divisa per persona se a preparare sono in più (con "senza nome" per i piatti
/// non assegnati), altrimenti tutta insieme. Solo i piatti presi dall'app hanno ingredienti.
Map<String?, List<ShoppingItem>> eventShopping(MenuEvent e) {
  final entries = e.shoppingEntries;
  List<ShoppingItem> build(String? cook) => ShoppingList.build(entries, appState.recipeById,
      comma: !decimalPointLanguages.contains(L10n.code),
      pantryLabel: tr('shop.pantry'),
      eggsLabel: tr('shop.eggs'),
      cook: cook);
  final cooks = e.cooks;
  if (cooks.length < 2) return {null: build(null)};
  return {for (final c in [...cooks, '']) c: build(c)};
}

String _cookLabel(String? c) => c == null ? tr('shop.together') : (c.isEmpty ? tr('shop.unassigned') : c);

/// Esporta il menù (PDF o Excel): prima il menù, poi la lista della spesa.
Future<void> exportEvent(BuildContext context, MenuEvent e) async {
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
          subtitle: Text(tr('event.pdfInfo')),
          onTap: () => Navigator.pop(ctx, 'pdf'),
        ),
        ListTile(
          leading: const Icon(Icons.table_chart_outlined),
          title: const Text('Excel'),
          subtitle: Text(tr('event.excelInfo')),
          onTap: () => Navigator.pop(ctx, 'xlsx'),
        ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (!context.mounted || format == null) return;
  final name = PdfExport.fileName('${tr('xls.menu')} ${e.displayTitle}');
  try {
    if (format == 'pdf') {
      showSnack(context, tr('pdf.creating'));
      final bytes = await PdfExport.buildEvent(
          event: e, byId: appState.recipeById, shopping: eventShopping(e), cookLabel: _cookLabel);
      if (!context.mounted) return;
      await saveThenOfferShare(context, bytes, name, 'application/pdf', e.displayTitle);
    } else {
      final bytes = ExcelForm.exportEvent(e, appState.recipeById, eventShopping(e), _cookLabel);
      await saveThenOfferShare(context, bytes, name.replaceAll(RegExp(r'\.pdf$'), '.xlsx'),
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', e.displayTitle);
    }
  } catch (err) {
    if (context.mounted) showSnack(context, tr('pdf.error', {'error': err}));
  }
}

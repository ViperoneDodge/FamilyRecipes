import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../services/save_file.dart';
import '../l10n.dart';
import '../main.dart';
import '../models.dart';
import '../services/app_state.dart';
import '../services/dose_scaler.dart';
import '../services/excel_form.dart';
import '../services/menu_qr.dart';
import '../services/pdf_export.dart';
import '../services/shopping_list.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/dish_picker.dart';
import '../widgets/group_qr.dart' show qrFromImage, scanQr;
import 'planner_screen.dart' show saveThenOfferShare;
import 'pro_screen.dart';

String _eventDay(MenuEvent e, {bool long = false}) {
  final d = e.day;
  if (d == null) return tr('event.noDate');
  try {
    return DateFormat(long ? 'EEEE d MMMM y' : 'EEE d MMM y', L10n.code).format(d);
  } catch (_) {
    return fmtDate(d);
  }
}

/// Apre un menù nuovo (vuoto) da compilare. Senza Pro se ne creano al massimo [AppState.freeEvents].
Future<void> newEventFlow(BuildContext context, {String? bookId}) async {
  if (!appState.canCreateEvent) {
    await showProOffer(context, tr('event.proLimit', {'n': appState.eventLimit}));
    return;
  }
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => EventEditScreen(event: MenuEvent()..bookId = bookId, isNew: true)));
}

/// Legge il QR di un menù (fotocamera o foto) e lo aggiunge tra i propri, poi lo apre.
Future<void> receiveEventFlow(BuildContext context) async {
  // Come per i gruppi: inquadrare il QR oppure leggerlo da un'immagine (es. ricevuta in chat).
  final fromImage = await showModalBottomSheet<bool>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Icon(Icons.qr_code_scanner),
          title: Text(tr('family.scanQr')),
          onTap: () => Navigator.pop(ctx, false),
        ),
        ListTile(
          leading: const Icon(Icons.image_outlined),
          title: Text(tr('family.qrFromImage')),
          onTap: () => Navigator.pop(ctx, true),
        ),
      ]),
    ),
  );
  if (fromImage == null || !context.mounted) return;
  String? parse(String? r) => MenuQr.decode(r) == null ? null : r;
  final raw = fromImage
      ? await qrFromImage(context, parse: parse, notFound: tr('event.qrNone'))
      : await scanQr(context, title: tr('event.scanTitle'), parse: parse, notFound: tr('event.qrNone'));
  final e = MenuQr.decode(raw);
  if (e == null || !context.mounted) return;
  final saved = await appState.receiveEvent(e);
  if (!context.mounted) return;
  showSnack(context, tr('event.received', {'name': saved.displayTitle}));
  await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => EventEditScreen(event: MenuEvent.fromJson(saved.toJson()) ?? saved)));
}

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
              action: Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                  onPressed: () => newEventFlow(context),
                  icon: const Icon(Icons.add),
                  label: Text(tr('event.new')),
                ),
                OutlinedButton.icon(
                  onPressed: () => receiveEventFlow(context),
                  icon: const Icon(Icons.qr_code_scanner),
                  label: Text(tr('event.scan')),
                ),
              ]),
            ),
            if (!appState.isPro) _freeInfo(context),
          ]);
        }
        final today = planDay(DateTime.now());
        return ListView(padding: const EdgeInsets.fromLTRB(4, 8, 10, 96), children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => receiveEventFlow(context),
              icon: const Icon(Icons.qr_code_scanner),
              label: Text(tr('event.scan')),
            ),
          ),
          if (!appState.isPro) _freeInfo(context),
          for (final (i, e) in list.indexed) ...[
            // Divisore prima del primo menù passato.
            if (e.date.isNotEmpty && e.date.compareTo(today) < 0 && (i == 0 || !(list[i - 1].date.isNotEmpty && list[i - 1].date.compareTo(today) < 0)))
              HandHeader(tr('event.past'), icon: Icons.history),
            eventCard(context, e),
          ],
        ]);
      },
    );
  }

  Widget _freeInfo(BuildContext context) {
    final nb = NotebookColors.of(context);
    final used = appState.eventsMadeCount.clamp(0, appState.eventLimit);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        dense: true,
        leading: Icon(Icons.restaurant_menu, color: nb.accent),
        title: Text(tr('event.free', {'n': used, 'max': appState.eventLimit})),
        trailing: TextButton(onPressed: () => openPro(context), child: const Text('Pro')),
      ),
    );
  }

}

/// Scheda di un menù (elenco Menù e linguetta Menù di un gruppo).
Widget eventCard(BuildContext context, MenuEvent e) {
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
        leading: CircleAvatar(
            child: Icon(e.bookId == null ? Icons.restaurant_menu : Icons.groups_outlined, color: scheme.primary)),
        title: Text(e.displayTitle, style: const TextStyle(fontFamily: handFont, fontSize: 21)),
        subtitle: Text(
          [
            details,
            [
              trn('event.dishes', e.dishes.length),
              if (e.bookId != null) appState.data.groupById(e.bookId)?.name ?? '',
            ].where((x) => x.isNotEmpty).join(' · '),
            if (who.isNotEmpty) who.join(', '),
          ].join('\n'),
        ),
        isThreeLine: true,
        // Il gruppo non ha ricevuto il menù (per esempio regole non pubblicate): resta solo qui.
        trailing: appState.isUnsynced(e)
            ? Tooltip(message: tr('event.unsynced'), child: Icon(Icons.sync_problem, color: scheme.error))
            : null,
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => EventEditScreen(event: MenuEvent.fromJson(e.toJson()) ?? e))),
      ),
    );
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

  /// Com'era il menù all'apertura, per capire se ci sono modifiche da salvare.
  late final String _initial = jsonEncode(e.toJson());

  /// Menù di un gruppo in cui si è «solo lettura».
  late final bool _ro = !appState.canEditEvent(e);

  Future<void> _addPerson() async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('event.addPerson')),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLength: 60,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(hintText: tr('event.personHint')),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('common.cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(tr('common.ok'))),
        ],
      ),
    );
    final n = name?.trim() ?? '';
    if (n.isEmpty || !mounted) return;
    setState(() {
      e.people.add(EventGuest(n));
      e.guests = e.people.length;
    });
  }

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

  bool get _dirty {
    if (_deleted || _ro) return false;
    _collect();
    if (widget.isNew && _isEmpty) return false;
    return widget.isNew || jsonEncode(e.toJson()) != _initial;
  }

  /// Uscendo con modifiche: salva, scarta o resta (come l'editor delle ricette).
  Future<bool> _confirmLeave() async {
    if (!_dirty) return true;
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('edit.unsavedTitle')),
        content: Text(tr('edit.unsavedBody')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'discard'), child: Text(tr('edit.discard'))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('common.cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: Text(tr('common.save'))),
        ],
      ),
    );
    switch (res) {
      case 'save':
        await _save();
        return true;
      case 'discard':
        return true;
    }
    return false;
  }

  Future<void> _save() async {
    if (_deleted || _ro) return;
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
    if (picked == null) return;
    final r = picked.id == null ? null : appState.recipeById(picked.id!);
    setState(() => e.dishes.add(r != null ? (EventDish()..copyFrom(r)) : EventDish(title: picked.title)));
  }

  Future<void> _setCook(EventDish d) async {
    final n = await askCook(context, d.cook);
    if (n != null) setState(() => d.cook = n);
  }

  /// Gruppi in cui si può mettere il menù (quelli in cui non si è «solo lettura»).
  List<FamilyGroup> get _groups =>
      appState.isCloud ? appState.data.groups.where((g) => appState.canAddTo(g.id)).toList() : const [];

  Widget _shareCard(BuildContext context) {
    final groups = _groups;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Column(children: [
        if (groups.isNotEmpty || e.bookId != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: DropdownButtonFormField<String?>(
              initialValue: e.bookId,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('event.where'), prefixIcon: const Icon(Icons.groups_outlined)),
              items: [
                DropdownMenuItem(value: null, child: Text(tr('event.onlyPhone'), overflow: TextOverflow.ellipsis)),
                for (final g in groups) DropdownMenuItem(value: g.id, child: Text(g.name, overflow: TextOverflow.ellipsis)),
                if (e.bookId != null && !groups.any((g) => g.id == e.bookId))
                  DropdownMenuItem(
                      value: e.bookId,
                      child: Text(appState.data.groupById(e.bookId)?.name ?? '—', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: _ro ? null : (v) => setState(() => e.bookId = v),
            ),
          ),
        ListTile(
          leading: const Icon(Icons.qr_code_2),
          title: Text(tr('event.qr')),
          subtitle: Text(tr('event.qrInfo')),
          onTap: () {
            _collect();
            showEventQr(context, e);
          },
        ),
      ]),
    );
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
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (await _confirmLeave() && mounted) nav.pop();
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
              if (!widget.isNew && !_ro)
                IconButton(tooltip: tr('common.delete'), icon: const Icon(Icons.delete_outline), onPressed: _delete),
            ],
          ),
          bottomNavigationBar: _ro ? null : SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
              child: FilledButton.icon(
                onPressed: () async {
                  final nav = Navigator.of(context);
                  await _save();
                  if (mounted) nav.pop();
                },
                icon: const Icon(Icons.check),
                label: Text(tr('common.save')),
              ),
            ),
          ),
          body: NotebookPage(
            child: ListView(padding: const EdgeInsets.fromLTRB(8, 8, 12, 24), children: [
              if (_ro)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(leading: const Icon(Icons.lock_outline), title: Text(tr('event.readOnly'))),
                ),
              ListenableBuilder(
                listenable: appState,
                builder: (context, _) => !appState.isUnsynced(e)
                    ? const SizedBox.shrink()
                    : Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: Icon(Icons.sync_problem, color: scheme.error),
                          title: Text(tr('event.unsynced')),
                          subtitle: Text(tr('event.unsyncedInfo')),
                          trailing: TextButton(
                            onPressed: () {
                              _collect();
                              appState.retryEvent(e);
                            },
                            child: Text(tr('event.retry')),
                          ),
                        ),
                      ),
              ),
              TextField(
                controller: _title,
                enabled: !_ro,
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
                    trailing: e.date.isEmpty || _ro
                        ? null
                        : IconButton(
                            tooltip: tr('common.remove'),
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() => e.date = ''),
                          ),
                    onTap: _ro ? null : _pickDate,
                  ),
                  ListTile(
                    leading: const Icon(Icons.people_outline),
                    title: Text(tr('event.guests')),
                    // Con i nomi il totale è quanti sono (si cambia aggiungendo o togliendo nomi).
                    subtitle: e.people.isEmpty
                        ? null
                        : Text(tr('event.confirmed', {'n': e.confirmedCount, 'tot': e.people.length})),
                    trailing: e.people.isNotEmpty
                        ? Padding(
                            padding: const EdgeInsets.only(right: 16),
                            child: Text('${e.guests}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                          )
                        : Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        onPressed: e.guests > 1 && !_ro
                            ? () => setState(() => e.guests--)
                            : null,
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                      Text('${e.guests}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                      IconButton(
                        onPressed: e.guests < 999 && !_ro ? () => setState(() => e.guests++) : null,
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                    ]),
                  ),
                  // Nomi dei commensali: tocco = confermato (spunta), X = tolto.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final (i, p) in e.people.indexed)
                        InputChip(
                          label: Text(p.name),
                          selected: p.confirmed,
                          showCheckmark: true,
                          tooltip: tr('event.confirmTip'),
                          onSelected: _ro ? null : (v) => setState(() => p.confirmed = v),
                          onDeleted: _ro
                              ? null
                              : () => setState(() {
                                    e.people.removeAt(i);
                                    if (e.people.isNotEmpty) e.guests = e.people.length;
                                  }),
                        ),
                      if (!_ro)
                        ActionChip(
                          avatar: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                          label: Text(tr('event.addPerson')),
                          onPressed: _addPerson,
                        ),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 4),
              TextField(
                controller: _location,
                enabled: !_ro,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 120,
                decoration: InputDecoration(
                    labelText: tr('event.location'), prefixIcon: const Icon(Icons.place_outlined), counterText: ''),
              ),
              _shareCard(context),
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
              if (!_ro)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(onPressed: _addDish, icon: const Icon(Icons.add), label: Text(tr('event.addDish'))),
                ),
              const SizedBox(height: 8),
              TextField(
                controller: _notes,
                enabled: !_ro,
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
          if (_ro)
            const SizedBox(width: 8)
          else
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
              Text(
                  open != null
                      ? categoryLabel(open.category)
                      : (d.category != null ? categoryLabel(d.category!) : tr('edit.courseByName')),
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
              const SizedBox(height: 4),
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.person_outline, size: 18),
                label: Text(d.cook.isEmpty ? tr('plan.cookTitle') : d.cook, overflow: TextOverflow.ellipsis),
                onPressed: _ro ? null : () => _setCook(d),
              ),
            ]),
          ),
          if (!_ro)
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
  final byId = e.dishLookup(appState.recipeById);
  List<ShoppingItem> build(String? cook) => ShoppingList.build(entries, byId,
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
          event: e, byId: e.dishLookup(appState.recipeById), shopping: eventShopping(e), cookLabel: _cookLabel);
      if (!context.mounted) return;
      await saveThenOfferShare(context, bytes, name, 'application/pdf', e.displayTitle);
    } else {
      final bytes = ExcelForm.exportEvent(e, e.dishLookup(appState.recipeById), eventShopping(e), _cookLabel);
      await saveThenOfferShare(context, bytes, name.replaceAll(RegExp(r'\.pdf$'), '.xlsx'),
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', e.displayTitle);
    }
  } catch (err) {
    if (context.mounted) showSnack(context, tr('pdf.error', {'error': err}));
  }
}

/// QR del menù: dentro c'è tutto il menù (anche senza internet). Si mostra e si può condividere come immagine.
Future<void> showEventQr(BuildContext context, MenuEvent e) async {
  final qr = MenuQr.encode(e);
  if (qr == null) {
    showSnack(context, tr('event.qrTooBig'));
    return;
  }
  await showDialog<void>(context: context, builder: (ctx) => _EventQrDialog(event: e, data: qr.data, full: qr.full));
}

class _EventQrDialog extends StatefulWidget {
  final MenuEvent event;
  final String data;
  final bool full;
  const _EventQrDialog({required this.event, required this.data, required this.full});

  @override
  State<_EventQrDialog> createState() => _EventQrDialogState();
}

class _EventQrDialogState extends State<_EventQrDialog> {
  final GlobalKey _key = GlobalKey();
  bool _busy = false;

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final boundary = _key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/${PdfExport.fileName(widget.event.displayTitle).replaceAll(RegExp(r'\.pdf$'), '.png')}');
      await file.writeAsBytes(bytes!.buffer.asUint8List());
      if (!mounted) return;
      await shareOrSaveFile(context, file.path, 'image/png',
          text: tr('event.qrShareText', {'name': widget.event.displayTitle}));
    } catch (err) {
      if (mounted) showSnack(context, '$err');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = (MediaQuery.of(context).size.width - 120).clamp(160.0, 320.0);
    return AlertDialog(
      title: Text(widget.event.displayTitle),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          RepaintBoundary(
            key: _key,
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.all(12),
              child: QrImageView(
                data: widget.data,
                size: size,
                padding: EdgeInsets.zero,
                backgroundColor: Colors.white,
                errorCorrectionLevel: QrErrorCorrectLevel.L,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(tr(widget.full ? 'event.qrHow' : 'event.qrNoIngredients'), textAlign: TextAlign.center),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('common.ok'))),
        FilledButton.icon(
          onPressed: _busy ? null : _share,
          icon: const Icon(Icons.share),
          label: Text(tr('family.qrShare')),
        ),
      ],
    );
  }
}

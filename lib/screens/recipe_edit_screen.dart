import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../l10n.dart';
import '../main.dart';
import '../models.dart';
import '../services/photo_tools.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'photo_crop_screen.dart';
import 'pro_screen.dart';

class _IngRow {
  final TextEditingController name;
  final TextEditingController amount;
  final Key key = UniqueKey();
  _IngRow(Ingredient i)
      : name = TextEditingController(text: i.name),
        amount = TextEditingController(text: i.amount);

  void dispose() {
    name.dispose();
    amount.dispose();
  }
}

class _StepRow {
  final String id;
  final TextEditingController text;
  final List<String> photos;
  _StepRow(RecipeStep s)
      : id = s.id,
        text = TextEditingController(text: s.text),
        photos = List.of(s.photos);

  void dispose() => text.dispose();
}

class RecipeEditScreen extends StatefulWidget {
  /// Copia di lavoro: viene salvata solo con "Salva".
  final Recipe recipe;

  /// Foto già salvate sul telefono per questa bozza (es. ricetta da internet): si cancellano se non si salva.
  final Set<String> newPhotos;

  /// Avviso in cima (es. ricetta letta da foto: "controlla i campi"). Con un avviso la bozza
  /// conta come modificata: uscendo si chiede se salvarla.
  final String? notice;
  const RecipeEditScreen({super.key, required this.recipe, this.newPhotos = const {}, this.notice});

  @override
  State<RecipeEditScreen> createState() => _RecipeEditScreenState();
}

class _RecipeEditScreenState extends State<RecipeEditScreen> {
  late final Recipe r = widget.recipe;
  late final bool _isNew = appState.recipeById(r.id) == null;
  late final String _initial;

  late final _title = TextEditingController(text: r.title);
  late final _intro = TextEditingController(text: r.intro);
  late final _tips = TextEditingController(text: r.tips);
  late final _prep = TextEditingController(text: r.prepMinutes > 0 ? '${r.prepMinutes}' : '');
  late final _cook = TextEditingController(text: r.cookMinutes > 0 ? '${r.cookMinutes}' : '');
  late final List<_IngRow> _ings = [for (final i in r.ingredients) _IngRow(i)];
  late final List<_StepRow> _steps = [for (final s in r.steps) _StepRow(s)];

  /// Foto aggiunte in questa sessione: si cancellano se non vengono salvate.
  late final Set<String> _added = {...widget.newPhotos};
  bool _saving = false;
  bool _busyPhoto = false;

  @override
  void initState() {
    super.initState();
    if (_ings.isEmpty) _ings.add(_IngRow(Ingredient()));
    if (_steps.isEmpty) _steps.add(_StepRow(RecipeStep()));
    _initial = _normalized();
  }

  @override
  void dispose() {
    _title.dispose();
    _intro.dispose();
    _tips.dispose();
    _prep.dispose();
    _cook.dispose();
    for (final i in _ings) {
      i.dispose();
    }
    for (final s in _steps) {
      s.dispose();
    }
    super.dispose();
  }

  void _collect() {
    r.title = _title.text.trim();
    r.intro = _intro.text.trim();
    r.tips = _tips.text.trim();
    r.prepMinutes = int.tryParse(_prep.text.trim()) ?? 0;
    r.cookMinutes = int.tryParse(_cook.text.trim()) ?? 0;
    r.ingredients = [
      for (final i in _ings) Ingredient(name: i.name.text.trim(), amount: i.amount.text.trim()),
    ];
    r.steps = [
      for (final s in _steps) RecipeStep(id: s.id, text: s.text.text.trim(), photos: List.of(s.photos)),
    ];
    if (r.category != RecipeCategory.menu) r.menuCourses = [];
  }

  String _normalized() {
    _collect();
    final c = r.copy()
      ..ingredients.removeWhere((i) => i.isEmpty)
      ..steps.removeWhere((s) => s.isEmpty);
    return jsonEncode(c.toJson());
  }

  bool get _dirty => _normalized() != _initial || _added.isNotEmpty || widget.notice != null;

  bool get _canSave => !_saving && !_busyPhoto;

  /// Cancella le foto aggiunte in questa sessione, tranne quelle in [keep].
  Future<void> _discardPhotos({Set<String> keep = const {}}) async {
    for (final p in _added.difference(keep)) {
      await appState.photos.delete(p);
    }
    _added.clear();
  }

  Future<void> _save() async {
    if (_saving) return;
    _collect();
    if (r.title.isEmpty) {
      showSnack(context, tr('edit.needTitle'));
      return;
    }
    if (!appState.canPlace(r)) {
      await showProOffer(
          context,
          appState.categoryOpen(r.category)
              ? proLimitReason()
              : tr('pro.reasonCategory', {'cat': categoryLabel(r.category)}));
      return;
    }
    setState(() => _saving = true);
    await _discardPhotos(keep: r.photoIds);
    await appState.saveRecipe(r);
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty) {
      await _discardPhotos();
      return true;
    }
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
      case 'discard':
        await _discardPhotos();
        return true;
    }
    return false;
  }

  // ---- Foto ----

  Future<ImageSource?> _askSource({bool canRemove = false, VoidCallback? onRemove}) =>
      showModalBottomSheet<ImageSource>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
              leading: const Icon(Icons.photo_camera),
              title: Text(tr('photo.camera')),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: Text(tr('photo.gallery')),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            if (canRemove)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: Text(tr('photo.remove')),
                onTap: () {
                  Navigator.pop(ctx);
                  onRemove?.call();
                },
              ),
          ]),
        ),
      );

  Future<String> _store(Uint8List bytes) async {
    final id = await appState.addPhoto(bytes);
    _added.add(id);
    return id;
  }

  Future<void> _pickCover() async {
    final src = await _askSource(
      canRemove: r.coverPhoto != null,
      onRemove: () => setState(() => r.coverPhoto = null),
    );
    if (src == null) return;
    try {
      final x = await ImagePicker().pickImage(source: src, maxWidth: 2400, maxHeight: 2400, imageQuality: 92);
      if (x == null || !mounted) return;
      final cropped =
          await cropPhoto(context, await x.readAsBytes(), aspect: 4 / 3, maxSide: photoMaxSide, quality: photoQuality);
      if (cropped == null || !mounted) return;
      final id = await _store(cropped);
      if (mounted) setState(() => r.coverPhoto = id);
    } catch (e) {
      if (mounted) showSnack(context, tr('photo.error', {'error': e}));
    }
  }

  Future<void> _addStepPhotos(_StepRow s) async {
    final src = await _askSource();
    if (src == null) return;
    setState(() => _busyPhoto = true);
    try {
      final picker = ImagePicker();
      final files = src == ImageSource.camera
          ? [
              if (await picker.pickImage(source: src, maxWidth: 2000, maxHeight: 2000, imageQuality: 90) case final x?)
                x
            ]
          : await picker.pickMultiImage(maxWidth: 2000, maxHeight: 2000, imageQuality: 90);
      for (final f in files) {
        final bytes = await compressPhoto(await f.readAsBytes());
        final id = await _store(bytes);
        if (mounted) setState(() => s.photos.add(id));
      }
    } catch (e) {
      if (mounted) showSnack(context, tr('photo.error', {'error': e}));
    } finally {
      if (mounted) setState(() => _busyPhoto = false);
    }
  }

  // ---- Menù ----

  Future<void> _addCourse() async {
    _collect();
    final chosen = r.courses.toSet();
    final options = appState.menuCandidates(r).where((c) => !chosen.contains(c.id)).toList();
    final picked = await showModalBottomSheet<MenuCourse>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => FractionallySizedBox(heightFactor: 0.85, child: _CoursePicker(options: options)),
    );
    if (picked != null) setState(() => r.menuCourses.add(picked));
  }

  // ---- Interfaccia ----

  @override
  Widget build(BuildContext context) {
    final nb = NotebookColors.of(context);
    final scheme = Theme.of(context).colorScheme;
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
            title: Text(_isNew ? tr('edit.newTitle') : tr('edit.editTitle')),
            actions: [
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: nb.onCover),
                onPressed: _canSave ? _save : null,
                icon: _saving
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.check),
                label: Text(tr('common.save')),
              ),
            ],
          ),
          body: NotebookPage(
            lines: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(6, 8, 12, 60),
              children: [
                if (widget.notice case final notice?)
                  Card(
                    color: scheme.tertiaryContainer,
                    margin: const EdgeInsets.only(bottom: 12),
                    child: ListTile(
                      leading: Icon(Icons.document_scanner_outlined, color: scheme.onTertiaryContainer),
                      title: Text(notice, style: TextStyle(color: scheme.onTertiaryContainer)),
                    ),
                  ),
                if (_isNew && appState.isCloud) _bookPicker(),
                _categoryPicker(),
                const SizedBox(height: 12),
                TextField(
                  controller: _title,
                  textCapitalization: TextCapitalization.sentences,
                  style: TextStyle(fontFamily: handFont, fontSize: 26, color: nb.ink),
                  decoration: InputDecoration(labelText: tr('edit.title'), hintText: tr('edit.titleHint')),
                ),
                const SizedBox(height: 12),
                _coverBox(),
                const SizedBox(height: 12),
                TextField(
                  controller: _intro,
                  minLines: 3,
                  maxLines: 8,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: tr('edit.intro'),
                    hintText: tr('edit.introHint'),
                    alignLabelWithHint: true,
                  ),
                ),
                HandHeader(tr('edit.info'), icon: Icons.info_outline),
                _infoFields(),
                if (r.category == RecipeCategory.menu) ..._coursesSection(),
                HandHeader(tr('recipe.ingredients'), icon: Icons.shopping_basket_outlined),
                _ingredients(),
                HandHeader(tr('recipe.steps'), icon: Icons.format_list_numbered),
                for (var i = 0; i < _steps.length; i++) _stepCard(i),
                _addButton(tr('edit.addStep'), () => _steps.add(_StepRow(RecipeStep()))),
                HandHeader(tr('recipe.tips'), icon: Icons.lightbulb_outline),
                TextField(
                  controller: _tips,
                  minLines: 2,
                  maxLines: 8,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(hintText: tr('edit.tipsHint')),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _canSave ? _save : null,
                  icon: const Icon(Icons.check),
                  label: Text(tr('edit.saveRecipe')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bookPicker() {
    final groups = appState.data.groups.where((g) => appState.canAddTo(g.id)).toList();
    if (groups.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<String?>(
        initialValue: r.bookId,
        decoration: InputDecoration(labelText: tr('edit.whereSave'), prefixIcon: const Icon(Icons.menu_book_outlined)),
        items: [
          DropdownMenuItem(value: null, child: Text(tr('book.mine'))),
          for (final g in groups) DropdownMenuItem(value: g.id, child: Text(g.name)),
        ],
        onChanged: (v) => setState(() {
          r.bookId = v;
        }),
      ),
    );
  }

  Widget _categoryPicker() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tr('edit.category'), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      const SizedBox(height: 6),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final c in RecipeCategory.values)
          ChoiceChip(
            avatar: Icon(categoryIcon(c), size: 18),
            label: Text(categoryLabel(c)),
            selected: r.category == c,
            onSelected: (_) => setState(() => r.category = c),
          ),
      ]),
    ]);
  }

  Widget _coverBox() {
    final scheme = Theme.of(context).colorScheme;
    final nb = NotebookColors.of(context);
    final cover = r.coverPhoto;
    return InkWell(
      onTap: _pickCover,
      borderRadius: BorderRadius.circular(10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: AspectRatio(
          aspectRatio: 4 / 3,
          child: cover != null
              ? Stack(fit: StackFit.expand, children: [
                  RecipePhoto(photoId: cover, recipe: r),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: CircleAvatar(
                      backgroundColor: Colors.black54,
                      child: const Icon(Icons.edit, color: Colors.white, size: 20),
                    ),
                  ),
                ])
              : Container(
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardTheme.color,
                    border: Border.all(color: nb.line, width: 1.5),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.add_a_photo_outlined, size: 44, color: scheme.primary),
                    const SizedBox(height: 6),
                    Text(tr('edit.coverPhoto'), style: TextStyle(fontFamily: handFont, fontSize: 22, color: nb.ink)),
                    Text(tr('edit.coverPhotoHint'), style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                  ]),
                ),
        ),
      ),
    );
  }

  /// Scelta fra pochi valori (difficoltà, costo), con le etichette rimpicciolite se non ci stanno.
  Widget _segments<T>(List<T> values, String Function(T) label, T selected, ValueChanged<T> onChanged) =>
      SegmentedButton<T>(
        showSelectedIcon: false,
        segments: [
          for (final v in values)
            ButtonSegment(value: v, label: FittedBox(fit: BoxFit.scaleDown, child: Text(label(v), maxLines: 1))),
        ],
        selected: {selected},
        onSelectionChanged: (s) => setState(() => onChanged(s.first)),
      );

  Widget _minutesField(TextEditingController controller, String label, IconData icon) => Expanded(
        child: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
          decoration: InputDecoration(
            labelText: label,
            suffixText: tr('edit.minutes'),
            prefixIcon: Icon(icon),
          ),
        ),
      );

  Widget _infoFields() {
    final label = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(tr('recipe.difficulty'), style: label),
      const SizedBox(height: 4),
      _segments(Difficulty.values, difficultyLabel, r.difficulty, (d) => r.difficulty = d),
      const SizedBox(height: 12),
      Row(children: [
        _minutesField(_prep, tr('recipe.prep'), Icons.timer_outlined),
        const SizedBox(width: 8),
        _minutesField(_cook, tr('recipe.cook'), Icons.local_fire_department_outlined),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        const Icon(Icons.people_outline),
        const SizedBox(width: 8),
        Expanded(child: Text(tr('recipe.servings'))),
        IconButton(
          onPressed: r.servings > 0 ? () => setState(() => r.servings--) : null,
          icon: const Icon(Icons.remove_circle_outline),
        ),
        SizedBox(
          width: 44,
          child: Text(r.servings > 0 ? '${r.servings}' : '—',
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
        ),
        IconButton(
          onPressed: r.servings < 99 ? () => setState(() => r.servings++) : null,
          icon: const Icon(Icons.add_circle_outline),
        ),
      ]),
      const SizedBox(height: 8),
      Text(tr('recipe.cost'), style: label),
      const SizedBox(height: 4),
      _segments(Cost.values, costLabel, r.cost, (c) => r.cost = c),
    ]);
  }

  List<Widget> _coursesSection() {
    return [
      HandHeader(tr('recipe.courses'), icon: Icons.restaurant_menu),
      _hint(tr('edit.coursesHint')),
      const SizedBox(height: 6),
      for (final (i, c) in r.menuCourses.indexed)
        Card(
          margin: const EdgeInsets.symmetric(vertical: 3),
          child: ListTile(
            leading: switch (appState.courseRecipe(c)) {
              final cr? => RecipeThumb(recipe: cr, size: 40),
              null => const SizedBox(width: 40, child: Icon(Icons.restaurant_outlined)),
            },
            title: Text(c.titleWith(appState.courseRecipe(c))),
            subtitle: Text(switch (appState.courseRecipe(c)) {
              final cr? => categoryLabel(cr.category),
              null => tr('edit.courseByName'),
            }),
            trailing: IconButton(
              tooltip: tr('common.remove'),
              icon: const Icon(Icons.close),
              onPressed: () => setState(() => r.menuCourses.removeAt(i)),
            ),
          ),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(onPressed: _addCourse, icon: const Icon(Icons.add), label: Text(tr('edit.addCourse'))),
      ),
    ];
  }

  Widget _ingredients() {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _hint(tr('edit.ingredientsHint')),
      const SizedBox(height: 6),
      ReorderableListView(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        buildDefaultDragHandles: false,
        onReorder: (a, b) => setState(() {
          if (b > a) b--;
          _ings.insert(b, _ings.removeAt(a));
        }),
        children: [
          for (var i = 0; i < _ings.length; i++)
            Padding(
              key: _ings[i].key,
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                ReorderableDragStartListener(
                  index: i,
                  child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.drag_indicator)),
                ),
                Expanded(
                  flex: 5,
                  child: TextField(
                    controller: _ings[i].name,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(isDense: true, hintText: tr('edit.ingredient')),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _ings[i].amount,
                    textInputAction: TextInputAction.next,
                    onSubmitted: (_) {
                      if (i == _ings.length - 1) setState(() => _ings.add(_IngRow(Ingredient())));
                    },
                    decoration: InputDecoration(isDense: true, hintText: tr('edit.amount')),
                  ),
                ),
                IconButton(
                  tooltip: tr('common.remove'),
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _ings.removeAt(i).dispose()),
                ),
              ]),
            ),
        ],
      ),
      _addButton(tr('edit.addIngredient'), () => _ings.add(_IngRow(Ingredient()))),
    ]);
  }

  /// Pulsante "+ Aggiungi …" allineato a sinistra, sotto un elenco.
  Widget _addButton(String label, VoidCallback add) => Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: () => setState(add),
          icon: const Icon(Icons.add),
          label: Text(label),
        ),
      );

  Widget _hint(String text) =>
      Text(text, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant));

  Widget _stepCard(int i) {
    final s = _steps[i];
    final nb = NotebookColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Card(
      key: ValueKey(s.id),
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 4, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: nb.accent, shape: BoxShape.circle),
              child: Text('${i + 1}', style: TextStyle(fontFamily: handFont, fontSize: 20, color: scheme.onPrimary)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(tr('edit.stepN', {'n': i + 1}),
                  style: TextStyle(fontFamily: handFont, fontSize: 21, color: nb.ink)),
            ),
            IconButton(
              tooltip: tr('edit.moveUp'),
              icon: const Icon(Icons.arrow_upward),
              onPressed: i == 0 ? null : () => setState(() => _steps.insert(i - 1, _steps.removeAt(i))),
            ),
            IconButton(
              tooltip: tr('edit.moveDown'),
              icon: const Icon(Icons.arrow_downward),
              onPressed: i == _steps.length - 1 ? null : () => setState(() => _steps.insert(i + 1, _steps.removeAt(i))),
            ),
            IconButton(
              tooltip: tr('edit.removeStep'),
              icon: const Icon(Icons.delete_outline),
              onPressed: () => setState(() => _steps.removeAt(i).dispose()),
            ),
          ]),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: TextField(
              controller: s.text,
              minLines: 2,
              maxLines: 10,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(hintText: tr('edit.stepHint')),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 86,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final p in s.photos)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Stack(children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: RecipePhoto(photoId: p, recipe: r, width: 110, height: 86),
                    ),
                    Positioned(
                      right: 2,
                      top: 2,
                      child: InkWell(
                        onTap: () => setState(() => s.photos.remove(p)),
                        child: const CircleAvatar(
                          radius: 13,
                          backgroundColor: Colors.black54,
                          child: Icon(Icons.close, size: 16, color: Colors.white),
                        ),
                      ),
                    ),
                  ]),
                ),
              InkWell(
                onTap: _busyPhoto ? null : () => _addStepPhotos(s),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 110,
                  decoration: BoxDecoration(
                    border: Border.all(color: nb.line, width: 1.5),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: _busyPhoto
                      ? const Center(
                          child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)))
                      : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(Icons.add_a_photo_outlined, color: scheme.primary),
                          const SizedBox(height: 4),
                          Text(tr('edit.addPhotos'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
                        ]),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Scelta di una portata: una ricetta di qualunque categoria o ricettario (con la ricerca) oppure il nome
/// di un piatto che non è nel ricettario.
class _CoursePicker extends StatefulWidget {
  final List<Recipe> options;
  const _CoursePicker({required this.options});

  @override
  State<_CoursePicker> createState() => _CoursePickerState();
}

class _CoursePickerState extends State<_CoursePicker> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = _q.text.trim();
    final list = widget.options.where((r) => r.matchesSearch(text)).toList()
      ..sort((a, b) => a.category.index.compareTo(b.category.index));
    final nb = NotebookColors.of(context);
    return SafeArea(
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(tr('edit.pickCourse'), style: const TextStyle(fontFamily: handFont, fontSize: 24)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: TextField(
            controller: _q,
            maxLength: 120,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            onSubmitted: (v) {
              if (v.trim().isNotEmpty) Navigator.pop(context, MenuCourse(title: v.trim()));
            },
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: tr('edit.courseSearch'), counterText: ''),
          ),
        ),
        if (text.isNotEmpty)
          ListTile(
            leading: Icon(Icons.edit_outlined, color: nb.accent),
            title: Text(tr('edit.courseUseName', {'name': text})),
            subtitle: Text(tr('edit.courseByName')),
            onTap: () => Navigator.pop(context, MenuCourse(title: text)),
          ),
        const Divider(height: 1),
        Expanded(
          child: list.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(widget.options.isEmpty ? tr('edit.noCourses') : tr('search.none'), textAlign: TextAlign.center),
                  ),
                )
              : ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (ctx, i) {
                    final o = list[i];
                    final head = i == 0 || list[i - 1].category != o.category;
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (head)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                          child: Text(categoryLabel(o.category), style: TextStyle(fontWeight: FontWeight.w700, color: nb.accent)),
                        ),
                      ListTile(
                        dense: true,
                        leading: RecipeThumb(recipe: o, size: 40),
                        title: Text(o.displayTitle),
                        subtitle: appState.isCloud ? Text(appState.bookLabel(o)) : null,
                        onTap: () => Navigator.pop(ctx, MenuCourse(id: o.id, title: o.displayTitle)),
                      ),
                    ]);
                  },
                ),
        ),
      ]),
    );
  }
}

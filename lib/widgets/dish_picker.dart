import 'package:flutter/material.dart';

import '../l10n.dart';
import '../main.dart';
import '../models.dart';
import '../theme.dart';
import 'common.dart';

/// Scelta di una portata: una ricetta di qualunque categoria o ricettario (con la ricerca) oppure il nome
/// di un piatto che non è nel ricettario.
class DishPicker extends StatefulWidget {
  final List<Recipe> options;
  const DishPicker({super.key, required this.options});

  @override
  State<DishPicker> createState() => DishPickerState();
}

class DishPickerState extends State<DishPicker> {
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

/// Nome di chi prepara: si scrive o si sceglie tra quelli già usati. '' = nessuno; null = annullato.
Future<String?> askCook(BuildContext context, String initial) {
  final c = TextEditingController(text: initial);
  final known = appState.knownCooks;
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

import 'dart:ui' show DisplayFeatureType;

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../main.dart';
import '../models.dart';
import '../services/app_state.dart';
import '../services/share_receiver.dart';
import '../theme.dart';
import '../widgets/recipe_browser.dart';
import 'family_screen.dart';
import 'new_recipe.dart';
import 'events_screen.dart';
import 'planner_screen.dart';
import 'pro_screen.dart';
import 'suggest_screen.dart';
import 'recipe_detail_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  RecipeCategory? _myCategory;
  RecipeCategory? _favCategory;

  // Schede: 0 Le mie, 1 Gruppi, 2 Suggerimento, 3 Pianificazione, 4 Menù degli eventi
  // (in basso l'ordine è: ricette, gruppi, suggerimento, menù, settimana).
  static const int _planTab = 3;
  static const int _eventsTab = 4;

  String? _selectedId;
  List<String> _selectedSeq = const [];
  bool _twoPane = false;

  @override
  void initState() {
    super.initState();
    if (appState.startOnFavorites) _tab = _planTab;
    // Link di una ricetta condiviso dal browser ("Condividi → FamilyRecipes").
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ShareReceiver.listen((text) {
        if (mounted) openRecipeLink(context, text);
      });
    });
  }

  void _openAdd({String? bookId}) => newRecipeFlow(context, bookId: bookId, category: _myCategory);

  void _openDetail(Recipe r, [List<Recipe>? shown]) {
    final seq = shown == null ? const <String>[] : [for (final x in shown) x.id];
    if (_twoPane) {
      setState(() {
        _selectedId = r.id;
        _selectedSeq = seq;
      });
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => RecipeDetailScreen(recipeId: r.id, sequence: seq)));
  }

  static Rect? _verticalHinge(MediaQueryData mq) {
    for (final f in mq.displayFeatures) {
      if (f.type == DisplayFeatureType.cutout) continue;
      final b = f.bounds;
      if (b.height >= b.width && b.left > 120 && b.right < mq.size.width - 120) return b;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final hinge = _verticalHinge(mq);
    final width = mq.size.width;
    _twoPane = hinge != null || width >= 840;
    if (!_twoPane) return _mainScaffold(context);

    final leftWidth = hinge != null ? hinge.left : (width * 0.42).clamp(340.0, 480.0).toDouble();
    final gap = hinge != null ? hinge.width : 0.0;
    return TableclothBackground(
      child: Row(children: [
        SizedBox(width: leftWidth, child: _mainScaffold(context)),
        if (gap > 0) SizedBox(width: gap),
        Expanded(
          child: ListenableBuilder(
            listenable: appState,
            builder: (context, _) {
              final selected = _selectedId == null ? null : appState.recipeById(_selectedId!);
              return selected == null
                  ? _emptyDetail(context)
                  : RecipeDetailScreen(
                      key: ValueKey(selected.id),
                      recipeId: selected.id,
                      sequence: _selectedSeq,
                      onRecipeChanged: (id) => setState(() => _selectedId = id),
                      embedded: true,
                      onClosed: () => setState(() => _selectedId = null),
                    );
            },
          ),
        ),
      ]),
    );
  }

  Widget _emptyDetail(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(automaticallyImplyLeading: false),
      body: NotebookPage(
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.menu_book_outlined, size: 64, color: scheme.outline),
            const SizedBox(height: 12),
            Text(tr('home.selectRecipe'),
                textAlign: TextAlign.center, style: const TextStyle(fontFamily: handFont, fontSize: 24)),
          ]),
        ),
      ),
    );
  }

  Widget _syncIcon() {
    if (!appState.isCloud) return const SizedBox.shrink();
    return switch (appState.syncStatus) {
      SyncStatus.online => Tooltip(message: tr('sync.done'), child: const Icon(Icons.cloud_done)),
      SyncStatus.connecting => Tooltip(message: tr('sync.connecting'), child: const Icon(Icons.cloud_sync)),
      SyncStatus.offline => IconButton(
          tooltip: tr('sync.offline'),
          icon: const Icon(Icons.cloud_off),
          onPressed: appState.retrySync,
        ),
      SyncStatus.off => const SizedBox.shrink(),
    };
  }

  Widget _mainScaffold(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final titles = [tr('book.mine'), tr('tab.family'), tr('tab.suggest'), tr('plan.title'), tr('event.title')];
        final body = switch (_tab) {
          1 => FamilyTab(
              onOpen: _openDetail,
              onAdd: (g) => _openAdd(bookId: g),
              selectedId: _twoPane ? _selectedId : null,
            ),
          2 => appState.isPro
              ? SuggestTab(onOpen: _openDetail)
              : ListView(padding: const EdgeInsets.fromLTRB(8, 24, 12, 24), children: [
                  ProTeaser(icon: Icons.soup_kitchen_outlined, text: tr('pro.reasonChef')),
                ]),
          _planTab => const PlannerTab(),
          _eventsTab => const EventsTab(),
          _ => _myTab(),
        };
        final mine = appState.myRecipes;
        final scaffold = Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            title: Text(titles[_tab]),
            actions: [
              if (_tab == 0 && mine.isNotEmpty)
                IconButton(
                  tooltip: tr('pdf.export'),
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  onPressed: () {
                    // _myCategory cambia senza ricostruire: va letta al momento del tocco.
                    final cat = _myCategory;
                    exportPdf(
                      context,
                      cat == null ? tr('book.mine') : '${tr('book.mine')} - ${categoryLabel(cat)}',
                      cat == null ? mine : mine.where((r) => r.category == cat).toList(),
                    );
                  },
                ),
              if (_tab == 0 || _tab == 1)
                IconButton(
                  tooltip: tr('fav.title'),
                  icon: const Icon(Icons.star_outline),
                  onPressed: _openFavorites,
                ),
              _syncIcon(),
              IconButton(
                tooltip: tr('settings.title'),
                icon: const Icon(Icons.settings),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
              ),
            ],
          ),
          body: NotebookPage(child: body),
          // «Nuova ricetta» e, accanto, «Nuovo menù» (i menù degli eventi sono a parte dalle ricette).
          floatingActionButton: switch (_tab) {
            0 => Wrap(spacing: 10, runSpacing: 8, alignment: WrapAlignment.end, children: [
                FloatingActionButton.extended(
                  heroTag: 'newEvent',
                  onPressed: () => newEventFlow(context),
                  icon: const Icon(Icons.restaurant_menu),
                  label: Text(tr('event.new')),
                ),
                FloatingActionButton.extended(
                  heroTag: 'newRecipe',
                  onPressed: () => _openAdd(),
                  icon: const Icon(Icons.add),
                  label: Text(tr('recipe.new')),
                ),
              ]),
            _eventsTab when appState.events.isNotEmpty => FloatingActionButton.extended(
                heroTag: 'newEvent',
                onPressed: () => newEventFlow(context),
                icon: const Icon(Icons.add),
                label: Text(tr('event.new')),
              ),
            _ => null,
          },
          bottomNavigationBar: _bottomBar(context),
        );
        return _twoPane ? scaffold : TableclothBackground(child: scaffold);
      },
    );
  }

  Widget _bottomBar(BuildContext context) {
    final theme = Theme.of(context);
    final nb = NotebookColors.of(context);
    Widget item(int i, IconData icon, IconData selectedIcon, String label) {
      final sel = _tab == i;
      final color = sel ? nb.onCover : nb.onCover.withValues(alpha: 0.7);
      return Expanded(
        child: Semantics(
          selected: sel,
          button: true,
          label: label,
          excludeSemantics: true,
          child: InkWell(
            onTap: () => setState(() => _tab = i),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 56,
                  height: 32,
                  decoration: BoxDecoration(
                    color: sel ? nb.paper : Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(sel ? selectedIcon : icon, color: sel ? theme.colorScheme.primary : color),
                ),
                const SizedBox(height: 2),
                // Le etichette lunghe ("Suggerimento dello chef") vanno su due righe.
                SizedBox(
                  height: 36,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(label.length > 14 ? _twoLines(label) : label,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontFamily: handFont, fontSize: 17, height: 1.0, color: color)),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );
    }

    return Material(
      color: Colors.black.withValues(alpha: 0.12),
      child: SafeArea(
        top: false,
        child: Row(children: [
          item(0, Icons.edit_note_outlined, Icons.edit_note, tr('tab.mine')),
          item(1, Icons.groups_outlined, Icons.groups, tr('tab.family')),
          item(2, Icons.soup_kitchen_outlined, Icons.soup_kitchen, tr('tab.tonight')),
          item(_eventsTab, Icons.restaurant_menu_outlined, Icons.restaurant_menu, tr('event.tab')),
          item(_planTab, Icons.calendar_month_outlined, Icons.calendar_month, tr('tab.plan')),
        ]),
      ),
    );
  }

  /// Spezza un'etichetta in due righe allo spazio più vicino a metà.
  static String _twoLines(String s) {
    final mid = s.length ~/ 2;
    var best = -1;
    for (var i = 0; i < s.length; i++) {
      if (s[i] == ' ' && (best < 0 || (i - mid).abs() < (best - mid).abs())) best = i;
    }
    return best < 0 ? s : '${s.substring(0, best)}\n${s.substring(best + 1)}';
  }

  /// Preferiti (dalla stella in alto): una pagina a sé con le ricette preferite.
  void _openFavorites() => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ListenableBuilder(
          listenable: appState,
          builder: (context, _) => TableclothBackground(
            child: Scaffold(
              backgroundColor: Colors.transparent,
              appBar: AppBar(title: Text(tr('fav.title'))),
              body: NotebookPage(child: _favoritesTab(page: true)),
            ),
          ),
        ),
      ));

  /// Preferiti: le ricette scelte e quelle dei gruppi preferiti, con le linguette delle categorie.
  Widget _favoritesTab({bool page = false}) {
    final groups = appState.data.groups.where((g) => appState.favGroups.contains(g.id)).toList();
    return RecipeBrowser(
      key: const ValueKey('fav'),
      recipes: appState.favoriteRecipes,
      initialCategory: _favCategory,
      onCategoryChanged: (c) => _favCategory = c,
      selectedId: !page && _twoPane ? _selectedId : null,
      onOpen: page
          ? (r, shown) => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => RecipeDetailScreen(recipeId: r.id, sequence: [for (final x in shown) x.id])))
          : _openDetail,
      onLongPress: (r) => recipeActionsSheet(context, r),
      badgeFor: (r) => appState.isPersonal(r) ? null : appState.bookLabel(r),
      emptyTitle: tr('fav.empty'),
      emptyHint: tr('fav.emptyHint'),
      header: [
        if (groups.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(spacing: 6, runSpacing: 6, children: [
              for (final g in groups)
                InputChip(
                  avatar: const Icon(Icons.groups_outlined, size: 18),
                  label: Text(g.name),
                  deleteButtonTooltipMessage: tr('fav.groupRemove'),
                  onDeleted: () => toggleFavoriteGroupWithSnack(context, g),
                ),
            ]),
          ),
      ],
    );
  }

  Widget _myTab() {
    final all = appState.myRecipes;
    final hasGroupRecipes = appState.recipes.any((r) => !appState.isMine(r));
    return RecipeBrowser(
      key: const ValueKey('mine'),
      recipes: all,
      initialCategory: _myCategory,
      onCategoryChanged: (c) => _myCategory = c,
      selectedId: _twoPane ? _selectedId : null,
      onOpen: _openDetail,
      onLongPress: (r) => recipeActionsSheet(context, r),
      badgeFor: (r) => appState.isPersonal(r) ? null : appState.bookLabel(r),
      emptyTitle: tr('home.empty'),
      emptyHint: tr('home.emptyHint'),
      emptyAction: all.isEmpty && hasGroupRecipes
          ? OutlinedButton.icon(
              icon: const Icon(Icons.groups_outlined),
              label: Text(tr('home.groupsHint')),
              onPressed: () => setState(() => _tab = 1),
            )
          : null,
      footer: [
        if (all.isNotEmpty && appState.isCloud && appState.data.groups.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              tr('home.longPressHint'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline),
            ),
          ),
      ],
    );
  }
}

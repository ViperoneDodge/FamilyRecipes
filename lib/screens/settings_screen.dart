import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n.dart';
import '../main.dart';
import '../platform.dart';
import '../services/ads_service.dart';
import '../services/app_state.dart';
import '../services/support_service.dart';
import '../services/sync_service.dart' show cloudErrorMessage;
import '../theme.dart';
import '../version.dart';
import '../widgets/common.dart';
import 'admin_screen.dart';
import 'backup_screen.dart';
import 'family_screen.dart';
import 'import_screen.dart';
import 'login_screen.dart';
import 'new_recipe.dart' show recipeFromLinkFlow;
import 'pro_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final s = appState.session;
        final scheme = Theme.of(context).colorScheme;
        void push(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
        final nb = NotebookColors.of(context);
        Widget tab(IconData icon, String label) => Tab(
              height: 58,
              icon: Icon(icon, size: 22),
              // Con il testo del telefono molto grande l'etichetta non deve uscire dalla linguetta.
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3,
                child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1)),
              ),
            );
        Widget page(List<Widget> children) =>
            ListView(padding: const EdgeInsets.only(top: 6, right: 4), children: children);
        return TableclothBackground(
          child: DefaultTabController(
            // Sul PC niente scheda Notifiche (avvisi e push solo sul telefono).
            length: isWindows ? 4 : 5,
            child: Scaffold(
              backgroundColor: Colors.transparent,
              appBar: AppBar(
                title: Text(tr('settings.title')),
                bottom: TabBar(
                  labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                  labelColor: nb.onCover,
                  unselectedLabelColor: nb.onCover.withValues(alpha: 0.7),
                  indicatorColor: nb.onCover,
                  indicatorWeight: 3,
                  dividerColor: Colors.transparent,
                  labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  tabs: [
                    tab(Icons.palette_outlined, tr('settings.appearance')),
                    tab(Icons.menu_book_outlined, tr('admin.recipes')),
                    tab(Icons.groups_outlined, tr('settings.groups')),
                    if (!isWindows) tab(Icons.notifications_outlined, tr('settings.notifications')),
                    tab(Icons.person_outline, tr('settings.account')),
                  ],
                ),
              ),
              body: NotebookPage(
                child: TabBarView(children: [
                  page([
                    _header(context, tr('settings.language')),
                    ListTile(
                      leading: const Icon(Icons.language),
                      title: Text(appState.langPref == null
                          ? '${tr('settings.langAuto')} (${L10n.names[L10n.code]})'
                          : (L10n.names[appState.langPref] ?? appState.langPref!)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _chooseLanguage(context),
                    ),
                    ..._appearance(context),
                  ]),
                  page([
                    _header(context, tr('admin.recipes')),
                    ListTile(
                      leading: const Icon(Icons.file_open_outlined),
                      title: Text(tr('import.title')),
                      subtitle: Text(tr('import.menuInfo')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => importRecipesFlow(context),
                    ),
                    ListTile(
                      leading: const Icon(Icons.qr_code_2),
                      title: Text(tr('link.menu')),
                      subtitle: Text(tr('link.menuInfo')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => recipeFromLinkFlow(context),
                    ),
                    ListTile(
                      leading: const Icon(Icons.ios_share),
                      title: Text(tr('export.title')),
                      subtitle: Text(tr('export.info')),
                      onTap: () => exportRecipesFlow(context),
                    ),
                    ListTile(
                      leading: const Icon(Icons.table_chart_outlined),
                      title: Text(tr('xls.export')),
                      subtitle: Text(tr('xls.exportInfo')),
                      onTap: () => exportRecipesFlow(context, excel: true),
                    ),
                    ListTile(
                      leading: const Icon(Icons.grid_on_outlined),
                      title: Text(tr('xls.template')),
                      subtitle: Text(tr('xls.templateInfo')),
                      onTap: () => excelTemplateFlow(context),
                    ),
                    ListTile(
                      leading: const Icon(Icons.settings_backup_restore),
                      title: Text(tr('backup.title')),
                      subtitle: Text(tr('backup.subtitle')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => push(const BackupScreen()),
                    ),
                  ]),
                  page([
                    _header(context, tr('settings.groups')),
                    if (!appState.isCloud) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        child: Text(
                          appState.auth.cloudAvailable ? tr('settings.groupsNeedCloud') : tr('family.cloudOff'),
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ),
                      if (appState.auth.cloudAvailable)
                        ListTile(
                          leading: const Icon(Icons.cloud_upload_outlined),
                          title: Text(tr('upgrade.button')),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => push(const LoginScreen(upgrade: true)),
                        ),
                    ] else
                      ..._familySection(context, push),
                  ]),
                  if (!isWindows) page([
                    _header(context, tr('settings.notifications')),
                    const _NotifyStatus(),
                    if (appState.isCloud)
                      SwitchListTile(
                        secondary: const Icon(Icons.notifications_active_outlined),
                        title: Text(tr('settings.groupAlerts')),
                        subtitle: Text(tr('settings.groupAlertsInfo')),
                        value: appState.groupAlerts,
                        onChanged: appState.setGroupAlerts,
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        child: Text(tr('settings.alertsNeedCloud'), style: TextStyle(color: scheme.onSurfaceVariant)),
                      ),
                    ListTile(
                      leading: const Icon(Icons.notifications_outlined),
                      title: Text(tr('settings.testNow')),
                      subtitle: Text(tr('settings.testNowInfo')),
                      onTap: () async {
                        await appState.notifications.requestPermission();
                        await appState.notifications.showTest();
                      },
                    ),
                    if (appState.isCloud)
                      ListTile(
                        leading: Icon(
                          appState.push.registered ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
                          color: appState.push.registered ? Colors.green.shade700 : Colors.orange.shade800,
                        ),
                        title: Text(appState.push.registered ? tr('settings.pushOk') : tr('settings.pushNo')),
                        subtitle:
                            Text(appState.push.registered ? tr('settings.pushOkInfo') : tr('settings.pushNoInfo')),
                        onTap: () async {
                          if (appState.push.registered) {
                            Clipboard.setData(ClipboardData(text: appState.push.token!));
                            showSnack(context, tr('settings.pushCopied'));
                            return;
                          }
                          await appState.startPush();
                          if (context.mounted && !appState.push.registered)
                            showSnack(context, tr('settings.pushFailed'));
                        },
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                      child: Text(tr('settings.batteryHint'),
                          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                    ),
                  ]),
                  page([
                    _header(context, tr('settings.account')),
                    ListTile(
                      leading: Icon(appState.isPro ? Icons.verified : Icons.workspace_premium_outlined,
                          color: NotebookColors.of(context).accent),
                      title: Text(appState.isPro ? tr('pro.active') : tr('pro.section')),
                      subtitle: appState.isPro ? null : Text(tr('pro.subtitle')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => push(const ProScreen()),
                    ),
                    // Scelte sulla privacy della pubblicità (Europa: consenso GDPR di Google).
                    if (appState.adsPrivacyOption)
                      ListTile(
                        leading: const Icon(Icons.privacy_tip_outlined),
                        title: Text(tr('ads.privacy')),
                        subtitle: Text(tr('ads.privacySub')),
                        onTap: () => AdsService.instance.showPrivacyOptions(),
                      ),
                    // Tipo di accesso (Google, Apple, email) come MyFleetManager 2.7.
                    Builder(builder: (context) {
                      final provider = appState.isCloud ? appState.auth.currentProvider : null;
                      final via = switch (provider) {
                        'google' => tr('account.viaGoogle'),
                        'apple' => tr('account.viaApple'),
                        'email' => tr('account.viaEmail'),
                        _ => null,
                      };
                      return ListTile(
                        leading: Icon(
                            switch (provider) {
                              'google' => Icons.g_mobiledata,
                              'apple' => Icons.apple,
                              'email' => Icons.alternate_email,
                              _ => appState.isCloud ? Icons.cloud : (isWindows ? Icons.computer : Icons.phone_android),
                            },
                            size: provider == 'google' ? 34 : null),
                        title: Text(s?.displayName ?? ''),
                        subtitle: Text([
                          if (appState.isCloud && s?.email != null && s!.email != s.displayName) s.email!,
                          if (via != null) via,
                          appState.isCloud ? tr('settings.accountCloud') : tr('settings.accountLocal'),
                        ].join('\n')),
                      );
                    }),
                    // Codice per usare lo stesso account sul PC (solo Pro; serve a chi entra con Google o Apple).
                    if (appState.isCloud && isMobile && appState.auth.pcCodeAvailable)
                      ListTile(
                        leading: const Icon(Icons.computer),
                        title: Text(tr('pc.title')),
                        subtitle: Text(tr('pc.info')),
                        trailing: Icon(appState.isPro ? Icons.chevron_right : Icons.lock_outline),
                        onTap: () => appState.isPro
                            ? showDialog<void>(context: context, builder: (_) => const PcCodeDialog())
                            : openPro(context),
                      ),
                    if (!appState.isCloud && appState.auth.cloudAvailable)
                      ListTile(
                        leading: const Icon(Icons.cloud_upload_outlined),
                        title: Text(tr('upgrade.button')),
                        subtitle: Text(tr('upgrade.settingsInfo')),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => push(const LoginScreen(upgrade: true)),
                      ),
                    _header(context, tr('support.title')),
                    if (appState.isAdmin)
                      ListTile(
                        leading: Icon(Icons.admin_panel_settings_outlined, color: scheme.primary),
                        title: Text(tr('admin.title')),
                        subtitle: Text(tr('admin.subtitle')),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => push(const AdminScreen()),
                      ),
                    ListTile(
                      leading: const Icon(Icons.bug_report_outlined),
                      title: Text(tr('bug.title')),
                      subtitle: Text(tr('bug.subtitle')),
                      onTap: () => _bugReport(context),
                    ),
                    ListTile(
                      leading: const Icon(Icons.privacy_tip_outlined),
                      title: Text(tr('privacy.title')),
                      subtitle: Text(tr('privacy.subtitle')),
                      trailing: const Icon(Icons.open_in_new, size: 18),
                      onTap: () async {
                        final ok = await SupportService.openPrivacy();
                        if (!ok && context.mounted) showSnack(context, SupportService.privacyUrl);
                      },
                    ),
                    if (appState.isCloud)
                      ListTile(
                        leading: Icon(Icons.delete_forever_outlined, color: scheme.error),
                        title: Text(tr('account.delete'), style: TextStyle(color: scheme.error)),
                        subtitle: Text(tr('account.deleteInfo')),
                        onTap: () => _deleteAccount(context),
                      ),
                    const Divider(height: 32),
                    ListTile(
                      leading: const Icon(Icons.logout),
                      title: Text(tr('settings.logout')),
                      subtitle: Text(tr('settings.logoutInfo')),
                      onTap: () async {
                        Navigator.of(context).popUntil((r) => r.isFirst);
                        await appState.logout();
                      },
                    ),
                    const SizedBox(height: 24),
                    Center(
                      child: Text('FamilyRecipes $appVersion', style: TextStyle(fontSize: 12, color: scheme.outline)),
                    ),
                    const SizedBox(height: 14),
                    Center(
                      child: Image.asset('assets/gian_trip_logo.png',
                          width: 96, height: 96, filterQuality: FilterQuality.medium),
                    ),
                    const SizedBox(height: 6),
                    Center(
                      child: Text('© 2026 Gian Trip Apps', style: TextStyle(fontSize: 12, color: scheme.outline)),
                    ),
                    const SizedBox(height: 24),
                  ]),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _bugReport(BuildContext context) async {
    final name = TextEditingController(text: appState.session?.displayName ?? '');
    final msg = TextEditingController();
    final send = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('bug.title')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: tr('bug.name')),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: msg,
              maxLines: 6,
              minLines: 4,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: tr('bug.message'), alignLabelWithHint: true),
            ),
            const SizedBox(height: 8),
            Text(tr('bug.info'), style: Theme.of(ctx).textTheme.bodySmall),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('common.cancel'))),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.send),
            label: Text(tr('bug.send')),
          ),
        ],
      ),
    );
    if (send != true || msg.text.trim().isEmpty) return;
    final device = await SupportService.deviceDescription();
    final body = '${msg.text.trim()}\n\n'
        '-----\n'
        '${tr('bug.name')}: ${name.text.trim()}\n'
        'App: FamilyRecipes $appVersion\n'
        '${appState.isCloud ? 'Account online' : 'Account locale'} · ${L10n.code}\n'
        '$device\n';
    final ok = await SupportService.openEmail(subject: 'FamilyRecipes $appVersion - ${tr('bug.title')}', body: body);
    if (!ok && context.mounted) {
      showSnack(context, tr('bug.noMail', {'email': SupportService.email}));
    }
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('account.deleteTitle')),
        content: Text(tr('account.deleteBody')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('common.cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('common.delete')),
          ),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    try {
      final complete = await appState.deleteCloudAccount();
      nav.popUntil((r) => r.isFirst);
      messenger.showSnackBar(SnackBar(content: Text(complete ? tr('account.deleted') : tr('account.relogin'))));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(cloudErrorMessage(e))));
    }
  }

  List<Widget> _appearance(BuildContext context) {
    final t = appState.theme;
    void save({ThemeMode? mode, int? palette, PaperStyle? paper, bool? tablecloth, TabsStyle? tabs}) {
      appState.updateTheme(ThemeSettings(
        tabs: tabs ?? t.tabs,
        mode: mode ?? t.mode,
        palette: palette ?? t.palette,
        paper: paper ?? t.paper,
        tablecloth: tablecloth ?? t.tablecloth,
      ));
    }

    return [
      _header(context, tr('settings.appearance')),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: SegmentedButton<ThemeMode>(
          showSelectedIcon: false,
          segments: [
            for (final (mode, icon, label) in [
              (ThemeMode.light, Icons.light_mode, 'theme.light'),
              (ThemeMode.dark, Icons.dark_mode, 'theme.dark'),
              (ThemeMode.system, Icons.brightness_auto, 'theme.auto'),
            ])
              ButtonSegment(value: mode, icon: Icon(icon), label: Text(tr(label))),
          ],
          selected: {t.mode},
          onSelectionChanged: (sel) => save(mode: sel.first),
        ),
      ),
      // Tenendo premuto 5 secondi su «Colore del ricettario» compare il campo del codice sviluppatore.
      _SecretLabel(child: _label(tr('theme.cover'), top: 8)),
      const _DevCodeField(),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (i, p) in palettes.indexed)
              Tooltip(
                message: p.name,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => save(palette: i),
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: p.seed,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: i == t.palette ? Theme.of(context).colorScheme.onSurface : Colors.transparent,
                        width: 3,
                      ),
                    ),
                    child: i == t.palette ? const Icon(Icons.check, color: Colors.white) : null,
                  ),
                ),
              ),
          ],
        ),
      ),
      _label(tr('theme.paper')),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Wrap(
          spacing: 8,
          children: [
            for (final p in PaperStyle.values)
              ChoiceChip(label: Text(paperStyleLabel(p)), selected: t.paper == p, onSelected: (_) => save(paper: p)),
          ],
        ),
      ),
      _label(tr('start.title')),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: false, icon: const Icon(Icons.edit_note), label: Text(tr('tab.mine'))),
            ButtonSegment(value: true, icon: const Icon(Icons.calendar_month_outlined), label: Text(tr('tab.plan'))),
          ],
          selected: {appState.startOnFavorites},
          onSelectionChanged: (sel) => appState.setStartOnFavorites(sel.first),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        child: Text(tr('start.info'),
            style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ),
      _label(tr('tabs.title')),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: SegmentedButton<TabsStyle>(
          showSelectedIcon: false,
          segments: [
            for (final (style, icon) in [
              (TabsStyle.top, Icons.border_top),
              (TabsStyle.right, Icons.border_right),
              (TabsStyle.none, Icons.filter_list),
            ])
              ButtonSegment(value: style, icon: Icon(icon), label: Text(tabsStyleLabel(style))),
          ],
          selected: {t.tabs},
          onSelectionChanged: (sel) => save(tabs: sel.first),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        child: Text(tr('tabs.info'),
            style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ),
      SwitchListTile(
        secondary: const Icon(Icons.grid_on),
        title: Text(tr('theme.tablecloth')),
        subtitle: Text(tr('theme.tableclothInfo')),
        value: t.tablecloth,
        onChanged: (v) => save(tablecloth: v),
      ),
    ];
  }

  List<Widget> _familySection(BuildContext context, void Function(Widget page) push) {
    return [
      for (final g in appState.data.groups)
        ListTile(
          leading: const Icon(Icons.groups_outlined),
          title: Text(g.name),
          subtitle: Text('${trn('family.members', g.members.length)} · ${tr('settings.code', {'code': g.id})}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => push(GroupScreen(groupId: g.id)),
        ),
      ListTile(
        leading: const Icon(Icons.group_add),
        title: Text(tr('family.create')),
        onTap: () => createGroupDialog(context),
      ),
      ListTile(
        leading: const Icon(Icons.key),
        title: Text(tr('settings.joinInvite')),
        onTap: () => joinGroupDialog(context),
      ),
    ];
  }

  Future<void> _chooseLanguage(BuildContext context) async {
    const auto = '__auto__';
    final codes = [...L10n.available]..sort((a, b) => L10n.names[a]!.compareTo(L10n.names[b]!));
    final sel = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(tr('settings.language'), style: const TextStyle(fontFamily: handFont, fontSize: 24)),
          ),
          ListTile(
            leading: const Icon(Icons.phone_android),
            title: Text(tr('settings.langAuto')),
            trailing: appState.langPref == null ? const Icon(Icons.check) : null,
            onTap: () => Navigator.pop(ctx, auto),
          ),
          const Divider(height: 1),
          for (final c in codes)
            ListTile(
              title: Text(L10n.names[c]!),
              trailing: appState.langPref == c ? const Icon(Icons.check) : null,
              onTap: () => Navigator.pop(ctx, c),
            ),
        ]),
      ),
    );
    if (sel == null) return;
    await appState.setLanguage(sel == auto ? null : sel);
  }

  /// Etichetta di un gruppo di opzioni nella sezione Aspetto.
  Widget _label(String t, {double top = 14}) => Padding(padding: EdgeInsets.fromLTRB(16, top, 16, 6), child: Text(t));

  Widget _header(BuildContext context, String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
        child: Text(t, style: TextStyle(fontFamily: handFont, fontSize: 24, color: NotebookColors.of(context).accent)),
      );
}

class _NotifyStatus extends StatefulWidget {
  const _NotifyStatus();

  @override
  State<_NotifyStatus> createState() => _NotifyStatusState();
}

class _NotifyStatusState extends State<_NotifyStatus> with WidgetsBindingObserver {
  bool? _enabled;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    try {
      final e = await appState.notifications.enabled();
      if (mounted) setState(() => _enabled = e);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final e = _enabled;
    if (e == null) return const SizedBox.shrink();
    if (!e) {
      return ListTile(
        leading: Icon(Icons.notifications_off, color: Colors.red.shade700),
        title: Text(tr('settings.blocked'), style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(tr('settings.blockedInfo')),
        onTap: () async {
          await appState.notifications.requestPermission();
          await _load();
        },
      );
    }
    return ListTile(
      leading: Icon(Icons.notifications_active, color: Colors.green.shade700),
      title: Text(tr('settings.allowed')),
    );
  }
}

final ValueNotifier<bool> _devFieldVisible = ValueNotifier(false);

/// Etichetta che, tenuta premuta 5 secondi, mostra il campo del codice sviluppatore (solo Android).
class _SecretLabel extends StatefulWidget {
  final Widget child;
  const _SecretLabel({required this.child});

  @override
  State<_SecretLabel> createState() => _SecretLabelState();
}

class _SecretLabelState extends State<_SecretLabel> {
  Timer? _t;

  void _start() {
    if (!AppState.devCodeAllowed) return;
    _t?.cancel();
    _t = Timer(const Duration(seconds: 5), () {
      HapticFeedback.heavyImpact();
      _devFieldVisible.value = true;
    });
  }

  void _stop() {
    _t?.cancel();
    _t = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => _start(),
        onPointerUp: (_) => _stop(),
        onPointerCancel: (_) => _stop(),
        child: widget.child,
      );
}

class _DevCodeField extends StatefulWidget {
  const _DevCodeField();

  @override
  State<_DevCodeField> createState() => _DevCodeFieldState();
}

class _DevCodeFieldState extends State<_DevCodeField> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final r = await appState.unlockDev(_c.text);
    if (!mounted) return;
    if (r == AppState.devOk) {
      _c.clear();
      FocusScope.of(context).unfocus();
    }
    showSnack(
        context,
        switch (r) {
          AppState.devOk => tr('pro.devUnlocked'),
          AppState.devNeedCloud => tr('pro.devNeedCloud'),
          AppState.devOffline => tr('cloud.offline'),
          _ => tr('pro.devWrong'),
        });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _devFieldVisible,
      builder: (context, visible, _) {
        if (!visible) return const SizedBox.shrink();
        return Card(
          margin: const EdgeInsets.fromLTRB(12, 4, 12, 10),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const Icon(Icons.developer_mode, size: 20),
                const SizedBox(width: 6),
                Expanded(child: Text(tr('pro.devTitle'), style: const TextStyle(fontWeight: FontWeight.w600))),
                IconButton(icon: const Icon(Icons.close, size: 20), onPressed: () => _devFieldVisible.value = false),
              ]),
              if (appState.devPro) ...[
                Text(tr('pro.activeDev')),
                const SizedBox(height: 6),
                OutlinedButton(
                  onPressed: () async {
                    await appState.disableDev();
                    if (context.mounted) showSnack(context, tr('pro.devDisabled'));
                  },
                  child: Text(tr('pro.devDisable')),
                ),
              ] else
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _c,
                      textCapitalization: TextCapitalization.characters,
                      autocorrect: false,
                      obscureText: true,
                      decoration: InputDecoration(
                        isDense: true,
                        border: const OutlineInputBorder(),
                        hintText: tr('pro.devHint'),
                      ),
                      onSubmitted: (_) => _submit(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(onPressed: _submit, child: Text(tr('common.ok'))),
                ]),
            ]),
          ),
        );
      },
    );
  }
}

/// Codice per il PC (come MyFleetManager 2.7): si vede una volta sola; uno nuovo sostituisce il vecchio.
class PcCodeDialog extends StatefulWidget {
  const PcCodeDialog({super.key});

  @override
  State<PcCodeDialog> createState() => _PcCodeDialogState();
}

class _PcCodeDialogState extends State<PcCodeDialog> {
  String? _code;
  bool _busy = false;

  Future<void> _do(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) showSnack(context, e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = appState.pcCodeId != null;
    final code = _code;
    return AlertDialog(
      icon: const Icon(Icons.computer),
      title: Text(tr('pc.title')),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('pc.howTo')),
          if (code != null) ...[
            const SizedBox(height: 16),
            SelectableText(code,
                textAlign: TextAlign.center,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(tr('pc.onlyOnce'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
            TextButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: code));
                showSnack(context, tr('pc.copied'));
              },
              icon: const Icon(Icons.copy),
              label: Text(tr('pc.copy')),
            ),
          ] else if (active) ...[
            const SizedBox(height: 12),
            Text(tr('pc.active'), style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
          if (active && code == null) ...[
            const SizedBox(height: 8),
            Text(tr('pc.newWarn'), style: const TextStyle(fontSize: 12)),
          ],
        ]),
      ),
      actions: [
        if (active)
          TextButton(
            onPressed: _busy
                ? null
                : () => _do(() async {
                      await appState.revokePcCode();
                      _code = null;
                      if (mounted) showSnack(context, tr('pc.revoked'));
                    }),
            child: Text(tr('pc.revoke')),
          ),
        FilledButton(
          onPressed: _busy
              ? null
              : () => _do(() async {
                    final c = await appState.newPcCode();
                    _code = c.text;
                  }),
          child: Text(active ? tr('pc.new') : tr('pc.generate')),
        ),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('common.close'))),
      ],
    );
  }
}

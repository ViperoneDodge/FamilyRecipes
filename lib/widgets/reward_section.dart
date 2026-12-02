import 'package:flutter/material.dart';

import '../ads_config.dart';
import '../l10n.dart';
import '../main.dart';
import '../models.dart';
import '../services/ads_service.dart';
import '../theme.dart';
import 'common.dart';

/// Sceglie (una volta sola) la categoria sbloccata con il primo livello della pubblicità.
Future<void> chooseRewardCategory(BuildContext context) async {
  final picked = await showModalBottomSheet<RecipeCategory>(
    context: context,
    builder: (ctx) => SafeArea(
      child: ListView(shrinkWrap: true, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(tr('reward.chooseTitle'), style: const TextStyle(fontFamily: handFont, fontSize: 24)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(tr('reward.once'), style: TextStyle(color: Theme.of(ctx).colorScheme.onSurfaceVariant)),
        ),
        for (final c in appState.rewardCategoryCandidates)
          ListTile(
            leading: Icon(categoryIcon(c)),
            title: Text(categoryLabel(c)),
            onTap: () => Navigator.pop(ctx, c),
          ),
      ]),
    ),
  );
  if (picked == null || !context.mounted) return;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(tr('reward.confirm', {'cat': categoryLabel(picked)})),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('common.cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('common.ok'))),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  if (await appState.chooseRewardCategory(picked) && context.mounted) {
    showSnack(context, tr('reward.chosen', {'cat': categoryLabel(picked)}));
  }
}

/// «Più spazio con la pubblicità»: due livelli da 10 video ciascuno, per sempre.
class RewardSection extends StatefulWidget {
  const RewardSection({super.key});

  @override
  State<RewardSection> createState() => _RewardSectionState();
}

class _RewardSectionState extends State<RewardSection> {
  bool _busy = false;

  Future<void> _watch() async {
    setState(() => _busy = true);
    final ads = AdsService.instance;
    if (!ads.rewardedReady && ads.rewardedLoading) {
      ads.reloadRewarded();
      setState(() => _busy = false);
      return;
    }
    final r = await appState.watchRewardAd();
    if (!mounted) return;
    setState(() => _busy = false);
    switch (r) {
      case 'unlocked':
        showSnack(context, tr('reward.done'));
        if (appState.rewardCategoryPending) await chooseRewardCategory(context);
        break;
      case 'noReward':
        showSnack(context, tr('reward.noReward'));
        break;
      case 'notReady':
        showSnack(context, tr('reward.notReady'));
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final nb = NotebookColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      HandHeader(tr('reward.title'), icon: Icons.play_circle_outline),
      Text(tr('reward.info', {'n': AdsRules.adsPerLevel}), style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
      const SizedBox(height: 6),
      _level(context, 0, tr('reward.level1', {'n': AdsRules.adsPerLevel}), nb, scheme),
      _level(context, 1, tr('reward.level2', {'n': AdsRules.adsPerLevel * 2}), nb, scheme),
    ]);
  }

  Widget _level(BuildContext context, int index, String text, NotebookColors nb, ColorScheme scheme) {
    final done = appState.rewardLevel > index;
    final current = appState.rewardLevel == index;
    final ads = AdsService.instance;
    final loading = _busy || (current && !ads.rewardedReady && ads.rewardedLoading);
    final cat = appState.data.rewardCategory;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(done ? Icons.check_circle : Icons.lock_open_outlined,
                color: done ? Colors.green : (current ? nb.accent : scheme.outline)),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600))),
          ]),
          if (done && index == 0)
            Padding(
              padding: const EdgeInsets.only(left: 34, top: 4),
              child: cat != null
                  ? Text(tr('reward.category', {'cat': categoryLabel(cat)}),
                      style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant))
                  : FilledButton.tonalIcon(
                      onPressed: () => chooseRewardCategory(context),
                      icon: const Icon(Icons.category_outlined),
                      label: Text(tr('reward.chooseTitle')),
                    ),
            ),
          if (current) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(34, 8, 0, 0),
              child: LinearProgressIndicator(
                value: appState.rewardProgress / AdsRules.adsPerLevel,
                minHeight: 6,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(34, 8, 0, 0),
              child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                FilledButton.tonalIcon(
                  onPressed: _busy || !appState.rewardsAvailable ? null : _watch,
                  icon: loading
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.play_circle_outline),
                  label: Text(tr('reward.watch', {'done': appState.rewardProgress, 'total': AdsRules.adsPerLevel})),
                ),
                if (loading && !_busy)
                  Text(tr('reward.loading'), style: TextStyle(fontSize: 12, color: scheme.outline))
                else if (ads.rewardedFailed)
                  Text(tr('reward.notReady'), style: TextStyle(fontSize: 12, color: scheme.error)),
              ]),
            ),
            if (AdsConfig.testBuild)
              Padding(
                padding: const EdgeInsets.fromLTRB(34, 2, 0, 0),
                child: SelectableText(ads.status, style: TextStyle(fontSize: 11, color: scheme.outline)),
              ),
          ] else if (!done)
            Padding(
              padding: const EdgeInsets.only(left: 34, top: 2),
              child: Text(tr('reward.locked'), style: TextStyle(fontSize: 12, color: scheme.outline)),
            ),
        ]),
      ),
    );
  }
}

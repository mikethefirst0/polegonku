import 'package:flutter/material.dart';
import 'package:opennutritracker/features/lazy/lazy_store.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:url_launcher/url_launcher.dart';

/// «Трудные моменты»: планы «если — то» на типичные ситуации.
/// Только планы-замены («то сделаю X»): планы-запреты («то не буду Y»)
/// в исследованиях давали обратный эффект.
class IfThenPlan {
  final String id;
  final IconData icon;
  final String situation;
  final String action;
  final String why;
  const IfThenPlan(this.id, this.icon, this.situation, this.action, this.why);
}

/// Localized plans: built from [S] on every build so a language change takes
/// effect without reloading data. Ids stay locale-independent.
List<IfThenPlan> ifThenPlans(S s) => [
  IfThenPlan(
    'evening',
    Icons.nightlight_outlined,
    s.lazyPlansEveningSituation,
    s.lazyPlansEveningAction,
    s.lazyPlansEveningWhy,
  ),
  IfThenPlan(
    'overate',
    Icons.restart_alt,
    s.lazyPlansOverateSituation,
    s.lazyPlansOverateAction,
    s.lazyPlansOverateWhy,
  ),
  IfThenPlan(
    'feast',
    Icons.celebration_outlined,
    s.lazyPlansFeastSituation,
    s.lazyPlansFeastAction,
    s.lazyPlansFeastWhy,
  ),
  IfThenPlan(
    'tired',
    Icons.battery_2_bar,
    s.lazyPlansTiredSituation,
    s.lazyPlansTiredAction,
    s.lazyPlansTiredWhy,
  ),
  IfThenPlan(
    'bored',
    Icons.hourglass_empty,
    s.lazyPlansBoredSituation,
    s.lazyPlansBoredAction,
    s.lazyPlansBoredWhy,
  ),
  IfThenPlan(
    'plateau',
    Icons.trending_flat,
    s.lazyPlansPlateauSituation,
    s.lazyPlansPlateauAction,
    s.lazyPlansPlateauWhy,
  ),
  IfThenPlan(
    'treat',
    Icons.cake_outlined,
    s.lazyPlansTreatSituation,
    s.lazyPlansTreatAction,
    s.lazyPlansTreatWhy,
  ),
  IfThenPlan(
    'stress',
    Icons.bolt_outlined,
    s.lazyPlansStressSituation,
    s.lazyPlansStressAction,
    s.lazyPlansStressWhy,
  ),
  IfThenPlan(
    'delivery',
    Icons.delivery_dining_outlined,
    s.lazyPlansDeliverySituation,
    s.lazyPlansDeliveryAction,
    s.lazyPlansDeliveryWhy,
  ),
  IfThenPlan(
    'skipped',
    Icons.schedule,
    s.lazyPlansSkippedSituation,
    s.lazyPlansSkippedAction,
    s.lazyPlansSkippedWhy,
  ),
];

/// Ids of the built-in plans, used to validate stored lists without depending
/// on the active locale.
const ifThenPlanIds = <String>{
  'evening',
  'overate',
  'feast',
  'tired',
  'bored',
  'plateau',
  'treat',
  'stress',
  'delivery',
  'skipped',
};

const maxOwnPlans = 3;

String planSentence(S s, IfThenPlan p) =>
    s.lazyPlansSentence(_lowerFirst(p.situation), p.action);

String _lowerFirst(String s) =>
    s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);

/// Переключает план в списке «мои»; сверх [maxOwnPlans] не добавляет.
List<String> togglePlan(List<String> own, String id) {
  if (own.contains(id)) return [...own]..remove(id);
  if (own.length >= maxOwnPlans) return own;
  return [...own, id];
}

List<String> plansFromJson(Object? raw) => [
  if (raw is List)
    for (final id in raw)
      if (id is String && ifThenPlanIds.contains(id)) id,
];

const _source = 'https://pubmed.ncbi.nlm.nih.gov/21056605/';

class IfThenPlansPage extends StatefulWidget {
  /// Для тестов и снимков экрана: начальный список без чтения с диска.
  final List<String>? initialOwn;
  const IfThenPlansPage({super.key, this.initialOwn});

  @override
  State<IfThenPlansPage> createState() => _IfThenPlansPageState();
}

class _IfThenPlansPageState extends State<IfThenPlansPage> {
  late List<String> _own = widget.initialOwn ?? const [];

  @override
  void initState() {
    super.initState();
    if (widget.initialOwn == null) {
      LazyStore.read().then((data) {
        if (mounted) setState(() => _own = plansFromJson(data['plans']));
      });
    }
  }

  void _toggle(String id) {
    final s = S.of(context);
    final next = togglePlan(_own, id);
    if (identical(next, _own)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s.lazyPlansLimit)));
      return;
    }
    setState(() => _own = next);
    LazyStore.update((d) => d['plans'] = next);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final muted = t.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final plans = ifThenPlans(s);
    final mine = [for (final id in _own) plans.firstWhere((p) => p.id == id)];
    final rest = [
      for (final p in plans)
        if (!_own.contains(p.id)) p,
    ];
    return Scaffold(
      appBar: AppBar(title: Text(s.lazyToolPlansTitle)),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Text(s.lazyPlansIntro, style: t.bodyLarge),
              if (mine.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text(s.lazyPlansMineTitle, style: t.titleMedium),
                const SizedBox(height: 8),
                for (final p in mine)
                  _PlanCard(plan: p, own: true, onTap: () => _toggle(p.id)),
              ],
              const SizedBox(height: 20),
              Text(
                mine.isEmpty
                    ? s.lazyPlansSituationsTitle
                    : s.lazyPlansOtherTitle,
                style: t.titleMedium,
              ),
              const SizedBox(height: 8),
              for (final p in rest)
                _PlanCard(plan: p, own: false, onTap: () => _toggle(p.id)),
              const SizedBox(height: 8),
              Text(s.lazyPlansEvidence, style: muted),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Semantics(
                  identifier: 'plans-source',
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => launchUrl(
                      Uri.parse(_source),
                      mode: LaunchMode.externalApplication,
                    ),
                    icon: const Icon(Icons.open_in_new),
                    label: Text(s.lazyPlansSource),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  final IfThenPlan plan;
  final bool own;
  final VoidCallback onTap;
  const _PlanCard({required this.plan, required this.own, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      shape: own
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: scheme.primary, width: 1.5),
            )
          : null,
      child: Semantics(
        identifier: 'plans-card-${plan.id}',
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(plan.icon, color: scheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(plan.situation, style: t.titleSmall),
                      const SizedBox(height: 4),
                      Text(s.lazyPlansThen(plan.action)),
                      const SizedBox(height: 4),
                      Text(
                        plan.why,
                        style: t.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Semantics(
                  label: own ? s.lazyPlansRemove : s.lazyPlansAdd,
                  child: Icon(
                    own ? Icons.check_circle : Icons.add_circle_outline,
                    color: own ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

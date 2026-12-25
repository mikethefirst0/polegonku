import 'package:flutter/material.dart';
import 'package:opennutritracker/features/lazy/lazy_store.dart';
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

const ifThenPlans = <IfThenPlan>[
  IfThenPlan(
    'evening',
    Icons.nightlight_outlined,
    'Вечером тянет на сладкое',
    'сначала съем йогурт или фрукт, а сладкое — после, если всё ещё хочется',
    'Часть тяги — обычный голод. Сладкое остаётся разрешённым.',
  ),
  IfThenPlan(
    'overate',
    Icons.restart_alt,
    'Вчера я переел',
    'сегодня ем как обычно, без голодания и «отработки»',
    'Наказание за переедание ведёт к следующему срыву. Один день тренд не меняет.',
  ),
  IfThenPlan(
    'feast',
    Icons.celebration_outlined,
    'Иду на застолье',
    'сначала положу на тарелку овощи и белок, остальное — потом',
    'Порядок еды помогает наесться раньше, чем дойдёт до самого калорийного.',
  ),
  IfThenPlan(
    'tired',
    Icons.battery_2_bar,
    'Нет сил готовить',
    'соберу тарелку из готового: творог или яйца, хлеб, замороженные овощи',
    'Запасной вариант на 5 минут надёжнее, чем доставка на голодную голову.',
  ),
  IfThenPlan(
    'bored',
    Icons.hourglass_empty,
    'Хочется есть от скуки',
    'выпью стакан воды и на пять минут займусь чем-то другим',
    'Если это был не голод, желание часто проходит. Если голод — поем.',
  ),
  IfThenPlan(
    'plateau',
    Icons.trending_flat,
    'Вес стоит две недели',
    'проверю напитки и шаги и подожду ещё неделю',
    'Две недели без изменений — ещё не плато: вес колеблется из-за воды.',
  ),
  IfThenPlan(
    'treat',
    Icons.cake_outlined,
    'На работе угощают',
    'возьму одну порцию и съем её сидя, не на ходу',
    'Так порцию легче заметить и получить от неё удовольствие.',
  ),
  IfThenPlan(
    'stress',
    Icons.bolt_outlined,
    'Накрыл стресс и тянет к еде',
    'отмечу голод в «Я голоден?» и поставлю паузу на 10 минут',
    'Пауза отделяет эмоцию от действия. Еда после неё не запрещена.',
  ),
  IfThenPlan(
    'delivery',
    Icons.delivery_dining_outlined,
    'Заказываю доставку',
    'добавлю к заказу салат или овощной гарнир',
    'Овощи добавляют объём и сытость почти без калорий.',
  ),
  IfThenPlan(
    'skipped',
    Icons.schedule,
    'Пропустил приём пищи',
    'следующий съем в обычном размере и не торопясь',
    'Сильный голод толкает к перееданию — помогает привычная порция и медленный темп.',
  ),
];

const maxOwnPlans = 3;

String planSentence(IfThenPlan p) =>
    'Если ${_lowerFirst(p.situation)} — ${p.action}.';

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
      if (id is String && ifThenPlans.any((p) => p.id == id)) id,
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
    final next = togglePlan(_own, id);
    if (identical(next, _own)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Трёх планов достаточно. Снимите один, чтобы взять другой.',
            ),
          ),
        );
      return;
    }
    setState(() => _own = next);
    LazyStore.update((d) => d['plans'] = next);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final muted = t.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final mine = [
      for (final id in _own) ifThenPlans.firstWhere((p) => p.id == id),
    ];
    final rest = [
      for (final p in ifThenPlans)
        if (!_own.contains(p.id)) p,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Трудные моменты')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Text(
                'Решение, принятое заранее, не требует силы воли в трудный момент. '
                'Выберите до трёх планов на свои трудные ситуации.',
                style: t.bodyLarge,
              ),
              if (mine.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text('Мои планы', style: t.titleMedium),
                const SizedBox(height: 8),
                for (final p in mine)
                  _PlanCard(plan: p, own: true, onTap: () => _toggle(p.id)),
              ],
              const SizedBox(height: 20),
              Text(
                mine.isEmpty ? 'Ситуации' : 'Другие ситуации',
                style: t.titleMedium,
              ),
              const SizedBox(height: 8),
              for (final p in rest)
                _PlanCard(plan: p, own: false, onTap: () => _toggle(p.id)),
              const SizedBox(height: 8),
              Text(
                'В метаанализе 23 исследований планы «если — то» заметно '
                'помогали добавлять в рацион полезное и слабее — убирать '
                'лишнее. Планы-запреты вида «то не буду есть…» в опытах тех же '
                'авторов давали обратный эффект, поэтому здесь только '
                'планы-замены.',
                style: muted,
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => launchUrl(
                    Uri.parse(_source),
                    mode: LaunchMode.externalApplication,
                  ),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Adriaanse и др., Appetite, 2011'),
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
                    Text('То ${plan.action}.'),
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
                label: own ? 'Убрать из моих планов' : 'Взять в мои планы',
                child: Icon(
                  own ? Icons.check_circle : Icons.add_circle_outline,
                  color: own ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

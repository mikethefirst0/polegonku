import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// «Как это устроено»: короткое введение в доказательную диетологию.
/// Цифры сверены с первоисточниками, ссылки на них — внизу экрана.
class EvidenceLevel {
  final String title;
  final String note;
  const EvidenceLevel(this.title, this.note);
}

/// От самых надёжных источников к самым слабым.
const evidenceLadder = <EvidenceLevel>[
  EvidenceLevel(
    'Систематические обзоры и метаанализы',
    'Собирают все исследования по вопросу и оценивают их качество.',
  ),
  EvidenceLevel(
    'Рандомизированные исследования (РКИ)',
    'Людей случайно делят на группы — так можно говорить о причине.',
  ),
  EvidenceLevel(
    'Когортные наблюдения',
    'Годами следят за людьми. Видна связь, но не причина.',
  ),
  EvidenceLevel(
    'Случай-контроль, серии случаев',
    'Годятся для гипотез, а не для выводов.',
  ),
  EvidenceLevel(
    'Мнения, механизмы, мыши и клетки',
    'Отсюда берётся большинство громких заголовков.',
  ),
];

class EvidencePriority {
  final String title;
  final String text;
  const EvidencePriority(this.title, this.text);
}

const evidencePriorities = <EvidencePriority>[
  EvidencePriority(
    'Баланс энергии',
    'Вес снижается, когда за недели съедено меньше, чем потрачено. '
        'Ни один продукт сам по себе этого не отменяет и не обеспечивает.',
  ),
  EvidencePriority(
    'Соблюдаемость',
    'В годовом РКИ DIETFITS (609 человек) низкожировая и низкоуглеводная '
        'диеты дали сопоставимый результат. Выигрывает та, которую получается держать.',
  ),
  EvidencePriority(
    'Белок',
    'Обзоры РКИ сходятся на 1,2–1,6 г на кг массы тела в день: '
        'лучше сытость и сохранность мышц при дефиците.',
  ),
  EvidencePriority(
    'Степень обработки и объём еды',
    'В РКИ Холла (20 человек, по 2 недели) на ультраобработанном рационе '
        'ели примерно на 500 ккал в день больше, хотя блюда были уравнены '
        'по калориям, сахару, жиру и клетчатке.',
  ),
  EvidencePriority(
    'Сон и движение',
    'Недосып усиливает аппетит. Активность слабо ускоряет снижение, '
        'но помогает удерживать результат.',
  ),
  EvidencePriority(
    'Время еды и добавки',
    'Интервальное голодание работает не лучше обычного дефицита при равных '
        'калориях. Вклад «жиросжигателей» мал или не доказан.',
  ),
];

const evidenceQuestions = <String>[
  'На ком проверяли: на людях, на мышах или в пробирке?',
  'Была ли контрольная группа и случайное распределение?',
  'Сколько было участников и как долго шло исследование?',
  'Что измеряли: вес и здоровье или один показатель в анализах?',
  'Насколько велик эффект, а не только «статистически значим»?',
  'Повторили ли результат другие группы и кто оплатил работу?',
];

const _sources = <(String, String, String)>[
  (
    'Cochrane: как оценивают надёжность данных (GRADE)',
    'Руководство для авторов обзоров, глава 14',
    'https://www.cochrane.org/authors/handbooks-and-manuals/handbook/current/chapter-14',
  ),
  (
    'DIETFITS: низкожировая и низкоуглеводная диеты',
    'Gardner и др., JAMA, 2018',
    'https://pubmed.ncbi.nlm.nih.gov/29466592/',
  ),
  (
    'Ультраобработанная еда и калорийность рациона',
    'Hall и др., Cell Metabolism, 2019',
    'https://pubmed.ncbi.nlm.nih.gov/31105044/',
  ),
  (
    'Роль белка в снижении и удержании веса',
    'Leidy и др., American Journal of Clinical Nutrition, 2015',
    'https://pubmed.ncbi.nlm.nih.gov/25926512/',
  ),
  (
    'NICE: ведение избыточного веса и ожирения',
    'Клиническое руководство NG246',
    'https://www.nice.org.uk/guidance/ng246',
  ),
  (
    'Диеты для снижения веса: сравнение подходов',
    'Позиция Международного общества спортивного питания (ISSN)',
    'https://pmc.ncbi.nlm.nih.gov/articles/PMC13665703/',
  ),
];

class EvidencePage extends StatelessWidget {
  const EvidencePage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Как это устроено')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Text(
                'Доказательная диетология не делит еду на хорошую и плохую. '
                'Она спрашивает: что именно проверяли, на ком и насколько велик эффект.',
                style: t.bodyLarge,
              ),
              const SizedBox(height: 20),
              Text('Чему верить больше', style: t.titleMedium),
              const SizedBox(height: 8),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Column(
                    children: [
                      for (var i = 0; i < evidenceLadder.length; i++)
                        _LadderRow(
                          index: i,
                          total: evidenceLadder.length,
                          level: evidenceLadder[i],
                        ),
                      const SizedBox(height: 4),
                      Text(
                        'Это отправная точка, а не приговор. По системе GRADE '
                        'данные РКИ считаются надёжными изначально, но теряют в '
                        'оценке из-за ошибок в методике, малого числа участников '
                        'и противоречивых результатов. Наблюдения, наоборот, '
                        'могут её повысить при очень большом эффекте.',
                        style: t.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text('Что влияет на вес', style: t.titleMedium),
              const SizedBox(height: 2),
              Text(
                'От большего вклада к меньшему. Порядок — практическое '
                'обобщение исследований, а не вывод одной работы.',
                style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 8),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    children: [
                      for (var i = 0; i < evidencePriorities.length; i++)
                        ListTile(
                          leading: CircleAvatar(
                            radius: 14,
                            backgroundColor: scheme.primaryContainer,
                            foregroundColor: scheme.onPrimaryContainer,
                            child: Text(
                              '${i + 1}',
                              style: t.labelLarge?.copyWith(
                                color: scheme.onPrimaryContainer,
                              ),
                            ),
                          ),
                          titleAlignment: ListTileTitleAlignment.top,
                          title: Text(evidencePriorities[i].title),
                          subtitle: Text(evidencePriorities[i].text),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text('Безопасный темп', style: t.titleMedium),
              const SizedBox(height: 8),
              const Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Британское руководство NICE называет безопасным и '
                    'устойчивым снижение на 0,5–1 кг в неделю, а реалистичной '
                    'первой целью — минус 5–10 % исходного веса. Быстрее — '
                    'только под наблюдением врача.',
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Шесть вопросов к любой новости о еде',
                style: t.titleMedium,
              ),
              const SizedBox(height: 8),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    children: [
                      for (final q in evidenceQuestions)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.help_outline,
                                size: 20,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 12),
                              Expanded(child: Text(q)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text('Первоисточники', style: t.titleMedium),
              for (final (title, subtitle, url) in _sources)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(title),
                  subtitle: Text(subtitle),
                  trailing: const Icon(Icons.open_in_new),
                  onTap: () => launchUrl(
                    Uri.parse(url),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                'Это справочная информация, а не медицинская рекомендация. '
                'При хронических заболеваниях, беременности и расстройствах '
                'пищевого поведения план питания обсуждают с врачом.',
                style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LadderRow extends StatelessWidget {
  final int index;
  final int total;
  final EvidenceLevel level;
  const _LadderRow({
    required this.index,
    required this.total,
    required this.level,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    // Чем надёжнее уровень, тем насыщеннее полоса слева.
    final strength = 1 - index / total;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 6,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.2 + 0.8 * strength),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(level.title, style: t.titleSmall),
                  const SizedBox(height: 2),
                  Text(
                    level.note,
                    style: t.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

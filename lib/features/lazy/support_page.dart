import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Группы поддержки и быстрый скрининг тревожных признаков РПП.
class SupportPage extends StatefulWidget {
  const SupportPage({super.key});

  @override
  State<SupportPage> createState() => _SupportPageState();
}

const _groups = <(String, String, String)>[
  (
    'Анонимные Переедающие России — онлайн',
    'Ежедневно: Zoom, Telegram, GemSpace',
    'https://xn--80ahcaacu4ck8g8b.xn--p1ai/groups/online/',
  ),
  (
    'Анонимные Переедающие России — очные группы',
    'Встречи в городах',
    'https://xn--80ahcaacu4ck8g8b.xn--p1ai/groups/live/',
  ),
  (
    'Московская интергруппа АП',
    'Расписание онлайн-собраний',
    'https://oamos.ru/virtualnye-gruppy/',
  ),
  (
    'АРПП',
    'Анонимные с расстройством пищевого поведения',
    'https://arpp-12steps.ru/',
  ),
  (
    'Overeaters Anonymous',
    'Международное сообщество, русская версия',
    'https://oa.org/ru/',
  ),
];

/// Вопросы по мотивам опросника SCOFF (Morgan et al., BMJ 1999). Это не диагноз.
const _questions = <String>[
  'Вызываете ли вы рвоту, потому что чувствуете неприятную переполненность?',
  'Беспокоитесь ли вы, что потеряли контроль над количеством съеденного?',
  'Похудели ли вы недавно более чем на 6 кг за 3 месяца?',
  'Считаете ли вы себя полным, когда другие говорят, что вы слишком худой?',
  'Можно ли сказать, что еда доминирует в вашей жизни?',
];

class _SupportPageState extends State<SupportPage> {
  final _answers = List<bool>.filled(_questions.length, false);

  @override
  Widget build(BuildContext context) {
    final score = _answers.where((a) => a).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Поддержка')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Text(
            'Группы взаимопомощи (12 шагов)',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const Text('Бесплатно, анонимно, без диет и обсуждения веса.'),
          for (final (t, s, u) in _groups)
            ListTile(
              leading: const Icon(Icons.groups_outlined),
              title: Text(t),
              subtitle: Text(s),
              trailing: const Icon(Icons.open_in_new),
              onTap: () =>
                  launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication),
            ),
          const Divider(height: 32),
          Text(
            'Проверка отношений с едой',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const Text(
            'Пять вопросов SCOFF. Это не диагноз, а повод поговорить со специалистом.',
          ),
          for (var i = 0; i < _questions.length; i++)
            CheckboxListTile(
              value: _answers[i],
              title: Text(_questions[i]),
              onChanged: (v) => setState(() => _answers[i] = v ?? false),
            ),
          if (score >= 2)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Два и более ответа «да» — признак возможного расстройства пищевого поведения. '
                  'Пожалуйста, не урезайте калории самостоятельно: обратитесь к психотерапевту '
                  'или психиатру, работающему с РПП, и посетите одну из групп выше. '
                  'Подсчёт калорий в такой ситуации может навредить.',
                ),
              ),
            ),
        ],
      ),
    );
  }
}

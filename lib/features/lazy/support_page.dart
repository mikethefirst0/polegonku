import 'package:flutter/material.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:url_launcher/url_launcher.dart';

/// Группы поддержки и быстрый скрининг тревожных признаков РПП.
class SupportPage extends StatefulWidget {
  const SupportPage({super.key});

  @override
  State<SupportPage> createState() => _SupportPageState();
}

List<(String, String, String)> _groups(S s) => [
  (
    s.lazySupportGroupOnlineTitle,
    s.lazySupportGroupOnlineSubtitle,
    'https://xn--80ahcaacu4ck8g8b.xn--p1ai/groups/online/',
  ),
  (
    s.lazySupportGroupInPersonTitle,
    s.lazySupportGroupInPersonSubtitle,
    'https://xn--80ahcaacu4ck8g8b.xn--p1ai/groups/live/',
  ),
  (
    s.lazySupportGroupMoscowTitle,
    s.lazySupportGroupMoscowSubtitle,
    'https://oamos.ru/virtualnye-gruppy/',
  ),
  (
    s.lazySupportGroupArppTitle,
    s.lazySupportGroupArppSubtitle,
    'https://arpp-12steps.ru/',
  ),
  (
    s.lazySupportGroupOaTitle,
    s.lazySupportGroupOaSubtitle,
    'https://oa.org/ru/',
  ),
];

/// Вопросы по мотивам опросника SCOFF (Morgan et al., BMJ 1999). Это не диагноз.
List<String> _questions(S s) => [
  s.lazySupportQuestion1,
  s.lazySupportQuestion2,
  s.lazySupportQuestion3,
  s.lazySupportQuestion4,
  s.lazySupportQuestion5,
];

class _SupportPageState extends State<SupportPage> {
  static const _questionCount = 5;
  final _answers = List<bool>.filled(_questionCount, false);

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final groups = _groups(s);
    final questions = _questions(s);
    final score = _answers.where((a) => a).length;
    return Scaffold(
      appBar: AppBar(title: Text(s.lazyReferenceSupportTitle)),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Text(
            s.lazySupportGroupsTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(s.lazySupportGroupsSubtitle),
          for (final (t, sub, u) in groups)
            ListTile(
              leading: const Icon(Icons.groups_outlined),
              title: Text(t),
              subtitle: Text(sub),
              trailing: const Icon(Icons.open_in_new),
              onTap: () =>
                  launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication),
            ),
          const Divider(height: 32),
          Text(
            s.lazySupportCheckTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(s.lazySupportCheckSubtitle),
          for (var i = 0; i < questions.length; i++)
            CheckboxListTile(
              value: _answers[i],
              title: Text(questions[i]),
              onChanged: (v) => setState(() => _answers[i] = v ?? false),
            ),
          if (score >= 2)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(s.lazySupportWarning),
              ),
            ),
        ],
      ),
    );
  }
}

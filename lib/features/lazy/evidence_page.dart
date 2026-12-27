import 'package:flutter/material.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:url_launcher/url_launcher.dart';

/// «Как это устроено»: короткое введение в доказательную диетологию.
/// Цифры сверены с первоисточниками, ссылки на них — внизу экрана.
class EvidenceLevel {
  final String title;
  final String note;
  const EvidenceLevel(this.title, this.note);
}

/// От самых надёжных источников к самым слабым.
List<EvidenceLevel> evidenceLadder(S s) => [
  EvidenceLevel(
    s.lazyEvidenceLadderSystematicTitle,
    s.lazyEvidenceLadderSystematicNote,
  ),
  EvidenceLevel(s.lazyEvidenceLadderRctTitle, s.lazyEvidenceLadderRctNote),
  EvidenceLevel(
    s.lazyEvidenceLadderCohortTitle,
    s.lazyEvidenceLadderCohortNote,
  ),
  EvidenceLevel(
    s.lazyEvidenceLadderCaseControlTitle,
    s.lazyEvidenceLadderCaseControlNote,
  ),
  EvidenceLevel(
    s.lazyEvidenceLadderOpinionTitle,
    s.lazyEvidenceLadderOpinionNote,
  ),
];

class EvidencePriority {
  final String title;
  final String text;
  const EvidencePriority(this.title, this.text);
}

List<EvidencePriority> evidencePriorities(S s) => [
  EvidencePriority(
    s.lazyEvidencePriorityEnergyTitle,
    s.lazyEvidencePriorityEnergyText,
  ),
  EvidencePriority(
    s.lazyEvidencePriorityAdherenceTitle,
    s.lazyEvidencePriorityAdherenceText,
  ),
  EvidencePriority(
    s.lazyEvidencePriorityProteinTitle,
    s.lazyEvidencePriorityProteinText,
  ),
  EvidencePriority(
    s.lazyEvidencePriorityProcessingTitle,
    s.lazyEvidencePriorityProcessingText,
  ),
  EvidencePriority(
    s.lazyEvidencePrioritySleepTitle,
    s.lazyEvidencePrioritySleepText,
  ),
  EvidencePriority(
    s.lazyEvidencePriorityTimingTitle,
    s.lazyEvidencePriorityTimingText,
  ),
];

List<String> evidenceQuestions(S s) => [
  s.lazyEvidenceQuestionWho,
  s.lazyEvidenceQuestionControl,
  s.lazyEvidenceQuestionSize,
  s.lazyEvidenceQuestionOutcome,
  s.lazyEvidenceQuestionEffect,
  s.lazyEvidenceQuestionRepeated,
];

class EvidenceSource {
  final String title;
  final String subtitle;
  final String url;
  const EvidenceSource(this.title, this.subtitle, this.url);
}

List<EvidenceSource> evidenceSources(S s) => [
  EvidenceSource(
    s.lazyEvidenceSourceCochraneTitle,
    s.lazyEvidenceSourceCochraneSubtitle,
    'https://www.cochrane.org/authors/handbooks-and-manuals/handbook/current/chapter-14',
  ),
  EvidenceSource(
    s.lazyEvidenceSourceDietfitsTitle,
    s.lazyEvidenceSourceDietfitsSubtitle,
    'https://pubmed.ncbi.nlm.nih.gov/29466592/',
  ),
  EvidenceSource(
    s.lazyEvidenceSourceHallTitle,
    s.lazyEvidenceSourceHallSubtitle,
    'https://pubmed.ncbi.nlm.nih.gov/31105044/',
  ),
  EvidenceSource(
    s.lazyEvidenceSourceLeidyTitle,
    s.lazyEvidenceSourceLeidySubtitle,
    'https://pubmed.ncbi.nlm.nih.gov/25926512/',
  ),
  EvidenceSource(
    s.lazyEvidenceSourceNiceTitle,
    s.lazyEvidenceSourceNiceSubtitle,
    'https://www.nice.org.uk/guidance/ng246',
  ),
  EvidenceSource(
    s.lazyEvidenceSourceIssnTitle,
    s.lazyEvidenceSourceIssnSubtitle,
    'https://pmc.ncbi.nlm.nih.gov/articles/PMC13665703/',
  ),
];

class EvidencePage extends StatelessWidget {
  const EvidencePage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final ladder = evidenceLadder(s);
    final priorities = evidencePriorities(s);
    final questions = evidenceQuestions(s);
    final sources = evidenceSources(s);
    return Scaffold(
      appBar: AppBar(title: Text(s.lazyReferenceEvidenceTitle)),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Text(s.lazyEvidenceIntro, style: t.bodyLarge),
              const SizedBox(height: 20),
              Text(s.lazyEvidenceLadderTitle, style: t.titleMedium),
              const SizedBox(height: 8),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Column(
                    children: [
                      for (var i = 0; i < ladder.length; i++)
                        _LadderRow(
                          index: i,
                          total: ladder.length,
                          level: ladder[i],
                        ),
                      const SizedBox(height: 4),
                      Text(
                        s.lazyEvidenceLadderNote,
                        style: t.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(s.lazyEvidencePrioritiesTitle, style: t.titleMedium),
              const SizedBox(height: 2),
              Text(
                s.lazyEvidencePrioritiesSubtitle,
                style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 8),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    children: [
                      for (var i = 0; i < priorities.length; i++)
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
                          title: Text(priorities[i].title),
                          subtitle: Text(priorities[i].text),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(s.lazyEvidencePaceTitle, style: t.titleMedium),
              const SizedBox(height: 8),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(s.lazyEvidencePaceText),
                ),
              ),
              const SizedBox(height: 20),
              Text(s.lazyEvidenceQuestionsTitle, style: t.titleMedium),
              const SizedBox(height: 8),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    children: [
                      for (final q in questions)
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
              Text(s.lazyEvidenceSourcesTitle, style: t.titleMedium),
              for (final source in sources)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(source.title),
                  subtitle: Text(source.subtitle),
                  trailing: const Icon(Icons.open_in_new),
                  onTap: () => launchUrl(
                    Uri.parse(source.url),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                s.lazyEvidenceDisclaimer,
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

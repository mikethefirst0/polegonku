import 'package:flutter/material.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// «Первые шаги»: три действия, с которых начинается вкладка «Легко».
/// Состояние вычисляется из данных, отдельно ничего не хранится.
class FirstSteps {
  final bool weighed;
  final bool photographed;
  final bool habitPicked;
  const FirstSteps({
    required this.weighed,
    required this.photographed,
    required this.habitPicked,
  });

  int get done => [weighed, photographed, habitPicked].where((v) => v).length;
  bool get complete => done == 3;
}

class FirstStepsCard extends StatelessWidget {
  final FirstSteps steps;
  final VoidCallback? onWeigh;
  final VoidCallback onPhoto;
  final VoidCallback onPickHabit;
  const FirstStepsCard({
    super.key,
    required this.steps,
    required this.onWeigh,
    required this.onPhoto,
    required this.onPickHabit,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final s = S.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.lazyFirstStepsTitle,
                          style: t.titleMedium,
                        ),
                      ),
                      Text(
                        s.lazyFirstStepsProgress(steps.done),
                        style: t.labelLarge?.copyWith(color: scheme.primary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: steps.done / 3,
                      minHeight: 6,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
              ),
            ),
            _Step(
              done: steps.weighed,
              title: s.lazyFirstStepsWeighTitle,
              subtitle: s.lazyFirstStepsWeighSubtitle,
              onTap: onWeigh,
            ),
            _Step(
              done: steps.photographed,
              title: s.lazyFirstStepsPhotoTitle,
              subtitle: s.lazyFirstStepsPhotoSubtitle,
              onTap: onPhoto,
            ),
            _Step(
              done: steps.habitPicked,
              title: s.lazyFirstStepsHabitTitle,
              subtitle: s.lazyFirstStepsHabitSubtitle,
              onTap: onPickHabit,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                s.lazyFirstStepsFooter,
                style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final bool done;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  const _Step({
    required this.done,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(
        done ? Icons.check_circle : Icons.radio_button_unchecked,
        color: done ? scheme.primary : scheme.onSurfaceVariant,
      ),
      title: Text(title),
      subtitle: Text(done ? S.of(context).lazyDoneLabel : subtitle),
      trailing: done || onTap == null ? null : const Icon(Icons.chevron_right),
      onTap: done ? null : onTap,
    );
  }
}

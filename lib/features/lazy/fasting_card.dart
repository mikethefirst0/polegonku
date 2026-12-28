import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Доля цели голодания, уже прошедшая к текущему моменту, в пределах 0..1.
/// Нулевая или отрицательная цель даёт 0, чтобы полоса не делила на ноль.
double fastingProgress(Duration elapsed, Duration target) {
  if (target <= Duration.zero) return 0;
  final ratio = elapsed.inSeconds / target.inSeconds;
  return ratio.clamp(0.0, 1.0);
}

/// Остаток голодания в том же виде, что и на чипе главного экрана: часы и
/// минуты, без секунд («3h 20m», «25m»). Отрицательный остаток — «0m».
String fastingRemainingLabel(Duration remaining) {
  final d = remaining.isNegative ? Duration.zero : remaining;
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  if (h == 0) return '${m}m';
  return '${h}h ${m}m';
}

/// Карточка активного голодания на вкладке «Легко»: сколько осталось до цели
/// и полоса прогресса. Тап открывает таймер голодания. Показывается, только
/// пока сессия активна и цель ещё не достигнута.
class FastingCard extends StatelessWidget {
  final Duration elapsed;
  final Duration target;
  final VoidCallback onOpen;

  const FastingCard({
    super.key,
    required this.elapsed,
    required this.target,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final palette = Theme.of(context).brightness == Brightness.dark
        ? AppPalette.dark
        : AppPalette.light;
    final remaining = target - elapsed;
    return Semantics(
      identifier: 'lazy-fasting-card',
      child: AppCard(
        onTap: onOpen,
        padding: const EdgeInsets.all(Dimens.spacing16),
        child: Row(
          children: [
            Icon(Icons.timer_rounded, color: palette.carbs),
            const SizedBox(width: Dimens.spacing12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.fastingTitle,
                    style: t.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: Dimens.spacing4),
                  Text(
                    s.fastingRemainingValue(fastingRemainingLabel(remaining)),
                    style: t.bodySmall?.copyWith(
                      color: palette.textStrong,
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: Dimens.spacing8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(Dimens.spacing4),
                    child: LinearProgressIndicator(
                      value: fastingProgress(elapsed, target),
                      minHeight: Dimens.spacing8,
                      color: palette.carbs,
                      backgroundColor: palette.surfaceMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Dimens.spacing8),
            Icon(Icons.chevron_right, color: palette.textMuted),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/calc/unit_calc.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Доля дневной цели воды, уже выпитая сегодня, в пределах 0..1.
/// Нулевая или отрицательная цель даёт 0, чтобы полоса не делила на ноль.
double waterProgress(int drunkMl, int goalMl) {
  if (goalMl <= 0) return 0;
  final ratio = drunkMl / goalMl;
  return ratio.clamp(0.0, 1.0);
}

/// Карточка воды на вкладке «Легко»: сколько выпито сегодня из дневной цели
/// и полоса прогресса. Тап открывает тот же диалог записи воды, что и чип
/// на главном экране, поэтому запись попадает в общий журнал воды.
class WaterCard extends StatelessWidget {
  final int drunkMl;
  final int goalMl;
  final bool usesImperialUnits;
  final VoidCallback onAdd;

  const WaterCard({
    super.key,
    required this.drunkMl,
    required this.goalMl,
    this.usesImperialUnits = false,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final palette = Theme.of(context).brightness == Brightness.dark
        ? AppPalette.dark
        : AppPalette.light;
    final label = usesImperialUnits
        ? s.waterChipLabelFlOz(
            UnitCalc.mlToFlOz(drunkMl.toDouble()).round(),
            UnitCalc.mlToFlOz(goalMl.toDouble()).round(),
          )
        : s.waterChipLabel(drunkMl, goalMl);
    return Semantics(
      identifier: 'lazy-water-card',
      child: AppCard(
        onTap: onAdd,
        padding: const EdgeInsets.all(Dimens.spacing16),
        child: Row(
          children: [
            Icon(Icons.water_drop_rounded, color: palette.protein),
            const SizedBox(width: Dimens.spacing12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.trendsWaterLabel,
                    style: t.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: Dimens.spacing4),
                  Text(
                    label,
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
                      value: waterProgress(drunkMl, goalMl),
                      minHeight: Dimens.spacing8,
                      color: palette.protein,
                      backgroundColor: palette.surfaceMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Dimens.spacing8),
            Icon(Icons.add_circle_outline_rounded, color: scheme.primary),
          ],
        ),
      ),
    );
  }
}

/// Ошибка чтения воды: вместо молчаливого исчезновения карточка объясняет,
/// что данные за сегодня не загрузились, и даёт кнопку повтора.
class WaterErrorCard extends StatelessWidget {
  final VoidCallback onRetry;

  const WaterErrorCard({super.key, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      identifier: 'lazy-water-error',
      child: AppCard(
        padding: const EdgeInsets.all(Dimens.spacing16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.water_drop_outlined, color: scheme.error),
                const SizedBox(width: Dimens.spacing12),
                Expanded(
                  child: Text(
                    s.trendsWaterLabel,
                    style: t.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: Dimens.spacing4),
            Text(
              s.lazyWaterLoadError,
              style: t.bodySmall?.copyWith(color: scheme.error),
            ),
            const SizedBox(height: Dimens.spacing8),
            Semantics(
              identifier: 'lazy-water-retry',
              child: OutlinedButton(
                onPressed: onRetry,
                child: Text(s.lazyMovementRetry),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

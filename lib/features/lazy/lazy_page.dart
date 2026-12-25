import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_weight_log_usecase.dart';
import 'package:opennutritracker/features/lazy/insights.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/lazy/food_myths.dart';
import 'package:opennutritracker/features/lazy/micro_activities.dart';
import 'package:opennutritracker/features/lazy/photo_diary_page.dart';
import 'package:opennutritracker/features/lazy/product_sets.dart';
import 'package:opennutritracker/features/lazy/support_page.dart';
import 'package:opennutritracker/features/lazy/hunger_checkin.dart';
import 'package:opennutritracker/features/lazy/trend_chart.dart';
import 'package:opennutritracker/features/lazy/weight_trend.dart';

/// Вкладка «Легко» — механики ленивого похудения (v0.1).
class LazyPage extends StatefulWidget {
  const LazyPage({super.key});

  @override
  State<LazyPage> createState() => _LazyPageState();
}

class _LazyPageState extends State<LazyPage> {
  List<TrendPoint> _trend = [];
  AdaptiveTdee? _tdee;
  List<CalorieSource> _sources = [];

  @override
  void initState() {
    super.initState();
    _loadWeights();
  }

  Future<void> _loadWeights() async {
    final entries = await locator<GetWeightLogUsecase>().getAllEntries();
    if (!mounted) return;
    final trend = emaTrend([for (final e in entries) (e.date, e.weightKg)]);
    setState(() => _trend = trend);
    try {
      final now = DateTime.now();
      final days = await locator<GetTrackedDayUsecase>().getTrackedDaysByRange(
        now.subtract(const Duration(days: 28)),
        now,
      );
      final intakeUc = locator<GetIntakeUsecase>();
      final items = <(String, DateTime, double)>[];
      for (var i = 0; i < 7; i++) {
        final day = now.subtract(Duration(days: i));
        for (final list in await Future.wait([
          intakeUc.getBreakfastIntakeByDay(day),
          intakeUc.getLunchIntakeByDay(day),
          intakeUc.getDinnerIntakeByDay(day),
          intakeUc.getSnackIntakeByDay(day),
        ])) {
          for (final it in list) {
            items.add((it.meal.name ?? '', it.dateTime, it.totalKcal));
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _tdee = adaptiveTdee([
          for (final d in days) (d.day, d.caloriesTracked),
        ], trend);
        _sources = topCalorieSources(items);
      });
    } catch (_) {
      // Аналитика необязательна: при ошибке данных вкладка работает без неё.
    }
  }

  @override
  Widget build(BuildContext context) {
    final dayIndex = DateTime.now().difference(DateTime(2026)).inDays;
    final myth = foodMyths[dayIndex % foodMyths.length];
    return RefreshIndicator(
      onRefresh: _loadWeights,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _WeightTrendCard(trend: _trend),
              const SizedBox(height: 12),
              if (_tdee != null) ...[
                _TdeeCard(tdee: _tdee!),
                const SizedBox(height: 12),
              ],
              if (_sources.isNotEmpty) ...[
                _SwapsCard(sources: _sources),
                const SizedBox(height: 12),
              ],
              Card(
                child: ListTile(
                  leading: const Icon(Icons.photo_camera_outlined),
                  title: const Text('Фотодневник еды'),
                  subtitle: const Text('Одно фото на приём пищи, без подсчёта'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const PhotoDiaryPage()),
                  ),
                ),
              ),
              _NavTile(
                Icons.psychology_alt_outlined,
                'Я голоден?',
                'Отметка голода перед едой: физический или эмоциональный',
                const HungerCheckInPage(),
              ),
              _NavTile(
                Icons.shopping_basket_outlined,
                'Полезно и приятно',
                'Наборы продуктов из магазинов, сладости до 150 ккал',
                const ProductSetsPage(),
              ),
              _NavTile(
                Icons.directions_walk,
                'Движение без усилий',
                'Микроактивности для сидячей работы и дома',
                const MicroActivitiesPage(),
              ),
              _NavTile(
                Icons.volunteer_activism_outlined,
                'Поддержка',
                'Группы 12 шагов и проверка отношений с едой',
                const SupportPage(),
              ),
              const SizedBox(height: 12),
              Text(
                'Еда не враг',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              _MythCard(myth: myth, highlighted: true),
              ExpansionTile(
                title: const Text('Все карточки'),
                children: [for (final m in foodMyths) _MythCard(myth: m)],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WeightTrendCard extends StatelessWidget {
  final List<TrendPoint> trend;
  const _WeightTrendCard({required this.trend});

  @override
  Widget build(BuildContext context) {
    if (trend.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Взвешивайтесь утром после туалета, 3–7 раз в неделю. '
            'Добавьте вес на главном экране — здесь появится сглаженный тренд.',
          ),
        ),
      );
    }
    final last = trend.last;
    final weekly = weeklyTrendChange(trend);
    final String verdict;
    if (weekly == null) {
      verdict = 'Нужно ещё несколько взвешиваний, чтобы увидеть тренд.';
    } else if (weekly < -0.05) {
      verdict =
          'Тренд снижается: ${weekly.toStringAsFixed(2)} кг/нед. Так держать.';
    } else if (weekly > 0.05) {
      verdict =
          'Тренд растёт: +${weekly.toStringAsFixed(2)} кг/нед. Без паники — '
          'посмотрите на жидкие калории и шаги.';
    } else {
      verdict =
          'Тренд стабилен. Для снижения хватит минус 200–300 ккал в день или +2000 шагов.';
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Тренд веса', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              '${last.trendKg.toStringAsFixed(1)} кг',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            Text(
              'Последнее взвешивание: ${last.weightKg.toStringAsFixed(1)} кг',
            ),
            if (trend.length >= 3) ...[
              const SizedBox(height: 12),
              TrendChart(points: trend),
            ],
            const SizedBox(height: 8),
            Text(verdict),
            const SizedBox(height: 4),
            Text(
              'Скачки на весах — это вода и соль; ориентируйтесь на тренд.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _MythCard extends StatelessWidget {
  final FoodMyth myth;
  final bool highlighted;
  const _MythCard({required this.myth, this.highlighted = false});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: highlighted ? scheme.primaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Миф: ${myth.myth}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Chip(label: Text('Уровень ${myth.level}')),
              ],
            ),
            const SizedBox(height: 6),
            Text(myth.evidence),
          ],
        ),
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget page;
  const _NavTile(this.icon, this.title, this.subtitle, this.page);

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: () =>
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => page)),
    ),
  );
}

class _TdeeCard extends StatelessWidget {
  final AdaptiveTdee tdee;
  const _TdeeCard({required this.tdee});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final target = (tdee.tdee - 400).round();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ваш расход по факту', style: t.titleMedium),
            const SizedBox(height: 8),
            Text('≈ ${tdee.tdee.round()} ккал/день', style: t.headlineSmall),
            Text(
              'По ${tdee.loggedDays} дням дневника и тренду веса. В среднем вы съедали ${tdee.avgIntake.round()} ккал.',
            ),
            const SizedBox(height: 8),
            Text(
              'Для снижения около 0,4 кг в неделю: примерно $target ккал в день.',
            ),
          ],
        ),
      ),
    );
  }
}

class _SwapsCard extends StatelessWidget {
  final List<CalorieSource> sources;
  const _SwapsCard({required this.sources});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Где проще всего сэкономить', style: t.titleMedium),
            const Text(
              'Топ-3 источника калорий за 7 дней. Без запретов, только замены.',
            ),
            for (final s in sources)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.swap_horiz),
                title: Text('${s.name} — ${s.weeklyKcal.round()} ккал/нед'),
                subtitle: Text(s.tip),
              ),
          ],
        ),
      ),
    );
  }
}

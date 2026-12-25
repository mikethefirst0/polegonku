import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_weight_log_usecase.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/lazy/week_summary.dart';
import 'package:opennutritracker/features/lazy/food_myths.dart';
import 'package:opennutritracker/features/lazy/hunger_checkin.dart';
import 'package:opennutritracker/features/lazy/insights.dart';
import 'package:opennutritracker/features/lazy/lazy_store.dart';
import 'package:opennutritracker/features/lazy/micro_activities.dart';
import 'package:image_picker/image_picker.dart';
import 'package:opennutritracker/features/lazy/photo_diary_page.dart';
import 'package:opennutritracker/features/lazy/photo_store.dart';
import 'package:opennutritracker/features/lazy/product_sets.dart';
import 'package:opennutritracker/features/lazy/support_page.dart';
import 'package:opennutritracker/features/lazy/trend_chart.dart';
import 'package:opennutritracker/features/lazy/weekly_habit.dart';
import 'package:opennutritracker/features/lazy/weight_trend.dart';

/// Вкладка «Легко»: загружает данные и передаёт их в [LazyView].
class LazyPage extends StatefulWidget {
  const LazyPage({super.key});

  @override
  State<LazyPage> createState() => _LazyPageState();
}

class _LazyPageState extends State<LazyPage> {
  List<TrendPoint> _trend = [];
  AdaptiveTdee? _tdee;
  List<CalorieSource> _sources = [];
  HabitState _habit = const HabitState();
  List<DateTime> _photoTimes = [];
  List<DateTime> _checkInTimes = [];
  List<DateTime> _weighTimes = [];

  @override
  void initState() {
    super.initState();
    LazyData.changed.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    LazyData.changed.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final stored = await LazyStore.read();
    if (!mounted) return;
    setState(() {
      _habit = HabitState.fromJson(
        stored['habit'] as Map<String, dynamic>?,
        DateTime.now(),
      );
    });
    var photos = <DateTime>[];
    try {
      photos = [for (final f in await PhotoDiary.list()) PhotoDiary.timeOf(f)!];
    } catch (_) {
      // Нет доступа к папке с фото — показываем вкладку без счётчика.
    }
    final checkIns = [for (final c in await CheckInStore.load()) c.at];
    if (!mounted) return;
    setState(() {
      _photoTimes = photos;
      _checkInTimes = checkIns;
    });
    try {
      final entries = await locator<GetWeightLogUsecase>().getAllEntries();
      if (!mounted) return;
      final trend = emaTrend([for (final e in entries) (e.date, e.weightKg)]);
      setState(() {
        _trend = trend;
        _weighTimes = [for (final e in entries) e.date];
      });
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

  Future<void> _quickPhoto() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (!await PhotoDiary.capture(ImageSource.camera)) return;
      final count = await PhotoDiary.countOn(DateTime.now());
      messenger.showSnackBar(
        SnackBar(content: Text('Фото сохранено. Сегодня: $count')),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Не удалось открыть камеру.')),
      );
    }
  }

  void _setHabit(HabitState next) {
    setState(() => _habit = next);
    LazyStore.update((d) => d['habit'] = next.toJson(DateTime.now()));
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return RefreshIndicator(
      onRefresh: _load,
      child: LazyView(
        now: now,
        trend: _trend,
        tdee: _tdee,
        sources: _sources,
        habit: _habit,
        photosToday: countOnDay(_photoTimes, now),
        week: WeekSummary.of(
          now: now,
          weighIns: _weighTimes,
          photos: _photoTimes,
          checkIns: _checkInTimes,
          habitDays: _habit.doneDays.length,
        ),
        onQuickPhoto: _quickPhoto,
        onToggleHabitToday: () => _setHabit(_habit.toggle(now)),
        onPickHabit: (id) => _setHabit(_habit.pick(id)),
      ),
    );
  }
}

/// Число с запятой в качестве десятичного разделителя.
String _ru(double value, int digits) =>
    value.toStringAsFixed(digits).replaceAll('.', ',');

class _Tool {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget Function() page;
  const _Tool(this.icon, this.title, this.subtitle, this.page);
}

final _tools = <_Tool>[
  _Tool(
    Icons.photo_camera_outlined,
    'Фотодневник',
    'Фото еды без подсчёта',
    () => const PhotoDiaryPage(),
  ),
  _Tool(
    Icons.psychology_alt_outlined,
    'Я голоден?',
    'Голод или эмоции',
    () => const HungerCheckInPage(),
  ),
  _Tool(
    Icons.shopping_basket_outlined,
    'Полезно и приятно',
    'Наборы продуктов',
    () => const ProductSetsPage(),
  ),
  _Tool(
    Icons.directions_walk,
    'Движение',
    'Идеи и напоминания',
    () => const MicroActivitiesPage(),
  ),
  _Tool(
    Icons.volunteer_activism_outlined,
    'Поддержка',
    'Группы и самопроверка',
    () => const SupportPage(),
  ),
];

/// Содержимое вкладки «Легко» без загрузки данных — удобно тестировать.
class LazyView extends StatelessWidget {
  final DateTime now;
  final List<TrendPoint> trend;
  final AdaptiveTdee? tdee;
  final List<CalorieSource> sources;
  final HabitState habit;
  final int photosToday;
  final WeekSummary week;
  final VoidCallback onQuickPhoto;
  final VoidCallback onToggleHabitToday;
  final ValueChanged<String> onPickHabit;

  const LazyView({
    super.key,
    required this.now,
    required this.trend,
    required this.tdee,
    required this.sources,
    required this.habit,
    required this.photosToday,
    required this.week,
    required this.onQuickPhoto,
    required this.onToggleHabitToday,
    required this.onPickHabit,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final dayIndex = now.difference(DateTime(2026)).inDays;
    final myth = foodMyths[dayIndex % foodMyths.length];
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            _QuickPhotoCard(count: photosToday, onTap: onQuickPhoto),
            const SizedBox(height: 12),
            HabitCard(
              state: habit,
              now: now,
              onToggleToday: onToggleHabitToday,
              onPick: onPickHabit,
            ),
            const SizedBox(height: 12),
            WeekSummaryCard(week: week),
            const SizedBox(height: 12),
            _WeightTrendCard(trend: trend),
            if (tdee != null) ...[
              const SizedBox(height: 12),
              _TdeeCard(tdee: tdee!),
            ],
            if (sources.isNotEmpty) ...[
              const SizedBox(height: 12),
              _SwapsCard(sources: sources),
            ],
            const SizedBox(height: 20),
            Text('Инструменты', style: t.titleMedium),
            const SizedBox(height: 8),
            _ToolGrid(tools: _tools),
            const SizedBox(height: 20),
            Text('Еда не враг', style: t.titleMedium),
            const SizedBox(height: 8),
            _MythCard(myth: myth, highlighted: true),
            ExpansionTile(
              title: const Text('Все карточки'),
              children: [for (final m in foodMyths) _MythCard(myth: m)],
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolGrid extends StatelessWidget {
  final List<_Tool> tools;
  const _ToolGrid({required this.tools});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final columns = constraints.maxWidth >= 560
            ? 3
            : (constraints.maxWidth < 300 || scale > 1.6 ? 1 : 2);
        final rows = <Widget>[];
        for (var i = 0; i < tools.length; i += columns) {
          final chunk = tools.skip(i).take(columns).toList();
          rows.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var c = 0; c < chunk.length; c++) ...[
                      if (c > 0) const SizedBox(width: 8),
                      Expanded(child: _ToolTile(tool: chunk[c])),
                    ],
                  ],
                ),
              ),
            ),
          );
        }
        return Column(children: rows);
      },
    );
  }
}

class _ToolTile extends StatelessWidget {
  final _Tool tool;
  const _ToolTile({required this.tool});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => tool.page())),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: scheme.primaryContainer,
                foregroundColor: scheme.onPrimaryContainer,
                child: Icon(tool.icon, size: 20),
              ),
              const SizedBox(height: 10),
              Text(tool.title, style: t.titleSmall),
              const SizedBox(height: 2),
              Text(
                tool.subtitle,
                style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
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
          'Тренд снижается: на ${_ru(weekly.abs(), 2)} кг в неделю. Так держать.';
    } else if (weekly > 0.05) {
      verdict =
          'Тренд растёт: на ${_ru(weekly, 2)} кг в неделю. Без паники — '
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
              '${_ru(last.trendKg, 1)} кг',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            Text('Последнее взвешивание: ${_ru(last.weightKg, 1)} кг'),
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
      margin: EdgeInsets.only(bottom: highlighted ? 0 : 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (highlighted) ...[
              Text(
                'Миф дня',
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(color: scheme.primary),
              ),
              const SizedBox(height: 8),
            ],
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Text(
                'Доказательность: ${myth.level}',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Миф: ${myth.myth}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(myth.evidence),
          ],
        ),
      ),
    );
  }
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

class _QuickPhotoCard extends StatelessWidget {
  final int count;
  final VoidCallback onTap;
  const _QuickPhotoCard({required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              onPressed: onTap,
              icon: const Icon(Icons.photo_camera),
              label: const Text('Снять еду'),
            ),
            const SizedBox(height: 8),
            Text(
              count == 0
                  ? 'Одно фото на приём пищи. Считать ничего не нужно.'
                  : 'Сегодня в фотодневнике: $count',
              textAlign: TextAlign.center,
              style: t.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

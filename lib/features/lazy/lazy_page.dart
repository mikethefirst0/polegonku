import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_weight_log_usecase.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_weight_log_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/features/lazy/evidence_page.dart';
import 'package:opennutritracker/features/lazy/first_steps.dart';
import 'package:opennutritracker/features/lazy/if_then_plans.dart';
import 'package:opennutritracker/features/lazy/measurements.dart';
import 'package:opennutritracker/features/lazy/portion_guide.dart';
import 'package:opennutritracker/features/lazy/goal_forecast.dart';
import 'package:opennutritracker/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:opennutritracker/features/profile/presentation/widgets/set_weight_dialog.dart';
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
  double? _targetKg;
  double? _profileKg;
  BodyWeightUnit _unit = BodyWeightUnit.kg;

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
      final user = await locator<GetUserUsecase>().getUserData();
      final config = await locator<GetConfigUsecase>().getConfig();
      if (!mounted) return;
      setState(() {
        _targetKg = user.targetWeightKg;
        _profileKg = user.weightKG;
        _unit = config.bodyWeightUnit;
      });
    } catch (_) {
      // Профиль ещё не заполнен — прогноз по цели просто не показываем.
    }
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

  Future<void> _logWeight() async {
    final initial = _trend.isNotEmpty ? _trend.last.weightKg : _profileKg;
    final newKg = await showDialog<double>(
      context: context,
      builder: (_) => SetWeightDialog(initialKg: initial ?? 70, unit: _unit),
    );
    if (newKg == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final now = DateTime.now();
      await locator<AddWeightLogUsecase>().addEntry(
        WeightLogEntity(
          date: DateTime(now.year, now.month, now.day),
          weightKg: newKg,
        ),
      );
      // Через ProfileBloc, чтобы главный экран и профиль обновились сразу.
      final user = await locator<GetUserUsecase>().getUserData();
      await locator<ProfileBloc>().updateUser(user);
      messenger.showSnackBar(const SnackBar(content: Text('Вес записан.')));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Не удалось записать вес.')),
      );
    }
    LazyData.notifyChanged();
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
        hasPhotos: _photoTimes.isNotEmpty,
        targetKg: _targetKg,
        weighedToday: countOnDay(_weighTimes, now) > 0,
        onLogWeight: _logWeight,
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
    Icons.straighten,
    'Замеры',
    'Талия и напоминание',
    () => const MeasurementsPage(),
  ),
  _Tool(
    Icons.directions_walk,
    'Движение',
    'Идеи и напоминания',
    () => const MicroActivitiesPage(),
  ),
  _Tool(
    Icons.pie_chart_outline,
    'Тарелка и ладонь',
    'Порции без подсчёта',
    () => const PortionGuidePage(),
  ),
  _Tool(
    Icons.alt_route,
    'Трудные моменты',
    'Планы «если — то»',
    () => const IfThenPlansPage(),
  ),
];

/// Справочные разделы: открываются реже, поэтому списком, а не плитками.
final _references = <_Tool>[
  _Tool(
    Icons.shopping_basket_outlined,
    'Полезно и приятно',
    'Готовые наборы продуктов из магазинов',
    () => const ProductSetsPage(),
  ),
  _Tool(
    Icons.science_outlined,
    'Как это устроено',
    'Доказательная диетология без мифов',
    () => const EvidencePage(),
  ),
  _Tool(
    Icons.volunteer_activism_outlined,
    'Поддержка',
    'Группы взаимопомощи и самопроверка',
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

  /// Есть ли в фотодневнике хотя бы одно фото (для «Первых шагов»).
  final bool hasPhotos;
  final WeekSummary week;

  /// Целевой вес из профиля; null — прогноз не показывается.
  final double? targetKg;
  final bool weighedToday;

  /// null — кнопка записи веса скрыта.
  final VoidCallback? onLogWeight;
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
    this.hasPhotos = false,
    required this.week,
    this.targetKg,
    this.weighedToday = false,
    this.onLogWeight,
    required this.onQuickPhoto,
    required this.onToggleHabitToday,
    required this.onPickHabit,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final dayIndex = now.difference(DateTime(2026)).inDays;
    final myth = foodMyths[dayIndex % foodMyths.length];
    final steps = FirstSteps(
      weighed: trend.isNotEmpty,
      photographed: hasPhotos || photosToday > 0,
      habitPicked: habit.habitId != null,
    );
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            if (!steps.complete) ...[
              FirstStepsCard(
                steps: steps,
                onWeigh: onLogWeight,
                onPhoto: onQuickPhoto,
                onPickHabit: () => showHabitPicker(
                  context,
                  current: habit.habitId,
                  onPick: onPickHabit,
                ),
              ),
              const SizedBox(height: 12),
            ],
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
            _WeightTrendCard(
              trend: trend,
              now: now,
              targetKg: targetKg,
              weighedToday: weighedToday,
              onLogWeight: onLogWeight,
            ),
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
            const SizedBox(height: 12),
            Text('Полезное', style: t.titleMedium),
            const SizedBox(height: 8),
            _ReferenceList(items: _references),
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

class _ReferenceList extends StatelessWidget {
  final List<_Tool> items;
  const _ReferenceList({required this.items});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: 16,
                endIndent: 16,
                color: scheme.outlineVariant,
              ),
            ListTile(
              leading: Icon(items[i].icon, color: scheme.primary),
              title: Text(items[i].title),
              subtitle: Text(items[i].subtitle),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => items[i].page())),
            ),
          ],
        ],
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
  final DateTime now;
  final double? targetKg;
  final bool weighedToday;
  final VoidCallback? onLogWeight;
  const _WeightTrendCard({
    required this.trend,
    required this.now,
    this.targetKg,
    this.weighedToday = false,
    this.onLogWeight,
  });

  Widget? _logButton() {
    if (onLogWeight == null) return null;
    return SizedBox(
      width: double.infinity,
      // «Снять еду» остаётся единственной залитой кнопкой на экране.
      child: weighedToday
          ? TextButton.icon(
              onPressed: onLogWeight,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Изменить вес за сегодня'),
            )
          : OutlinedButton.icon(
              onPressed: onLogWeight,
              icon: const Icon(Icons.monitor_weight_outlined),
              label: const Text('Записать вес'),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final button = _logButton();
    if (trend.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Тренд веса', style: t.titleMedium),
              const SizedBox(height: 8),
              const Text(
                'Взвешивайтесь утром после туалета, 3–7 раз в неделю. '
                'После первой записи здесь появится сглаженный тренд.',
              ),
              if (button != null) ...[const SizedBox(height: 12), button],
            ],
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
    final forecast = goalForecast(trend, targetKg);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Тренд веса', style: t.titleMedium),
            const SizedBox(height: 8),
            Text('${_ru(last.trendKg, 1)} кг', style: t.headlineMedium),
            Text('Последнее взвешивание: ${_ru(last.weightKg, 1)} кг'),
            if (trend.length >= 3) ...[
              const SizedBox(height: 12),
              TrendChart(points: trend),
            ],
            const SizedBox(height: 8),
            Text(verdict),
            if (forecast != null) ...[
              const SizedBox(height: 8),
              _GoalLine(forecast: forecast, targetKg: targetKg!, now: now),
            ],
            const SizedBox(height: 4),
            Text(
              'Скачки на весах — это вода и соль; ориентируйтесь на тренд.',
              style: t.bodySmall,
            ),
            if (button != null) ...[const SizedBox(height: 12), button],
          ],
        ),
      ),
    );
  }
}

/// Строка «до цели осталось…» с прогнозом срока.
class _GoalLine extends StatelessWidget {
  final GoalForecast forecast;
  final double targetKg;
  final DateTime now;
  const _GoalLine({
    required this.forecast,
    required this.targetKg,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final goal = _ru(targetKg, 1);
    final String text;
    if (forecast.reached) {
      text =
          'Цель $goal кг достигнута по тренду. Дальше задача — удержать: '
          'продолжайте взвешиваться и ешьте на уровне своего расхода.';
    } else {
      final left =
          'До цели $goal кг осталось ${_ru(forecast.remainingKg, 1)} кг.';
      final weeks = forecast.weeks;
      if (weeks == null) {
        text = '$left Прогноз появится, когда тренд пойдёт к цели.';
      } else {
        final span =
            'примерно $weeks ${ruPlural(weeks, 'неделя', 'недели', 'недель')}';
        text =
            '$left При текущем темпе это $span — '
            '${etaLabel(forecast.eta!, now)}.';
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              forecast.reached ? Icons.flag : Icons.flag_outlined,
              size: 20,
              color: scheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(text)),
          ],
        ),
        if (forecast.tooFast) ...[
          const SizedBox(height: 6),
          Text(
            'Темп выше 1 % массы тела в неделю — быстрее, чем обычно советуют. '
            'Можно есть немного больше: результат будет устойчивее.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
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

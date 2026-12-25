import 'package:opennutritracker/features/lazy/weight_trend.dart';

/// Энергия 1 кг жировой ткани — общепринятая оценка ~7700 ккал.
const kcalPerKg = 7700.0;

class AdaptiveTdee {
  final double tdee;
  final double avgIntake;
  final int loggedDays;
  const AdaptiveTdee(this.tdee, this.avgIntake, this.loggedDays);
}

/// Фактический расход по данным дневника и тренда веса (подход MacroFactor):
/// TDEE = средние калории − Δтренд·7700 / дни. Null, если данных мало.
AdaptiveTdee? adaptiveTdee(
  List<(DateTime, double)> dailyKcal,
  List<TrendPoint> trend, {
  int windowDays = 21,
  int minLoggedDays = 10,
}) {
  if (trend.length < 2) return null;
  final end = trend.last.date;
  final start = end.subtract(Duration(days: windowDays));
  final logged = dailyKcal
      .where((d) => d.$2 > 300 && !d.$1.isBefore(start) && !d.$1.isAfter(end))
      .toList();
  if (logged.length < minLoggedDays) return null;
  final avg = logged.map((d) => d.$2).reduce((a, b) => a + b) / logged.length;
  final base = trend.firstWhere(
    (p) => !p.date.isBefore(start),
    orElse: () => trend.first,
  );
  final span = end.difference(base.date).inDays;
  if (span < 7) return null;
  final delta = trend.last.trendKg - base.trendKg;
  return AdaptiveTdee(avg - delta * kcalPerKg / span, avg, logged.length);
}

class CalorieSource {
  final String name;
  final double weeklyKcal;
  final String tip;
  const CalorieSource(this.name, this.weeklyKcal, this.tip);
}

const _swaps = <(List<String>, String)>[
  (
    ['сок', 'juice', 'нектар'],
    'Целый фрукт вместо сока: та же сладость, меньше калорий и больше сытости.',
  ),
  (
    ['кола', 'газир', 'лимонад', 'cola', 'soda'],
    'Версия zero — вкус тот же, калорий почти нет.',
  ),
  (
    ['пиво', 'вино', 'beer', 'wine', 'водка', 'коктейл'],
    'Алкоголь — пустые калории и аппетит. Чередуйте с водой или выбирайте безалкогольное.',
  ),
  (
    ['майонез', 'mayo'],
    'Греческий йогурт с чесноком или соус zero вместо майонеза: в 5–10 раз меньше калорий.',
  ),
  (
    ['масло', 'oil', 'butter'],
    'Масло отмеряйте ложкой или распылителем: «на глаз» легко добавить 200+ ккал.',
  ),
  (
    ['чипс', 'chips', 'сухарик'],
    'Попкорн без масла или чипсы нори: тот же хруст, втрое меньше калорий.',
  ),
  (
    ['шоколад', 'chocolate', 'конфет', 'печень', 'cookie', 'торт', 'пирож'],
    'Оставьте сладкое, но в меньшей порции или замените на зефир, пастилу, протеиновый пудинг.',
  ),
  (
    ['сыр', 'cheese'],
    'Сыр 15–17 % или зернёный творог: белка столько же, жира меньше.',
  ),
  (
    ['колбас', 'сосис', 'sausage', 'бекон'],
    'Куриная или индейка-ветчина, запечённое филе вместо колбасы.',
  ),
  (
    ['хлеб', 'батон', 'bread', 'булк'],
    'Цельнозерновой хлеб или хлебцы и больше овощей на тарелке — сытнее при меньших калориях.',
  ),
  (
    ['сахар', 'sugar'],
    'Подсластитель (эритрит, стевия, сукралоза) в чай и кофе — безопасен в обычных количествах.',
  ),
  (
    ['орех', 'nut', 'семечк'],
    'Орехи полезны, но плотные: отсыпайте порцию 20–30 г, а не едите из пачки.',
  ),
];

String swapTip(String name, double weeklyKcal) {
  final n = name.toLowerCase();
  for (final (keys, tip) in _swaps) {
    if (keys.any(n.contains)) return tip;
  }
  final saved = (weeklyKcal * 0.2).round();
  return 'Порция на 20 % меньше сэкономит около $saved ккал в неделю без отказа от продукта.';
}

/// Топ источников калорий за последние [days] дней.
List<CalorieSource> topCalorieSources(
  List<(String, DateTime, double)> intakes, {
  int days = 7,
  int top = 3,
  DateTime? now,
}) {
  final from = (now ?? DateTime.now()).subtract(Duration(days: days));
  final sums = <String, double>{};
  for (final (name, at, kcal) in intakes) {
    if (at.isBefore(from) || kcal <= 0 || name.trim().isEmpty) continue;
    sums[name] = (sums[name] ?? 0) + kcal;
  }
  final sorted = sums.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return [
    for (final e in sorted.take(top))
      CalorieSource(e.key, e.value, swapTip(e.key, e.value)),
  ];
}

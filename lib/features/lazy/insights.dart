import 'package:opennutritracker/generated/l10n.dart';

class CalorieSource {
  final String name;
  final double weeklyKcal;
  const CalorieSource(this.name, this.weeklyKcal);
}

enum _SwapKind {
  juice,
  soda,
  alcohol,
  mayo,
  oil,
  chips,
  sweets,
  cheese,
  sausage,
  bread,
  sugar,
  nuts,
}

const _swaps = <(List<String>, _SwapKind)>[
  (['сок', 'juice', 'нектар'], _SwapKind.juice),
  (['кола', 'газир', 'лимонад', 'cola', 'soda'], _SwapKind.soda),
  (['пиво', 'вино', 'beer', 'wine', 'водка', 'коктейл'], _SwapKind.alcohol),
  (['майонез', 'mayo'], _SwapKind.mayo),
  (['масло', 'oil', 'butter'], _SwapKind.oil),
  (['чипс', 'chips', 'сухарик'], _SwapKind.chips),
  (
    ['шоколад', 'chocolate', 'конфет', 'печень', 'cookie', 'торт', 'пирож'],
    _SwapKind.sweets,
  ),
  (['сыр', 'cheese'], _SwapKind.cheese),
  (['колбас', 'сосис', 'sausage', 'бекон'], _SwapKind.sausage),
  (['хлеб', 'батон', 'bread', 'булк'], _SwapKind.bread),
  (['сахар', 'sugar'], _SwapKind.sugar),
  (['орех', 'nut', 'семечк'], _SwapKind.nuts),
];

String _swapTip(S s, _SwapKind kind) => switch (kind) {
  _SwapKind.juice => s.lazySwapsTipJuice,
  _SwapKind.soda => s.lazySwapsTipSoda,
  _SwapKind.alcohol => s.lazySwapsTipAlcohol,
  _SwapKind.mayo => s.lazySwapsTipMayo,
  _SwapKind.oil => s.lazySwapsTipOil,
  _SwapKind.chips => s.lazySwapsTipChips,
  _SwapKind.sweets => s.lazySwapsTipSweets,
  _SwapKind.cheese => s.lazySwapsTipCheese,
  _SwapKind.sausage => s.lazySwapsTipSausage,
  _SwapKind.bread => s.lazySwapsTipBread,
  _SwapKind.sugar => s.lazySwapsTipSugar,
  _SwapKind.nuts => s.lazySwapsTipNuts,
};

String swapTip(S s, String name, double weeklyKcal) {
  final n = name.toLowerCase();
  for (final (keys, kind) in _swaps) {
    if (keys.any(n.contains)) return _swapTip(s, kind);
  }
  final saved = (weeklyKcal * 0.2).round();
  return s.lazySwapsPortionTip(saved);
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
  return [for (final e in sorted.take(top)) CalorieSource(e.key, e.value)];
}

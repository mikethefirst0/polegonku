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

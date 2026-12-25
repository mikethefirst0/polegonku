import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:path_provider/path_provider.dart';

/// Чек-ин голода перед едой: шкала 1–10 + причина. Помогает отличать
/// физический голод от эмоционального (интуитивное/осознанное питание).
class CheckIn {
  final DateTime at;
  final int hunger;
  final String reason;
  const CheckIn(this.at, this.hunger, this.reason);

  Map<String, Object> toJson() => {
    'at': at.toIso8601String(),
    'h': hunger,
    'r': reason,
  };
  static CheckIn fromJson(Map<String, dynamic> j) => CheckIn(
    DateTime.parse(j['at'] as String),
    j['h'] as int,
    j['r'] as String,
  );
}

const checkInReasons = [
  'Голод',
  'Время по расписанию',
  'Скука',
  'Стресс',
  'Усталость',
  'Компания',
  'Вкусно выглядит',
];

class CheckInStore {
  static Future<File> _file() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}${Platform.pathSeparator}${LazyData.checkInsFile}');
  }

  static Future<List<CheckIn>> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) return [];
      final list = jsonDecode(await f.readAsString()) as List;
      return [
        for (final j in list) CheckIn.fromJson(j as Map<String, dynamic>),
      ];
    } catch (_) {
      return [];
    }
  }

  static Future<void> add(CheckIn c) async {
    final all = await load()
      ..add(c);
    final keep = all.length > 500 ? all.sublist(all.length - 500) : all;
    await (await _file()).writeAsString(
      jsonEncode([for (final c in keep) c.toJson()]),
    );
    LazyData.notifyChanged();
  }
}

/// Доля «неголодных» поводов (голод ≤ 3 или причина не «Голод») за 14 дней.
double emotionalShare(List<CheckIn> items, {DateTime? now}) {
  final from = (now ?? DateTime.now()).subtract(const Duration(days: 14));
  final recent = items.where((c) => c.at.isAfter(from)).toList();
  if (recent.isEmpty) return 0;
  final e = recent.where(
    (c) =>
        c.hunger <= 3 ||
        (c.reason != 'Голод' && c.reason != 'Время по расписанию'),
  );
  return e.length / recent.length;
}

class HungerCheckInPage extends StatefulWidget {
  const HungerCheckInPage({super.key});

  @override
  State<HungerCheckInPage> createState() => _HungerCheckInPageState();
}

class _HungerCheckInPageState extends State<HungerCheckInPage> {
  double _hunger = 5;
  String _reason = checkInReasons.first;
  List<CheckIn> _items = [];

  @override
  void initState() {
    super.initState();
    CheckInStore.load().then(
      (v) => mounted ? setState(() => _items = v) : null,
    );
  }

  String get _hint {
    final h = _hunger.round();
    if (h <= 3)
      return 'Похоже, тело не голодно. Попробуйте подождать 10 минут, выпить воды или сделать что-то приятное — если желание останется, ешьте спокойно.';
    if (h <= 6)
      return 'Умеренный голод — хорошее время поесть. Начните с белка и овощей.';
    return 'Сильный голод. Ешьте не откладывая и медленно: сильный голод толкает к перееданию.';
  }

  Future<void> _save() async {
    final c = CheckIn(DateTime.now(), _hunger.round(), _reason);
    await CheckInStore.add(c);
    if (!mounted) return;
    setState(() => _items = [..._items, c]);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Записано. Приятного аппетита.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final share = emotionalShare(_items);
    final recent = _items.reversed.take(10).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Я голоден?')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Насколько вы голодны: ${_hunger.round()} из 10',
            style: t.titleMedium,
          ),
          Slider(
            value: _hunger,
            min: 1,
            max: 10,
            divisions: 9,
            label: '${_hunger.round()}',
            onChanged: (v) => setState(() => _hunger = v),
          ),
          Text(_hint),
          const SizedBox(height: 16),
          Text('Что подталкивает поесть?', style: t.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final r in checkInReasons)
                ChoiceChip(
                  label: Text(r),
                  selected: _reason == r,
                  onSelected: (_) => setState(() => _reason = r),
                ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check),
            label: const Text('Отметить'),
          ),
          if (_items.length >= 5) ...[
            const SizedBox(height: 24),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'За 14 дней ${(share * 100).round()} % приёмов пищи были без сильного голода. '
                  '${share > 0.4 ? 'Это частый сценарий: эмоциональное питание лечится не запретами, а другими способами справляться со скукой и стрессом. Посмотрите раздел «Поддержка».' : 'Вы в основном едите по голоду — отлично.'}',
                ),
              ),
            ),
          ],
          if (recent.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Последние отметки', style: t.titleSmall),
            for (final c in recent)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(radius: 14, child: Text('${c.hunger}')),
                title: Text(c.reason),
                trailing: Text(DateFormat('d.MM HH:mm').format(c.at)),
              ),
          ],
        ],
      ),
    );
  }
}

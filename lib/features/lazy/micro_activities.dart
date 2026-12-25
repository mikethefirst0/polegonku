import 'package:flutter/material.dart';

/// Микроактивности (NEAT) для сидячей работы и жизни дома.
class MicroActivity {
  final String title;
  final String how;
  final String where;
  const MicroActivity(this.title, this.how, this.where);
}

const microActivities = <MicroActivity>[
  MicroActivity(
    'Встать и пройтись 2 минуты',
    'Каждые 30–45 минут сидения',
    'работа, дом',
  ),
  MicroActivity(
    'Ходить во время звонков',
    'Любой разговор без камеры — на ногах',
    'дом',
  ),
  MicroActivity(
    '10 минут прогулки после еды',
    'Хотя бы по квартире: снижает пик сахара после еды',
    'дом, улица',
  ),
  MicroActivity('20 приседаний', '«Перекус движением» 3–5 раз в день', 'везде'),
  MicroActivity(
    'Лестница 1–2 пролёта',
    'Вместо лифта хотя бы часть пути',
    'подъезд, офис',
  ),
  MicroActivity(
    'Стоя 15 минут в час',
    'Подставка под ноутбук или кухонная столешница',
    'работа',
  ),
  MicroActivity(
    'Упражнения сидя',
    'Подъёмы прямых ног, сжатия ягодиц, разгибания рук с бутылкой воды',
    'за столом, у телевизора',
  ),
  MicroActivity(
    'Аудиокнига только на ходу',
    'Привяжите любимое удовольствие к ходьбе',
    'улица, квартира',
  ),
  MicroActivity(
    'Уборка под музыку',
    '3 песни в бодром темпе ≈ 10 минут',
    'дом',
  ),
  MicroActivity(
    '+1000 шагов к своей норме',
    'Повышайте цель раз в 2 недели, не раньше',
    'везде',
  ),
];

class MicroActivitiesPage extends StatelessWidget {
  const MicroActivitiesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Движение без усилий')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          const Padding(
            padding: EdgeInsets.all(4),
            child: Text(
              'Бытовая активность (NEAT) у разных людей отличается на сотни ккал в день. '
              'Для сидячего образа жизни это главный рычаг: выберите одну привычку на неделю.',
            ),
          ),
          for (final a in microActivities)
            Card(
              child: ListTile(
                leading: const Icon(Icons.directions_walk),
                title: Text(a.title),
                subtitle: Text('${a.how}\n${a.where}'),
                isThreeLine: true,
              ),
            ),
        ],
      ),
    );
  }
}

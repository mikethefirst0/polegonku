import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Курируемые наборы продуктов из российской розницы.
/// Калорийность — типичный диапазон на 100 г, точное значение сверять с упаковкой
/// (или сканировать штрихкод: данные Open Food Facts).
class ProductItem {
  final String name;
  final String kcal;
  final String query;
  const ProductItem(this.name, this.kcal, this.query);
}

class ProductSet {
  final String title;
  final String subtitle;
  final IconData icon;
  final List<ProductItem> items;
  const ProductSet(this.title, this.subtitle, this.icon, this.items);
}

const productSets = <ProductSet>[
  ProductSet(
    'Сладкий вечер < 150 ккал',
    'Десерт без чувства вины',
    Icons.icecream_outlined,
    [
      ProductItem('Желе без сахара', '5–40', 'желе без сахара'),
      ProductItem('Протеиновый пудинг', '70–100', 'протеиновый пудинг'),
      ProductItem('Зефир, 1–2 шт', '~30–35 за шт', 'зефир'),
      ProductItem('Мороженое протеиновое', '80–150', 'протеиновое мороженое'),
      ProductItem('Мармелад без сахара', '150–250', 'мармелад без сахара'),
    ],
  ),
  ProductSet(
    'Белковый перекус',
    'Сытость на 2–3 часа',
    Icons.egg_alt_outlined,
    [
      ProductItem('Скир', '55–70', 'скир'),
      ProductItem('Греческий йогурт 0–2 %', '55–80', 'греческий йогурт 2%'),
      ProductItem('Зернёный творог', '90–110', 'зерненый творог'),
      ProductItem('Творожный десерт 0 %', '70–110', 'творожный десерт 0%'),
      ProductItem('Кефир 1 %', '38–40', 'кефир 1%'),
    ],
  ),
  ProductSet(
    'Хрустящее вместо чипсов',
    'Объём и хруст',
    Icons.cookie_outlined,
    [
      ProductItem(
        'Попкорн без масла',
        '~380, но лёгкий: 20 г = 75 ккал',
        'попкорн без масла',
      ),
      ProductItem('Хлебцы', '300–380, 1 шт ≈ 30', 'хлебцы'),
      ProductItem('Чипсы нори', '~400, пачка 5 г = 20', 'чипсы нори'),
      ProductItem('Огурцы, морковь, редис', '15–35', 'овощи для перекуса'),
    ],
  ),
  ProductSet(
    'Ужин за 10 минут',
    'Без готовки по рецептам',
    Icons.dinner_dining_outlined,
    [
      ProductItem(
        'Замороженная овощная смесь',
        '25–60',
        'овощная смесь замороженная',
      ),
      ProductItem('Куриное филе / индейка', '110–120', 'куриное филе'),
      ProductItem('Яйца', '~150', 'яйца'),
      ProductItem(
        'Фасоль / нут в собственном соку',
        '80–120',
        'фасоль консервированная',
      ),
      ProductItem('Соус zero', '5–60', 'соус без сахара'),
    ],
  ),
  ProductSet(
    'Напитки',
    'Жидкие калории — первое, что стоит убрать',
    Icons.local_drink_outlined,
    [
      ProductItem('Газировка zero', '0–1', 'газировка без сахара'),
      ProductItem('Минеральная вода с лимоном', '0', 'минеральная вода'),
      ProductItem('Айран', '25–40', 'айран'),
      ProductItem('Чай / кофе без сахара', '0–5', 'чай'),
    ],
  ),
];

enum Shop {
  ozon('Ozon', 'https://www.ozon.ru/search/?text='),
  wb('WB', 'https://www.wildberries.ru/catalog/0/search.aspx?search='),
  vkusvill('ВкусВилл', 'https://vkusvill.ru/search/?q=');

  final String label;
  final String base;
  const Shop(this.label, this.base);
  Uri uri(String q) => Uri.parse('$base${Uri.encodeQueryComponent(q)}');
}

class ProductSetsPage extends StatelessWidget {
  const ProductSetsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Полезно и приятно')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          const Padding(
            padding: EdgeInsets.all(4),
            child: Text(
              'Калорийность указана на 100 г как типичный диапазон. Точное значение — на упаковке или по штрихкоду.',
            ),
          ),
          for (final s in productSets)
            Card(
              child: ExpansionTile(
                leading: Icon(s.icon),
                title: Text(s.title),
                subtitle: Text(s.subtitle),
                children: [
                  for (final p in s.items)
                    ListTile(
                      title: Text(p.name),
                      subtitle: Text('${p.kcal} ккал'),
                      trailing: Wrap(
                        spacing: 4,
                        children: [
                          for (final shop in Shop.values)
                            ActionChip(
                              label: Text(shop.label),
                              onPressed: () => launchUrl(
                                shop.uri(p.query),
                                mode: LaunchMode.externalApplication,
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

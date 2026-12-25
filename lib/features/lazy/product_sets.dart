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
      ProductItem('Зефир, 1–2 шт', '~30–35 ккал за штуку', 'зефир'),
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
        '~380 на 100 г, но 20 г — 75 ккал',
        'попкорн без масла',
      ),
      ProductItem('Хлебцы', '300–380 на 100 г, 1 шт — 30 ккал', 'хлебцы'),
      ProductItem(
        'Чипсы нори',
        '~400 на 100 г, пачка 5 г — 20 ккал',
        'чипсы нори',
      ),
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

class ProductSetsPage extends StatefulWidget {
  const ProductSetsPage({super.key});

  @override
  State<ProductSetsPage> createState() => _ProductSetsPageState();
}

class _ProductSetsPageState extends State<ProductSetsPage> {
  int? _filter;

  @override
  Widget build(BuildContext context) {
    final sets = _filter == null ? productSets : [productSets[_filter!]];
    return Scaffold(
      appBar: AppBar(title: const Text('Полезно и приятно')),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: SizedBox(
              height: 56,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: const Text('Все'),
                      selected: _filter == null,
                      onSelected: (_) => setState(() => _filter = null),
                    ),
                  ),
                  for (var i = 0; i < productSets.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        avatar: Icon(productSets[i].icon, size: 18),
                        label: Text(productSets[i].title),
                        selected: _filter == i,
                        onSelected: (_) =>
                            setState(() => _filter = _filter == i ? null : i),
                      ),
                    ),
                ],
              ),
            ),
          ),
          for (final s in sets) ...[
            SliverToBoxAdapter(child: _SetHeader(set: s)),
            SliverList.separated(
              itemCount: s.items.length,
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, indent: 16, endIndent: 16),
              itemBuilder: (context, i) => _ProductRow(item: s.items[i]),
            ),
          ],
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 32),
              child: Text(
                'Калорийность — типичный диапазон на 100 г. Точное значение смотрите на упаковке или по штрихкоду.',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SetHeader extends StatelessWidget {
  final ProductSet set;
  const _SetHeader({required this.set});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: scheme.primaryContainer,
            foregroundColor: scheme.onPrimaryContainer,
            child: Icon(set.icon),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(set.title, style: text.titleMedium),
                Text(
                  set.subtitle,
                  style: text.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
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

class _ProductRow extends StatelessWidget {
  final ProductItem item;
  const _ProductRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      title: Text(item.name),
      subtitle: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(top: 4),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: scheme.secondaryContainer,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            item.kcal.contains('ккал')
                ? item.kcal
                : '${item.kcal} ккал на 100 г',
            style: TextStyle(color: scheme.onSecondaryContainer, fontSize: 12),
          ),
        ),
      ),
      trailing: IconButton.filledTonal(
        tooltip: 'Где купить',
        icon: const Icon(Icons.shopping_cart_outlined),
        onPressed: () => _showShops(context),
      ),
      onTap: () => _showShops(context),
    );
  }

  void _showShops(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(item.name, style: Theme.of(c).textTheme.titleLarge),
              const SizedBox(height: 4),
              Text('Поиск «${item.query}» в магазине'),
              const SizedBox(height: 16),
              for (final shop in Shop.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: FilledButton.tonalIcon(
                    icon: const Icon(Icons.open_in_new),
                    label: Text(shop.label),
                    onPressed: () {
                      Navigator.pop(c);
                      launchUrl(
                        shop.uri(item.query),
                        mode: LaunchMode.externalApplication,
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

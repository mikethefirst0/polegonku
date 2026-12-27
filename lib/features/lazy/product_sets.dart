import 'package:flutter/material.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:url_launcher/url_launcher.dart';

/// Курируемые наборы продуктов из российской розницы.
/// Калорийность — типичный диапазон на 100 г, точное значение сверять с упаковкой
/// (или сканировать штрихкод: данные Open Food Facts).
class ProductItem {
  final String name;
  final String kcal;
  final String query;

  /// true, когда [kcal] — готовая фраза («~30–35 ккал за штуку»), а не число
  /// на 100 г, к которому ещё добавляется единица измерения.
  final bool kcalIsFull;

  const ProductItem(
    this.name,
    this.kcal,
    this.query, {
    this.kcalIsFull = false,
  });
}

/// Подпись калорийности: диапазон на 100 г получает единицу измерения,
/// готовая фраза показывается как есть.
String productKcalLabel(S s, ProductItem item) =>
    item.kcalIsFull ? item.kcal : s.lazyProductsKcalPer100(item.kcal);

class ProductSet {
  /// Локаль-независимый идентификатор для Semantics(identifier:).
  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final List<ProductItem> items;
  const ProductSet(this.id, this.title, this.subtitle, this.icon, this.items);
}

/// Поисковые запросы магазинов остаются на русском в обеих локалях:
/// Ozon, Wildberries и ВкусВилл ищут по русским названиям товаров.
List<ProductSet> productSets(S s) => [
  ProductSet(
    'sweet',
    s.lazyProductsSweetTitle,
    s.lazyProductsSweetSubtitle,
    Icons.icecream_outlined,
    [
      ProductItem(s.lazyProductsJellyName, '5–40', 'желе без сахара'),
      ProductItem(
        s.lazyProductsProteinPuddingName,
        '70–100',
        'протеиновый пудинг',
      ),
      ProductItem(
        s.lazyProductsZefirName,
        s.lazyProductsZefirKcal,
        'зефир',
        kcalIsFull: true,
      ),
      ProductItem(
        s.lazyProductsProteinIceCreamName,
        '80–150',
        'протеиновое мороженое',
      ),
      ProductItem(
        s.lazyProductsMarmaladeName,
        '150–250',
        'мармелад без сахара',
      ),
    ],
  ),
  ProductSet(
    'protein',
    s.lazyProductsProteinTitle,
    s.lazyProductsProteinSubtitle,
    Icons.egg_alt_outlined,
    [
      ProductItem(s.lazyProductsSkyrName, '55–70', 'скир'),
      ProductItem(
        s.lazyProductsGreekYogurtName,
        '55–80',
        'греческий йогурт 2%',
      ),
      ProductItem(s.lazyProductsGrainCottageName, '90–110', 'зерненый творог'),
      ProductItem(
        s.lazyProductsCottageDessertName,
        '70–110',
        'творожный десерт 0%',
      ),
      ProductItem(s.lazyProductsKefirName, '38–40', 'кефир 1%'),
    ],
  ),
  ProductSet(
    'crunchy',
    s.lazyProductsCrunchyTitle,
    s.lazyProductsCrunchySubtitle,
    Icons.cookie_outlined,
    [
      ProductItem(
        s.lazyProductsPopcornName,
        s.lazyProductsPopcornKcal,
        'попкорн без масла',
        kcalIsFull: true,
      ),
      ProductItem(
        s.lazyProductsBreadCrispsName,
        s.lazyProductsBreadCrispsKcal,
        'хлебцы',
        kcalIsFull: true,
      ),
      ProductItem(
        s.lazyProductsNoriChipsName,
        s.lazyProductsNoriChipsKcal,
        'чипсы нори',
        kcalIsFull: true,
      ),
      ProductItem(s.lazyProductsVeggiesName, '15–35', 'овощи для перекуса'),
    ],
  ),
  ProductSet(
    'dinner',
    s.lazyProductsDinnerTitle,
    s.lazyProductsDinnerSubtitle,
    Icons.dinner_dining_outlined,
    [
      ProductItem(
        s.lazyProductsFrozenVegName,
        '25–60',
        'овощная смесь замороженная',
      ),
      ProductItem(s.lazyProductsChickenName, '110–120', 'куриное филе'),
      ProductItem(s.lazyProductsEggsName, '~150', 'яйца'),
      ProductItem(s.lazyProductsBeansName, '80–120', 'фасоль консервированная'),
      ProductItem(s.lazyProductsZeroSauceName, '5–60', 'соус без сахара'),
    ],
  ),
  ProductSet(
    'drinks',
    s.lazyProductsDrinksTitle,
    s.lazyProductsDrinksSubtitle,
    Icons.local_drink_outlined,
    [
      ProductItem(s.lazyProductsZeroSodaName, '0–1', 'газировка без сахара'),
      ProductItem(s.lazyProductsMineralWaterName, '0', 'минеральная вода'),
      ProductItem(s.lazyProductsAyranName, '25–40', 'айран'),
      ProductItem(s.lazyProductsTeaCoffeeName, '0–5', 'чай'),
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
    final s = S.of(context);
    final all = productSets(s);
    final visible = _filter == null ? all : [all[_filter!]];
    return Scaffold(
      appBar: AppBar(title: Text(s.lazyReferenceProductsTitle)),
      body: Semantics(
        identifier: 'products-list',
        container: true,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: SizedBox(
                // 48 dp chip touch target + 8 dp padding above and below.
                height: 64,
                // Row, не ListView: все чипы существуют в дереве семантики,
                // даже если строка прокручена вбок.
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Semantics(
                          identifier: 'products-filter-all',
                          child: FilterChip(
                            label: Text(s.allItemsLabel),
                            selected: _filter == null,
                            onSelected: (_) => setState(() => _filter = null),
                          ),
                        ),
                      ),
                      for (var i = 0; i < all.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Semantics(
                            identifier: 'products-filter-${all[i].id}',
                            child: FilterChip(
                              avatar: Icon(all[i].icon, size: 18),
                              label: Text(all[i].title),
                              selected: _filter == i,
                              onSelected: (_) => setState(
                                () => _filter = _filter == i ? null : i,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            for (final set in visible) ...[
              SliverToBoxAdapter(child: _SetHeader(set: set)),
              SliverList.separated(
                itemCount: set.items.length,
                separatorBuilder: (_, _) =>
                    const Divider(height: 1, indent: 16, endIndent: 16),
                itemBuilder: (context, i) => _ProductRow(item: set.items[i]),
              ),
            ],
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                child: Text(s.lazyProductsDisclaimer),
              ),
            ),
          ],
        ),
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
    final s = S.of(context);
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
            productKcalLabel(s, item),
            style: TextStyle(color: scheme.onSecondaryContainer, fontSize: 12),
          ),
        ),
      ),
      trailing: IconButton.filledTonal(
        // Явные 48 dp: у M3-кнопки по умолчанию коробка 40 dp.
        style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
        tooltip: s.lazyProductsWhereToBuy,
        icon: const Icon(Icons.shopping_cart_outlined),
        onPressed: () => _showShops(context),
      ),
      onTap: () => _showShops(context),
    );
  }

  void _showShops(BuildContext context) {
    final s = S.of(context);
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
              Text(s.lazyProductsSearchInShop(item.query)),
              const SizedBox(height: 16),
              for (final shop in Shop.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Semantics(
                    identifier: 'products-shop-${shop.name}',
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
                ),
            ],
          ),
        ),
      ),
    );
  }
}

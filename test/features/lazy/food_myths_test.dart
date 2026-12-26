import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/lazy/food_myths.dart';
import 'package:opennutritracker/generated/l10n.dart';

final _cyrillic = RegExp('[А-Яа-яЁё]');

void main() {
  final ru = foodMyths(lookupS(const Locale('ru')));
  final en = foodMyths(lookupS(const Locale('en')));

  test('food myths keep the same order and evidence levels', () {
    expect(ru, hasLength(12));
    expect(en, hasLength(12));
    expect(ru.map((m) => m.level).toList(), [
      'B',
      'A',
      'B',
      'A',
      'A',
      'A',
      'B',
      'B',
      'A',
      'B',
      'B',
      'B',
    ]);
    expect(en.map((m) => m.level).toList(), ru.map((m) => m.level).toList());
  });

  test('food myths keep exact Russian and English texts', () {
    expect(ru.first.myth, 'Есть после шести — гарантированно толстеть');
    expect(
      ru.first.evidence,
      'Вес определяется суммарным балансом калорий за дни и недели. Поздний ужин сам по себе не «откладывается в жир»; проблема бывает в том, что вечером легче переесть. Удобный режим важнее часов на циферблате.',
    );
    expect(ru[8].myth, 'Завтрак обязателен для похудения');
    expect(
      ru[8].evidence,
      'В метаанализе РКИ (Sievert, BMJ 2019) добавление завтрака не помогало снижать вес. Завтракать стоит, если так удобнее и меньше тянет переедать позже.',
    );
    expect(en.first.myth, 'Eating after six guarantees weight gain');
    expect(
      en.first.evidence,
      'Weight is determined by the total calorie balance over days and weeks. A late dinner by itself does not turn into fat; the problem can be that it is easier to overeat in the evening. A routine that works for you matters more than the clock.',
    );
    expect(en[8].myth, 'Breakfast is required for weight loss');
    expect(
      en[8].evidence,
      'In an RCT meta-analysis (Sievert, BMJ 2019), adding breakfast did not help with weight loss. Eat breakfast if it suits you better and makes you less likely to overeat later.',
    );
  });

  test('English myths have no Cyrillic and Russian myths do', () {
    for (final myth in en) {
      expect(myth.myth.trim(), isNotEmpty);
      expect(myth.evidence.trim(), isNotEmpty);
      expect(_cyrillic.hasMatch(myth.myth), isFalse);
      expect(_cyrillic.hasMatch(myth.evidence), isFalse);
    }
    for (final myth in ru) {
      expect(myth.myth.trim(), isNotEmpty);
      expect(myth.evidence.trim(), isNotEmpty);
      expect(_cyrillic.hasMatch(myth.myth), isTrue);
      expect(_cyrillic.hasMatch(myth.evidence), isTrue);
    }
  });
}

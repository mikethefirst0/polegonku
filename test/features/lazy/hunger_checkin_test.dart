import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/lazy/hunger_checkin.dart';
import 'package:opennutritracker/generated/l10n.dart';

void main() {
  final now = DateTime(2026, 1, 20);
  test('emotional share counts low hunger and non-hunger reasons', () {
    final items = [
      CheckIn(DateTime(2026, 1, 19), 7, 'Голод'),
      CheckIn(DateTime(2026, 1, 19), 2, 'Голод'),
      CheckIn(DateTime(2026, 1, 18), 6, 'Скука'),
      CheckIn(DateTime(2026, 1, 18), 5, 'Время по расписанию'),
      CheckIn(DateTime(2025, 12, 1), 1, 'Стресс'),
    ];
    expect(emotionalShare(items, now: now), 0.5);
  });
  test('json roundtrip', () {
    final c = CheckIn(DateTime(2026, 1, 1, 12), 4, 'Стресс');
    final r = CheckIn.fromJson(c.toJson());
    expect((r.at, r.hunger, r.reason), (c.at, c.hunger, c.reason));
  });

  test('reason ids understand ids and legacy Russian labels', () {
    expect(checkInReasonIds, hasLength(7));
    for (final id in checkInReasonIds) {
      expect(checkInReasonId(id), id);
    }
    expect(checkInReasonId('Голод'), 'hungry');
    expect(checkInReasonId('Время по расписанию'), 'scheduled');
    expect(checkInReasonId('Скука'), 'bored');
    expect(checkInReasonId('Стресс'), 'stress');
    expect(checkInReasonId('Усталость'), 'tired');
    expect(checkInReasonId('Компания'), 'company');
    expect(checkInReasonId('Вкусно выглядит'), 'tasty');
    expect(checkInReasonId('Свободная причина'), isNull);
  });

  test('reason labels are localized in both locales', () {
    final ru = lookupS(const Locale('ru'));
    final en = lookupS(const Locale('en'));
    expect(checkInReasonLabel(ru, 'hungry'), 'Голод');
    expect(checkInReasonLabel(ru, 'Голод'), 'Голод');
    expect(checkInReasonLabel(ru, 'scheduled'), 'Время по расписанию');
    expect(checkInReasonLabel(ru, 'bored'), 'Скука');
    expect(checkInReasonLabel(ru, 'stress'), 'Стресс');
    expect(checkInReasonLabel(ru, 'tired'), 'Усталость');
    expect(checkInReasonLabel(ru, 'company'), 'Компания');
    expect(checkInReasonLabel(ru, 'tasty'), 'Вкусно выглядит');
    expect(checkInReasonLabel(en, 'hungry'), 'Hunger');
    expect(checkInReasonLabel(en, 'Голод'), 'Hunger');
    expect(checkInReasonLabel(en, 'scheduled'), 'Scheduled mealtime');
    expect(checkInReasonLabel(en, 'bored'), 'Boredom');
    expect(checkInReasonLabel(en, 'stress'), 'Stress');
    expect(checkInReasonLabel(en, 'tired'), 'Tiredness');
    expect(checkInReasonLabel(en, 'company'), 'Company');
    expect(checkInReasonLabel(en, 'tasty'), 'Looks tasty');
    expect(checkInReasonLabel(en, 'Свободная причина'), 'Свободная причина');
  });

  test('emotional share treats ids and legacy labels alike', () {
    final items = [
      CheckIn(DateTime(2026, 1, 19), 7, 'hungry'),
      CheckIn(DateTime(2026, 1, 19), 7, 'Голод'),
      CheckIn(DateTime(2026, 1, 18), 6, 'bored'),
      CheckIn(DateTime(2026, 1, 18), 5, 'Скука'),
      CheckIn(DateTime(2026, 1, 18), 5, 'scheduled'),
      CheckIn(DateTime(2026, 1, 18), 5, 'Время по расписанию'),
    ];
    expect(emotionalShare(items, now: now), closeTo(1 / 3, 1e-9));
  });

  test('json roundtrip keeps the reason id', () {
    final c = CheckIn(DateTime(2026, 1, 1, 12), 4, 'stress');
    final r = CheckIn.fromJson(c.toJson());
    expect(r.reason, 'stress');
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/lazy/hunger_checkin.dart';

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
}

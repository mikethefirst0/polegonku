import 'package:opennutritracker/features/lazy/lazy_store.dart';

/// Напоминание о привычке недели: включено ли и во сколько срабатывает
/// каждый день. Хранится в настройках вкладки под ключом `habitReminder`.
class HabitReminder {
  static const int defaultHour = 19;
  static const int defaultMinute = 0;

  final bool enabled;
  final int hour;
  final int minute;

  const HabitReminder({
    this.enabled = false,
    this.hour = defaultHour,
    this.minute = defaultMinute,
  });

  /// Терпимый разбор сохранённого значения: нет ключа, не тот тип или число
  /// вне диапазона — берём значение по умолчанию, чтобы битая настройка не
  /// ломала вкладку.
  factory HabitReminder.fromJson(Object? json) {
    if (json is! Map) return const HabitReminder();
    return HabitReminder(
      enabled: json['on'] == true,
      hour: storedInt(json['h'], min: 0, max: 23) ?? defaultHour,
      minute: storedInt(json['m'], min: 0, max: 59) ?? defaultMinute,
    );
  }

  Map<String, dynamic> toJson() => {'on': enabled, 'h': hour, 'm': minute};

  /// Время для подписи под переключателем: «19:00», «8:05».
  String get timeLabel => '$hour:${minute.toString().padLeft(2, '0')}';

  HabitReminder copyWith({bool? enabled, int? hour, int? minute}) =>
      HabitReminder(
        enabled: enabled ?? this.enabled,
        hour: hour ?? this.hour,
        minute: minute ?? this.minute,
      );

  @override
  bool operator ==(Object other) =>
      other is HabitReminder &&
      other.enabled == enabled &&
      other.hour == hour &&
      other.minute == minute;

  @override
  int get hashCode => Object.hash(enabled, hour, minute);
}

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_weight_log_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/profile/presentation/bloc/profile_bloc.dart';

/// Момент взвешивания и вес в килограммах.
typedef LatestWeight = ({DateTime time, double kilograms});

/// Источник последнего веса для экрана «Движение».
///
/// Отдельный интерфейс, чтобы экран не зависел от канала напрямую: в тестах
/// подставляется заглушка, а в приложении — Health Connect на Android.
abstract class WeightHealth {
  bool get isSupported;

  /// Показывает системный запрос доступа, только если его ещё нет.
  Future<bool> requestPermission();

  /// Последнее взвешивание в диапазоне `[from, to)` или null, если записей нет.
  Future<LatestWeight?> readLatestWeight({
    required DateTime from,
    required DateTime to,
  });
}

/// Реализация через нативный канал приложения.
class HealthConnectWeightHealth implements WeightHealth {
  static const _defaultChannel = MethodChannel(
    'com.opennutritracker/health_connect',
  );

  final MethodChannel _channel;

  HealthConnectWeightHealth({MethodChannel? channel})
    : _channel = channel ?? _defaultChannel;

  @override
  bool get isSupported => Platform.isAndroid;

  @override
  Future<bool> requestPermission() async {
    final granted = await _channel.invokeMethod<bool>(
      'requestWeightReadPermission',
    );
    return granted ?? false;
  }

  @override
  Future<LatestWeight?> readLatestWeight({
    required DateTime from,
    required DateTime to,
  }) async {
    final raw = await _channel.invokeMethod<Object?>('readLatestWeight', {
      'fromMillis': from.millisecondsSinceEpoch,
      'toMillis': to.millisecondsSinceEpoch,
    });
    return parseLatestWeight(raw);
  }
}

/// Нижняя и верхняя границы правдоподобного веса взрослого человека, кг.
///
/// Защищают дневник от мусора в ответе канала: нуля, отрицательного числа,
/// NaN и записей, которые никто не мог взвесить (например, граммы вместо
/// килограммов).
const minPlausibleWeightKg = 20.0;
const maxPlausibleWeightKg = 500.0;

/// Разбирает ответ канала `readLatestWeight` в момент и вес.
///
/// Ожидается map `{kilograms: число, timeMillis: целое}`, но мусор не должен
/// ронять вкладку: не-map, не-число, нецелое время, не-конечное значение и вес
/// вне правдоподобного диапазона дают null.
LatestWeight? parseLatestWeight(Object? raw) {
  if (raw is! Map) return null;
  final rawKg = raw['kilograms'];
  final rawMillis = raw['timeMillis'];
  if (rawKg is! num || !rawKg.isFinite) return null;
  if (rawMillis is! int) return null;

  final kilograms = rawKg.toDouble();
  if (kilograms < minPlausibleWeightKg || kilograms > maxPlausibleWeightKg) {
    return null;
  }

  final DateTime time;
  try {
    time = DateTime.fromMillisecondsSinceEpoch(rawMillis);
  } catch (_) {
    return null;
  }
  return (time: time, kilograms: kilograms);
}

/// Записывает импортированный вес в дневник на день замера.
///
/// Время суток отбрасывается: дневник хранит один вес в день,
/// а [AddWeightLogUsecase] сам решает, обновлять ли текущий вес профиля
/// (только для сегодняшнего замера). [ProfileBloc] обновляется, чтобы профиль
/// и главный экран увидели новый вес сразу, без перезапуска.
Future<void> saveImportedWeight(DateTime day, double kilograms) async {
  final localDay = DateTime(day.year, day.month, day.day);
  await locator<AddWeightLogUsecase>().addEntry(
    WeightLogEntity(date: localDay, weightKg: kilograms),
  );
  final user = await locator<GetUserUsecase>().getUserData();
  await locator<ProfileBloc>().updateUser(user);
  LazyData.notifyChanged();
}

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:opennutritracker/features/lazy/steps.dart';

/// Источник шагов для экрана «Движение».
///
/// Отдельный интерфейс, чтобы экран не зависел от канала напрямую: в тестах
/// подставляется заглушка, а в приложении — Health Connect на Android.
abstract class StepsHealth {
  bool get isSupported;

  /// Показывает системный запрос доступа, только если его ещё нет.
  Future<bool> requestPermission();

  Future<List<({DateTime day, int steps})>> readDailySteps({
    required DateTime from,
    required DateTime to,
  });
}

/// Реализация через нативный канал приложения.
class HealthConnectStepsHealth implements StepsHealth {
  static const _defaultChannel = MethodChannel(
    'com.opennutritracker/health_connect',
  );

  final MethodChannel _channel;

  HealthConnectStepsHealth({MethodChannel? channel})
    : _channel = channel ?? _defaultChannel;

  @override
  bool get isSupported => Platform.isAndroid;

  @override
  Future<bool> requestPermission() async {
    final granted = await _channel.invokeMethod<bool>(
      'requestStepsReadPermission',
    );
    return granted ?? false;
  }

  @override
  Future<List<({DateTime day, int steps})>> readDailySteps({
    required DateTime from,
    required DateTime to,
  }) async {
    final raw = await _channel.invokeMethod<Object?>('readDailySteps', {
      'fromMillis': from.millisecondsSinceEpoch,
      'toMillis': to.millisecondsSinceEpoch,
    });
    return parseDailySteps(raw);
  }
}

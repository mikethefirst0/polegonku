import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import 'package:image_picker/image_picker.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_weight_log_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/lazy/photo_store.dart';
import 'package:opennutritracker/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:opennutritracker/features/profile/presentation/widgets/set_weight_dialog.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Быстрые действия, общие для вкладки «Легко» и виджета на рабочем столе.

/// Адреса, по которым виджет открывает приложение.
const quickActionScheme = 'polegonku';
const quickActionPhoto = 'photo';
const quickActionWeight = 'weight';

enum QuickAction { photo, weight }

/// Разбирает адрес запуска из виджета; null — это не быстрое действие.
QuickAction? quickActionOf(Uri? uri) {
  if (uri == null || uri.scheme != quickActionScheme) return null;
  return switch (uri.host) {
    quickActionPhoto => QuickAction.photo,
    quickActionWeight => QuickAction.weight,
    _ => null,
  };
}

/// Нажатия на виджет быстрых действий на рабочем столе.
class QuickActions {
  static bool _initialChecked = false;

  /// Виджет есть только на Android; в тестах плагина нет вовсе.
  static bool get supported =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      !Platform.environment.containsKey('FLUTTER_TEST');

  /// Действие, которым приложение было запущено. Отвечает один раз за
  /// процесс: иначе пересозданный главный экран повторил бы его.
  static Future<QuickAction?> initial() async {
    if (_initialChecked) return null;
    _initialChecked = true;
    try {
      return quickActionOf(await HomeWidget.initiallyLaunchedFromHomeWidget());
    } catch (_) {
      return null;
    }
  }

  /// Нажатия, пришедшие, пока приложение уже открыто.
  static Stream<QuickAction> get clicks => HomeWidget.widgetClicked
      .map(quickActionOf)
      .where((a) => a != null)
      .cast<QuickAction>();
}

/// Открывает камеру и кладёт снимок в фотодневник.
Future<void> quickPhotoFlow(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final s = S.of(context);
  try {
    if (!await PhotoDiary.capture(ImageSource.camera)) return;
    final count = await PhotoDiary.countOn(DateTime.now());
    messenger.showSnackBar(
      SnackBar(content: Text(s.lazyQuickPhotoCount(count))),
    );
  } catch (_) {
    messenger.showSnackBar(
      SnackBar(content: Text(s.lazyQuickPhotoCameraFailed)),
    );
  }
}

/// Спрашивает вес и записывает его на сегодня.
///
/// [initialKg] и [unit] передаёт вкладка «Легко», у которой они уже есть;
/// при запуске с виджета они читаются из профиля и настроек.
Future<void> logWeightFlow(
  BuildContext context, {
  double? initialKg,
  BodyWeightUnit? unit,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final s = S.of(context);
  var initial = initialKg;
  var shownUnit = unit ?? BodyWeightUnit.kg;
  try {
    initial ??= (await locator<GetUserUsecase>().getUserData()).weightKG;
    if (unit == null) {
      shownUnit =
          (await locator<GetConfigUsecase>().getConfig()).bodyWeightUnit;
    }
  } catch (_) {
    // Профиль недоступен — диалог откроется со значением по умолчанию.
  }
  if (!context.mounted) return;
  final newKg = await showDialog<double>(
    context: context,
    builder: (_) => SetWeightDialog(initialKg: initial ?? 70, unit: shownUnit),
  );
  if (newKg == null) return;
  try {
    final now = DateTime.now();
    await locator<AddWeightLogUsecase>().addEntry(
      WeightLogEntity(
        date: DateTime(now.year, now.month, now.day),
        weightKg: newKg,
      ),
    );
    // Через ProfileBloc, чтобы главный экран и профиль обновились сразу.
    final user = await locator<GetUserUsecase>().getUserData();
    await locator<ProfileBloc>().updateUser(user);
    messenger.showSnackBar(
      SnackBar(content: Text(s.lazyMovementWeightSavedToast)),
    );
  } catch (_) {
    messenger.showSnackBar(
      SnackBar(content: Text(s.lazyMovementWeightSaveFailedToast)),
    );
  }
  LazyData.notifyChanged();
}

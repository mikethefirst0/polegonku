import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/utils/backup/scheduled_backup_service.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:workmanager/workmanager.dart';

final _log = Logger('BackupTaskRunner');

/// Background entry point invoked by WorkManager in a headless isolate.
@pragma('vm:entry-point')
void backupCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      await initLocator(background: true);
      await locator<ScheduledBackupService>().runScheduled();
      return true;
    } catch (error) {
      _log.warning(
        'Scheduled backup task could not start (${error.runtimeType})',
      );
      return false;
    }
  });
}

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/backup/backup_destination.dart';
import 'package:opennutritracker/core/utils/backup/backup_schedule.dart';
import 'package:opennutritracker/features/settings/presentation/widgets/scheduled_backup_screen.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// What the «Легко» tab card says about the scheduled backup.
enum BackupCardState { off, pending, failed, ok }

/// Presentation model of the scheduled backup card on the «Легко» tab.
class BackupCardModel {
  final BackupCardState state;
  final BackupFailureCode? failure;
  final DateTime? lastSuccessAt;

  const BackupCardModel(this.state, {this.failure, this.lastSuccessAt});

  /// Returns null when the tab has nothing to say about backups: the schedule
  /// is unreadable, the user has no data worth protecting yet, or they turned
  /// backups off after having set them up once.
  static BackupCardModel? fromSchedule(
    BackupSchedule? schedule, {
    required bool hasData,
  }) {
    if (schedule == null) return null;
    if (!schedule.enabled) {
      if (!hasData || schedule.enabledAt != null) return null;
      return const BackupCardModel(BackupCardState.off);
    }
    final raw = schedule.lastErrorCode;
    if (raw != null) {
      return BackupCardModel(
        BackupCardState.failed,
        failure: BackupFailureCode.ofStored(raw),
      );
    }
    final last = schedule.lastSuccessAt;
    if (last == null) return const BackupCardModel(BackupCardState.pending);
    return BackupCardModel(BackupCardState.ok, lastSuccessAt: last);
  }
}

/// Status of the weekly backup on the «Легко» tab, with one tap target that
/// opens the backup settings screen.
class BackupStatusCard extends StatelessWidget {
  final BackupCardModel model;
  final VoidCallback onOpen;

  const BackupStatusCard({
    super.key,
    required this.model,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final failed = model.state == BackupCardState.failed;
    final icon = switch (model.state) {
      BackupCardState.off => Icons.backup_outlined,
      BackupCardState.pending => Icons.schedule_send_outlined,
      BackupCardState.failed => Icons.error_outline_rounded,
      BackupCardState.ok => Icons.cloud_done_outlined,
    };
    final subtitle = switch (model.state) {
      BackupCardState.off => s.lazyBackupOffHint,
      BackupCardState.pending => s.scheduledBackupNoCopiesYet,
      BackupCardState.failed => scheduledBackupErrorText(s, model.failure),
      BackupCardState.ok => s.scheduledBackupLastCopy(
        MaterialLocalizations.of(
          context,
        ).formatCompactDate(model.lastSuccessAt!.toLocal()),
      ),
    };
    return Semantics(
      identifier: 'lazy-backup-status',
      child: AppCard(
        onTap: onOpen,
        padding: const EdgeInsets.all(Dimens.spacing16),
        child: Row(
          children: [
            Icon(icon, color: failed ? scheme.error : scheme.primary),
            const SizedBox(width: Dimens.spacing12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.scheduledBackupTitle, style: t.titleMedium),
                  const SizedBox(height: Dimens.spacing4),
                  Text(
                    subtitle,
                    style: failed
                        ? t.bodySmall?.copyWith(color: scheme.error)
                        : t.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: Dimens.spacing8),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
    );
  }
}

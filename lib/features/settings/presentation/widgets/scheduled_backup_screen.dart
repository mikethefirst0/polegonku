import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/backup/backup_destination.dart';
import 'package:opennutritracker/core/utils/backup/backup_schedule.dart';
import 'package:opennutritracker/core/utils/backup/backup_schedule_store.dart';
import 'package:opennutritracker/core/utils/backup/scheduled_backup_controller.dart';
import 'package:opennutritracker/core/utils/backup/scheduled_backup_service.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Settings screen for the weekly scheduled backup.
class ScheduledBackupScreen extends StatefulWidget {
  const ScheduledBackupScreen({super.key, this.controller});

  /// Injectable controller for widget tests.
  final ScheduledBackupController? controller;

  @override
  State<ScheduledBackupScreen> createState() => _ScheduledBackupScreenState();
}

class _ScheduledBackupScreenState extends State<ScheduledBackupScreen> {
  late final ScheduledBackupController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller =
        widget.controller ??
        ScheduledBackupController(
          service: locator<ScheduledBackupService>(),
          store: locator<BackupScheduleStore>(),
          destination: locator<BackupDestination>(),
        );
    _controller.addListener(_onControllerChanged);
    _controller.load();
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).brightness == Brightness.dark
        ? AppPalette.dark
        : AppPalette.light;
    final l10n = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.scheduledBackupTitle)),
      body: SafeArea(
        child: _controller.loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(Dimens.spacing16),
                children: [
                  if (_controller.schedule.enabled)
                    _buildEnabled(context, palette, l10n)
                  else
                    _buildDisabled(context, palette, l10n),
                  const SizedBox(height: Dimens.spacing16),
                  _buildUnencryptedWarning(context, palette, l10n),
                  const SizedBox(height: Dimens.spacing16),
                  Text(
                    l10n.scheduledBackupSystemDelayNote,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: palette.textMuted),
                  ),
                  const SizedBox(height: Dimens.spacing8),
                  Text(
                    l10n.scheduledBackupExistingCopiesNote,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: palette.textMuted),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildDisabled(BuildContext context, AppPalette palette, S l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          padding: const EdgeInsets.all(Dimens.spacing16),
          child: Text(
            l10n.scheduledBackupDisabledDescription,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
        if (_controller.errorCode != null) ...[
          const SizedBox(height: Dimens.spacing12),
          _buildErrorCard(context, palette, l10n),
        ],
        const SizedBox(height: Dimens.spacing16),
        _semanticsButton(
          identifier: 'scheduled-backup-enable',
          child: FilledButton.icon(
            onPressed: _controller.busy ? null : _controller.pickAndEnable,
            icon: const Icon(Icons.folder_open_rounded),
            label: Text(l10n.scheduledBackupChooseFolderEnable),
          ),
        ),
      ],
    );
  }

  Widget _buildEnabled(BuildContext context, AppPalette palette, S l10n) {
    final schedule = _controller.schedule;
    final text = Theme.of(context).textTheme;
    final folderLabel = (schedule.destinationLabel ?? '').trim().isEmpty
        ? l10n.scheduledBackupFolderUnknown
        : schedule.destinationLabel!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_controller.busy && !_controller.savingCopy) ...[
          const LinearProgressIndicator(),
          const SizedBox(height: Dimens.spacing12),
        ],
        Semantics(
          identifier: 'scheduled-backup-folder',
          child: AppCard(
            padding: const EdgeInsets.all(Dimens.spacing16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.folder_rounded,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: Dimens.spacing12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.scheduledBackupFolderLabel,
                        style: text.labelLarge?.copyWith(
                          color: palette.textMuted,
                        ),
                      ),
                      const SizedBox(height: Dimens.spacing4),
                      Text(
                        folderLabel,
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: Dimens.spacing4),
                      Text(
                        l10n.scheduledBackupEnabledLabel,
                        style: text.bodySmall?.copyWith(
                          color: palette.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Dimens.spacing12),
        _buildStatusCard(context, palette, l10n, schedule),
        if (_controller.errorCode != null) ...[
          const SizedBox(height: Dimens.spacing12),
          _buildErrorCard(context, palette, l10n),
        ],
        const SizedBox(height: Dimens.spacing16),
        Wrap(
          spacing: Dimens.spacing12,
          runSpacing: Dimens.spacing12,
          children: [
            if (!_controller.folderUnavailable)
              _semanticsButton(
                identifier: 'scheduled-backup-change-folder',
                child: OutlinedButton.icon(
                  onPressed: _controller.busy
                      ? null
                      : _controller.pickAndEnable,
                  icon: const Icon(Icons.drive_file_move_rounded),
                  label: Text(l10n.scheduledBackupChangeFolder),
                ),
              ),
            _semanticsButton(
              identifier: 'scheduled-backup-run-now',
              child: FilledButton.icon(
                onPressed: _controller.busy || _controller.folderUnavailable
                    ? null
                    : _controller.runNow,
                icon: const Icon(Icons.backup_rounded),
                label: Text(l10n.scheduledBackupRunNow),
              ),
            ),
            _semanticsButton(
              identifier: 'scheduled-backup-disable',
              child: OutlinedButton.icon(
                onPressed: _controller.busy ? null : _controller.disable,
                icon: const Icon(Icons.pause_circle_outline_rounded),
                label: Text(l10n.scheduledBackupDisable),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStatusCard(
    BuildContext context,
    AppPalette palette,
    S l10n,
    BackupSchedule schedule,
  ) {
    final text = Theme.of(context).textTheme;
    final lastSuccess = schedule.lastSuccessAt;
    final nextDue = nextBackupDueAt(schedule);
    final errorCode = _controller.errorCode;
    final showSuccess =
        !_controller.savingCopy && errorCode == null && lastSuccess != null;
    return Semantics(
      identifier: 'scheduled-backup-status',
      child: AppCard(
        padding: const EdgeInsets.all(Dimens.spacing16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_controller.savingCopy)
              Row(
                children: [
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: Dimens.spacing12),
                  Expanded(
                    child: Text(
                      l10n.scheduledBackupSaving,
                      style: text.titleSmall,
                    ),
                  ),
                ],
              )
            else if (showSuccess)
              Text(
                l10n.scheduledBackupSaved,
                style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              )
            else if (lastSuccess == null && errorCode == null)
              Text(l10n.scheduledBackupNoCopiesYet, style: text.titleSmall),
            if (lastSuccess != null) ...[
              if (_controller.savingCopy || showSuccess || errorCode != null)
                const SizedBox(height: Dimens.spacing4),
              Text(
                l10n.scheduledBackupLastCopy(
                  _formatDateTime(context, lastSuccess),
                ),
                style: text.bodyMedium,
              ),
              if (schedule.lastSizeBytes > 0)
                Padding(
                  padding: const EdgeInsets.only(top: Dimens.spacing4),
                  child: Text(
                    l10n.scheduledBackupSize(
                      _formatBytes(schedule.lastSizeBytes),
                    ),
                    style: text.bodySmall?.copyWith(color: palette.textMuted),
                  ),
                ),
            ],
            if (schedule.enabled && nextDue != null)
              Padding(
                padding: const EdgeInsets.only(top: Dimens.spacing4),
                child: Text(
                  l10n.scheduledBackupNextCopy(
                    _formatDateTime(context, nextDue),
                  ),
                  style: text.bodySmall?.copyWith(color: palette.textMuted),
                ),
              ),
            if (!_controller.savingCopy &&
                errorCode == null &&
                schedule.lastOmittedPhotos > 0)
              Padding(
                padding: const EdgeInsets.only(top: Dimens.spacing8),
                child: Text(
                  l10n.scheduledBackupOmittedPhotos(schedule.lastOmittedPhotos),
                  style: text.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorCard(BuildContext context, AppPalette palette, S l10n) {
    final code = _controller.errorCode;
    final message = _errorMessage(l10n, code);
    final unavailable = _controller.folderUnavailable;
    final scheduleFailed = code == BackupFailureCode.scheduleFailed;
    return Semantics(
      identifier: 'scheduled-backup-error',
      child: AppCard(
        padding: const EdgeInsets.all(Dimens.spacing16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(width: Dimens.spacing12),
                Expanded(
                  child: Text(
                    message,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
            if (_controller.schedule.enabled && !scheduleFailed) ...[
              const SizedBox(height: Dimens.spacing12),
              _semanticsButton(
                identifier: unavailable
                    ? 'scheduled-backup-change-folder'
                    : 'scheduled-backup-retry',
                child: FilledButton.tonalIcon(
                  onPressed: _controller.busy
                      ? null
                      : unavailable
                      ? _controller.pickAndEnable
                      : _controller.runNow,
                  icon: Icon(
                    unavailable
                        ? Icons.folder_open_rounded
                        : Icons.refresh_rounded,
                  ),
                  label: Text(
                    unavailable
                        ? l10n.scheduledBackupChooseFolderAgain
                        : l10n.scheduledBackupRetry,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildUnencryptedWarning(
    BuildContext context,
    AppPalette palette,
    S l10n,
  ) {
    return AppCard(
      color: palette.surfaceMuted,
      padding: const EdgeInsets.all(Dimens.spacing16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, color: palette.textStrong),
          const SizedBox(width: Dimens.spacing12),
          Expanded(
            child: Text(
              l10n.scheduledBackupUnencryptedWarning,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }

  Widget _semanticsButton({required String identifier, required Widget child}) {
    return Semantics(identifier: identifier, button: true, child: child);
  }

  String _errorMessage(S l10n, BackupFailureCode? code) =>
      scheduledBackupErrorText(l10n, code);

  String _formatDateTime(BuildContext context, DateTime date) {
    final local = date.toLocal();
    final material = MaterialLocalizations.of(context);
    final time = material.formatTimeOfDay(
      TimeOfDay.fromDateTime(local),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return '${material.formatFullDate(local)}, $time';
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.round()} KB';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(1)} MB';
  }
}

/// The user-facing message for a scheduled backup failure. Shared by the
/// settings screen and the «Легко» tab card.
String scheduledBackupErrorText(S l10n, BackupFailureCode? code) {
  switch (code) {
    case BackupFailureCode.permissionLost:
      return l10n.scheduledBackupErrorPermissionLost;
    case BackupFailureCode.folderMissing:
      return l10n.scheduledBackupErrorFolderMissing;
    case BackupFailureCode.storageFull:
      return l10n.scheduledBackupErrorStorageFull;
    case BackupFailureCode.scheduleFailed:
      return l10n.scheduledBackupErrorScheduleFailed;
    case BackupFailureCode.writeFailed:
    case BackupFailureCode.archiveFailed:
    case BackupFailureCode.noProfile:
    case null:
      return l10n.scheduledBackupErrorGeneric;
  }
}

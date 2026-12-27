/// Immutable state of the weekly scheduled backup.
class BackupSchedule {
  const BackupSchedule({
    this.enabled = false,
    this.enabledAt,
    this.destinationKind,
    this.destinationId,
    this.destinationLabel,
    this.lastAttemptAt,
    this.lastSuccessAt,
    this.lastErrorCode,
    this.lastIncludedPhotos = 0,
    this.lastOmittedPhotos = 0,
    this.lastSizeBytes = 0,
  });

  static const int stateVersion = 1;
  static const Duration interval = Duration(days: 7);
  static const Duration retryCooldown = Duration(hours: 24);
  static const int retentionCount = 4;
  static const String filePrefix = 'easedown-backup-';
  static const String fileSuffix = '.zip';

  static const _unset = Object();

  final bool enabled;
  final DateTime? enabledAt;
  final String? destinationKind;
  final String? destinationId;
  final String? destinationLabel;
  final DateTime? lastAttemptAt;
  final DateTime? lastSuccessAt;
  final String? lastErrorCode;
  final int lastIncludedPhotos;
  final int lastOmittedPhotos;
  final int lastSizeBytes;

  bool get hasDestination =>
      destinationKind != null &&
      destinationKind!.isNotEmpty &&
      destinationId != null &&
      destinationId!.isNotEmpty;

  BackupSchedule copyWith({
    bool? enabled,
    Object? enabledAt = _unset,
    Object? destinationKind = _unset,
    Object? destinationId = _unset,
    Object? destinationLabel = _unset,
    Object? lastAttemptAt = _unset,
    Object? lastSuccessAt = _unset,
    Object? lastErrorCode = _unset,
    int? lastIncludedPhotos,
    int? lastOmittedPhotos,
    int? lastSizeBytes,
  }) {
    return BackupSchedule(
      enabled: enabled ?? this.enabled,
      enabledAt: enabledAt == _unset ? this.enabledAt : enabledAt as DateTime?,
      destinationKind: destinationKind == _unset
          ? this.destinationKind
          : destinationKind as String?,
      destinationId: destinationId == _unset
          ? this.destinationId
          : destinationId as String?,
      destinationLabel: destinationLabel == _unset
          ? this.destinationLabel
          : destinationLabel as String?,
      lastAttemptAt: lastAttemptAt == _unset
          ? this.lastAttemptAt
          : lastAttemptAt as DateTime?,
      lastSuccessAt: lastSuccessAt == _unset
          ? this.lastSuccessAt
          : lastSuccessAt as DateTime?,
      lastErrorCode: lastErrorCode == _unset
          ? this.lastErrorCode
          : lastErrorCode as String?,
      lastIncludedPhotos: lastIncludedPhotos ?? this.lastIncludedPhotos,
      lastOmittedPhotos: lastOmittedPhotos ?? this.lastOmittedPhotos,
      lastSizeBytes: lastSizeBytes ?? this.lastSizeBytes,
    );
  }

  Map<String, Object?> toJson() => {
    'version': stateVersion,
    'enabled': enabled,
    'enabledAt': enabledAt?.toUtc().toIso8601String(),
    'destinationKind': destinationKind,
    'destinationId': destinationId,
    'destinationLabel': destinationLabel,
    'lastAttemptAt': lastAttemptAt?.toUtc().toIso8601String(),
    'lastSuccessAt': lastSuccessAt?.toUtc().toIso8601String(),
    'lastErrorCode': lastErrorCode,
    'lastIncludedPhotos': lastIncludedPhotos,
    'lastOmittedPhotos': lastOmittedPhotos,
    'lastSizeBytes': lastSizeBytes,
  };

  factory BackupSchedule.fromJson(Map<String, dynamic> json) {
    if (json['version'] != stateVersion) {
      throw const FormatException('Unsupported scheduled backup state');
    }
    DateTime? date(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is! String) {
        throw FormatException('Invalid $key');
      }
      final parsed = DateTime.tryParse(value);
      if (parsed == null) throw FormatException('Invalid $key');
      return parsed.toUtc();
    }

    String? text(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is! String) throw FormatException('Invalid $key');
      return value;
    }

    int integer(String key) {
      final value = json[key];
      if (value == null) return 0;
      if (value is! int || value < 0) throw FormatException('Invalid $key');
      return value;
    }

    final enabled = json['enabled'];
    if (enabled is! bool) throw const FormatException('Invalid enabled');
    return BackupSchedule(
      enabled: enabled,
      enabledAt: date('enabledAt'),
      destinationKind: text('destinationKind'),
      destinationId: text('destinationId'),
      destinationLabel: text('destinationLabel'),
      lastAttemptAt: date('lastAttemptAt'),
      lastSuccessAt: date('lastSuccessAt'),
      lastErrorCode: text('lastErrorCode'),
      lastIncludedPhotos: integer('lastIncludedPhotos'),
      lastOmittedPhotos: integer('lastOmittedPhotos'),
      lastSizeBytes: integer('lastSizeBytes'),
    );
  }
}

/// The earliest moment the next scheduled backup may run, in UTC.
///
/// Returns `null` when the schedule is disabled or has no folder selected.
DateTime? nextBackupDueAt(BackupSchedule schedule) {
  if (!schedule.enabled || !schedule.hasDestination) return null;
  final baseline = schedule.lastSuccessAt ?? schedule.enabledAt;
  if (baseline == null) return null;
  final scheduled = baseline.toUtc().add(BackupSchedule.interval);
  final attempt = schedule.lastAttemptAt;
  if (schedule.lastErrorCode == null || attempt == null) {
    return scheduled;
  }
  final retry = attempt.toUtc().add(BackupSchedule.retryCooldown);
  return retry.isAfter(scheduled) ? retry : scheduled;
}

/// Whether a scheduled run is due at [now].
bool isBackupDue(BackupSchedule schedule, DateTime now) {
  final due = nextBackupDueAt(schedule);
  if (due == null) return false;
  return !now.toUtc().isBefore(due);
}

/// Returns the oldest application-owned archive names that exceed retention.
///
/// Only files named `easedown-backup-*.zip` are considered; foreign files and
/// directories are never returned.
List<String> nextRetentionDeletes(
  Iterable<String> names, {
  int keep = BackupSchedule.retentionCount,
}) {
  final own = names.where((name) {
    if (!name.startsWith(BackupSchedule.filePrefix) ||
        !name.endsWith(BackupSchedule.fileSuffix)) {
      return false;
    }
    final middle = name.substring(
      BackupSchedule.filePrefix.length,
      name.length - BackupSchedule.fileSuffix.length,
    );
    return RegExp(r'^\d{4}-\d{2}-\d{2}-\d{6}(?:-\d+)?$').hasMatch(middle);
  }).toList()..sort((a, b) => b.compareTo(a));
  if (own.length <= keep) return const [];
  return own.sublist(keep);
}

/// Builds `easedown-backup-YYYY-MM-DD-HHmmss.zip` in local time.
///
/// When the same second is already present, adds `-2`, `-3`, ... before the
/// extension so an existing backup is never overwritten.
String backupArchiveFileName(DateTime localNow, Iterable<String> existing) {
  final local = localNow.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  final base =
      '${BackupSchedule.filePrefix}${local.year.toString().padLeft(4, '0')}-'
      '${two(local.month)}-${two(local.day)}-'
      '${two(local.hour)}${two(local.minute)}${two(local.second)}';
  final occupied = existing.toSet();
  var candidate = '$base${BackupSchedule.fileSuffix}';
  var suffix = 2;
  while (occupied.contains(candidate)) {
    candidate = '$base-$suffix${BackupSchedule.fileSuffix}';
    suffix++;
  }
  return candidate;
}

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:masarify/core/utils/date_period_calculator.dart';
import 'package:masarify/data/models/app_settings.dart';
import 'package:masarify/data/models/family_models.dart';

/// Scheduling, change-detection, and retention policy helpers for automatic
/// cloud backups stored in Firestore (`/user_backups/{uid}/snapshots`).
class AutoBackupCoordinator {
  AutoBackupCoordinator._();

  static const String autoBackupLabelPrefix = 'نسخة تلقائية';
  static const int maxRetainedAutoBackups = 5;

  /// Returns `true` when an automatic backup is enabled and its configured
  /// interval has elapsed since [lastBackupAt].
  static bool isDue({
    required bool enabled,
    required AutoBackupFrequency frequency,
    required DateTime? lastBackupAt,
    required DateTime now,
  }) {
    if (!enabled) return false;
    if (lastBackupAt == null) return true;
    final elapsed = now.difference(lastBackupAt);
    return elapsed >= frequency.interval;
  }

  /// Computes a deterministic SHA-256 hash of [backupJson] after removing the
  /// volatile `exportedAt` timestamp so unchanged local data is not re-uploaded.
  static String computeContentHash(String backupJson) {
    try {
      final decoded = jsonDecode(backupJson);
      final normalized = _canonicalizeWithoutTimestamp(decoded);
      final encoded = jsonEncode(normalized);
      return sha256.convert(utf8.encode(encoded)).toString();
    } catch (_) {
      return sha256.convert(utf8.encode(backupJson)).toString();
    }
  }

  static dynamic _canonicalizeWithoutTimestamp(dynamic value) {
    if (value is Map) {
      final keys = value.keys
          .map((k) => k.toString())
          .where((k) => k != 'exportedAt')
          .toList()
        ..sort();
      return <String, dynamic>{
        for (final k in keys) k: _canonicalizeWithoutTimestamp(value[k]),
      };
    }
    if (value is List) {
      return value.map(_canonicalizeWithoutTimestamp).toList();
    }
    return value;
  }

  /// Builds a concise Arabic snapshot label guaranteed under Firestore's 120-char limit.
  static String buildAutoBackupLabel(DateTime now) {
    return '$autoBackupLabelPrefix · ${DatePeriodCalculator.formatShortDate(now)}';
  }

  /// Returns snapshot IDs of old automatic backups beyond the newest [keepCount].
  /// Manual backups are never included in the returned list.
  static List<String> snapshotIdsToPrune(
    List<CloudBackupSnapshot> backups, {
    int keepCount = maxRetainedAutoBackups,
  }) {
    final autoBackups = backups
        .where((b) => b.label.startsWith(autoBackupLabelPrefix))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    if (autoBackups.length <= keepCount) return const <String>[];
    return autoBackups.skip(keepCount).map((b) => b.id).toList();
  }
}

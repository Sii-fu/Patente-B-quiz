import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';

/// The access states an account can be in, derived from `is_verified` and
/// `verified_until`:
///
/// * [pending]  — never approved (`is_verified == false`, no `verified_until`)
/// * [active]   — approved and inside the paid period (or lifetime)
/// * [expired]  — approved but the paid period has passed
/// * [revoked]  — approval withdrawn by an admin (`verified_until` survives)
enum UserAccessStatus { pending, active, expired, revoked }

/// Access ending within this many days is flagged so renewals can be chased.
const int kAccessExpiringSoonDays = 14;

/// Whole calendar days from today until [date]; negative once it is past.
int daysUntil(DateTime date) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(date.year, date.month, date.day);
  return target.difference(today).inDays;
}

DateTime? _date(dynamic raw) =>
    raw == null ? null : DateTime.tryParse(raw.toString())?.toLocal();

int _int(dynamic raw, [int fallback = 0]) =>
    raw is num ? raw.toInt() : int.tryParse('${raw ?? ''}') ?? fallback;

/// The phone an account is locked to.
class StudentDevice {
  final String? name;
  final String? platform;
  final DateTime? boundAt;
  final DateTime? lastSeenAt;
  final int blockedAttempts;
  final DateTime? lastBlockedAt;
  final String? lastBlockedDevice;

  const StudentDevice({
    this.name,
    this.platform,
    this.boundAt,
    this.lastSeenAt,
    this.blockedAttempts = 0,
    this.lastBlockedAt,
    this.lastBlockedDevice,
  });

  factory StudentDevice.fromJson(Map<String, dynamic> json) => StudentDevice(
    name: json['device_name'] as String?,
    platform: json['platform'] as String?,
    boundAt: _date(json['bound_at']),
    lastSeenAt: _date(json['last_seen_at']),
    blockedAttempts: _int(json['blocked_attempts']),
    lastBlockedAt: _date(json['last_blocked_at']),
    lastBlockedDevice: json['last_blocked_device'] as String?,
  );
}

/// A row of the admin user list: the profile plus its linked phone.
class StudentRecord {
  final String id;
  final String name;
  final String phone;
  final String? email;
  final bool isAdmin;
  final bool isVerified;
  final DateTime? verifiedUntil;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? lastStudyDate;
  final String licenseType;
  final int xp;
  final int level;
  final int dailyStreak;
  final int totalQuizzes;
  final double averageScore;
  final StudentDevice? device;

  const StudentRecord({
    required this.id,
    required this.name,
    required this.phone,
    this.email,
    this.isAdmin = false,
    this.isVerified = false,
    this.verifiedUntil,
    this.createdAt,
    this.updatedAt,
    this.lastStudyDate,
    this.licenseType = 'B',
    this.xp = 0,
    this.level = 1,
    this.dailyStreak = 0,
    this.totalQuizzes = 0,
    this.averageScore = 0,
    this.device,
  });

  factory StudentRecord.fromJson(
    Map<String, dynamic> json, {
    Map<String, dynamic>? device,
  }) {
    // Sign-up stores the phone number in `username`.
    final phone = (json['phone'] ?? json['username'] ?? '').toString().trim();
    final email = (json['email'] ?? '').toString().trim();
    return StudentRecord(
      id: json['id'].toString(),
      name: (json['full_name'] ?? '').toString().trim(),
      phone: phone,
      email: email.isEmpty ? null : email,
      isAdmin: (json['role'] ?? 'user').toString().toLowerCase() == 'admin',
      isVerified: json['is_verified'] == true,
      verifiedUntil: _date(json['verified_until']),
      createdAt: _date(json['created_at']),
      updatedAt: _date(json['updated_at']),
      lastStudyDate: _date(json['last_study_date']),
      licenseType: (json['license_type'] ?? 'B').toString(),
      xp: _int(json['xp']),
      level: _int(json['current_level'], 1),
      dailyStreak: _int(json['daily_streak']),
      totalQuizzes: _int(json['total_quizzes_taken']),
      averageScore: (json['average_score'] as num?)?.toDouble() ?? 0,
      device: device == null ? null : StudentDevice.fromJson(device),
    );
  }

  String displayName(AppLocalizations l10n) =>
      name.isEmpty ? l10n.adminUnknownUser : name;

  String get initials {
    final parts = name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '?';
    final first = parts.first.characters.first;
    final last = parts.length > 1 ? parts.last.characters.first : '';
    return (first + last).toUpperCase();
  }

  UserAccessStatus get status {
    if (!isVerified) {
      return verifiedUntil == null
          ? UserAccessStatus.pending
          : UserAccessStatus.revoked;
    }
    if (verifiedUntil == null) return UserAccessStatus.active; // lifetime
    return verifiedUntil!.isAfter(DateTime.now())
        ? UserAccessStatus.active
        : UserAccessStatus.expired;
  }

  bool get isLifetime => isVerified && verifiedUntil == null;

  bool get isExpiringSoon =>
      status == UserAccessStatus.active &&
      verifiedUntil != null &&
      daysUntil(verifiedUntil!) <= kAccessExpiringSoonDays;

  /// Someone tried to use this account on a second phone.
  bool get hasSharingAttempts => (device?.blockedAttempts ?? 0) > 0;
}

/// Colour for a status, tuned per brightness so it keeps contrast on dark
/// surfaces too.
Color accessStatusColor(
  BuildContext context,
  UserAccessStatus status, {
  bool expiringSoon = false,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  switch (status) {
    case UserAccessStatus.pending:
      return isDark ? Colors.orange.shade300 : Colors.orange.shade900;
    case UserAccessStatus.active:
      if (expiringSoon) {
        return isDark ? Colors.amber.shade300 : Colors.brown.shade600;
      }
      return isDark ? Colors.green.shade300 : Colors.green.shade800;
    case UserAccessStatus.expired:
      return isDark ? Colors.red.shade300 : Colors.red.shade800;
    case UserAccessStatus.revoked:
      return isDark ? Colors.blueGrey.shade200 : Colors.blueGrey.shade700;
  }
}

IconData accessStatusIcon(UserAccessStatus status, {bool expiringSoon = false}) {
  switch (status) {
    case UserAccessStatus.pending:
      return Icons.hourglass_top_rounded;
    case UserAccessStatus.active:
      return expiringSoon ? Icons.schedule_rounded : Icons.verified_rounded;
    case UserAccessStatus.expired:
      return Icons.event_busy_rounded;
    case UserAccessStatus.revoked:
      return Icons.block_rounded;
  }
}

String accessStatusLabel(UserAccessStatus status, AppLocalizations l10n) {
  switch (status) {
    case UserAccessStatus.pending:
      return l10n.adminPending;
    case UserAccessStatus.active:
      return l10n.adminVerified;
    case UserAccessStatus.expired:
      return l10n.adminAccessExpired;
    case UserAccessStatus.revoked:
      return l10n.adminFilterRevoked;
  }
}

/// One short line describing where the student stands, e.g.
/// "Expires in 5 days", "Expired 3 days ago", "Joined 2 days ago".
String accessSummary(StudentRecord s, AppLocalizations l10n) {
  switch (s.status) {
    case UserAccessStatus.pending:
      final joined = s.createdAt;
      if (joined == null) return l10n.adminPending;
      final days = -daysUntil(joined);
      return days <= 0 ? l10n.adminJoinedToday : l10n.adminJoinedDaysAgo(days);
    case UserAccessStatus.active:
      if (s.verifiedUntil == null) return l10n.adminAccessLifetime;
      final days = daysUntil(s.verifiedUntil!);
      if (days <= 0) return l10n.adminExpiresToday;
      return s.isExpiringSoon
          ? l10n.adminExpiresInDays(days)
          : l10n.adminDaysLeft(days);
    case UserAccessStatus.expired:
      final days = -daysUntil(s.verifiedUntil!);
      return days <= 0 ? l10n.adminAccessExpired : l10n.adminExpiredDaysAgo(days);
    case UserAccessStatus.revoked:
      return l10n.adminAccessRevoked;
  }
}

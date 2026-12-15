import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../l10n/app_localizations.dart';
import '../../../utils/date_format_helper.dart';
import '../services/admin_repository.dart';
import 'student_actions.dart';
import 'student_record.dart';

/// Admin: one student. Contact, access period, linked phone and progress,
/// with every action that changes them.
///
/// Pops `true` when something changed so the list reloads.
class UserDetailScreen extends StatefulWidget {
  const UserDetailScreen({super.key, required this.student});

  final StudentRecord student;

  @override
  State<UserDetailScreen> createState() => _UserDetailScreenState();
}

class _UserDetailScreenState extends State<UserDetailScreen> {
  final AdminRepository _repository = AdminRepository();
  late final StudentActions _actions = StudentActions(_repository);
  late StudentRecord _s = widget.student;
  bool _changed = false;
  bool _busy = false;

  /// Runs an action and, if it changed anything, re-reads this student.
  Future<void> _run(Future<bool> Function() action) async {
    if (_busy) return;
    final changed = await action();
    if (!changed || !mounted) return;
    _changed = true;
    setState(() => _busy = true);
    final results = await Future.wait([
      _repository.getAllUsers(),
      _repository.getUserDevices(),
    ]);
    if (!mounted) return;
    final users = results[0] as List<Map<String, dynamic>>;
    final devices = results[1] as Map<String, Map<String, dynamic>>;
    final fresh = users.where((u) => u['id'].toString() == _s.id);
    setState(() {
      if (fresh.isNotEmpty) {
        _s = StudentRecord.fromJson(fresh.first, device: devices[_s.id]);
      }
      _busy = false;
    });
  }

  String _date(DateTime? d) =>
      d == null ? '—' : formatExpiryDate(context, d);

  String _dateTime(DateTime? d) {
    if (d == null) return AppLocalizations.of(context)!.adminNever;
    final locale = Localizations.localeOf(context).toString();
    return DateFormat('d MMM yyyy, HH:mm', locale).format(d);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_s.displayName(l10n)),
          bottom: _busy
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(2),
                  child: LinearProgressIndicator(minHeight: 2),
                )
              : null,
        ),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            _header(l10n),
            if (!_s.isAdmin) ...[
              _SectionTitle(l10n.adminAccessSection),
              _accessSection(l10n),
              _SectionTitle(l10n.adminDeviceSection),
              _deviceSection(l10n),
            ],
            _SectionTitle(l10n.adminProgressStats),
            _progressSection(l10n),
            _SectionTitle(l10n.adminAccountInfo),
            _accountSection(l10n),
          ],
        ),
      ),
    );
  }

  // ── Header: who and how to reach them ─────────────────────────────────────

  Widget _header(AppLocalizations l10n) {
    final theme = Theme.of(context);
    final color = accessStatusColor(
      context,
      _s.status,
      expiringSoon: _s.isExpiringSoon,
    );
    final isDark = theme.brightness == Brightness.dark;
    final hasPhone = _s.phone.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: color.withValues(alpha: isDark ? 0.24 : 0.14),
                child: Text(
                  _s.initials,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _s.displayName(l10n),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (hasPhone)
                      SelectableText(
                        _s.phone,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    if (_s.email != null)
                      SelectableText(
                        _s.email!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (hasPhone) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => _actions.call(context, _s.phone),
                  icon: const Icon(Icons.call_rounded),
                  label: Text(l10n.adminCall),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _actions.whatsApp(context, _s.phone),
                  icon: const Icon(Icons.chat_rounded),
                  label: Text(l10n.adminWhatsApp),
                ),
                OutlinedButton.icon(
                  onPressed: () => _actions.copy(context, _s.phone),
                  icon: const Icon(Icons.copy_rounded),
                  label: Text(l10n.adminCopy),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ── Access ────────────────────────────────────────────────────────────────

  Widget _accessSection(AppLocalizations l10n) {
    final theme = Theme.of(context);
    final status = _s.status;
    final color = accessStatusColor(
      context,
      status,
      expiringSoon: _s.isExpiringSoon,
    );
    final isDark = theme.brightness == Brightness.dark;

    final String primaryLabel;
    switch (status) {
      case UserAccessStatus.pending:
        primaryLabel = l10n.adminApprove;
      case UserAccessStatus.active:
        primaryLabel = l10n.adminExtendAccess;
      case UserAccessStatus.expired:
      case UserAccessStatus.revoked:
        primaryLabel = l10n.adminRenew;
    }

    final String? detail;
    if (status == UserAccessStatus.pending) {
      detail = l10n.adminPendingHint;
    } else if (_s.verifiedUntil == null) {
      detail = l10n.adminAccessLifetime;
    } else {
      detail = '${l10n.adminAccessUntilLabel}: ${_date(_s.verifiedUntil)}';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.16 : 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  accessStatusIcon(status, expiringSoon: _s.isExpiringSoon),
                  color: color,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        status == UserAccessStatus.pending
                            ? accessStatusLabel(status, l10n)
                            : '${accessStatusLabel(status, l10n)} · '
                                  '${accessSummary(_s, l10n)}',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: color,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        detail,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy
                ? null
                : () => _run(() => _actions.grantAccess(context, _s)),
            icon: Icon(
              status == UserAccessStatus.pending
                  ? Icons.how_to_reg_rounded
                  : Icons.event_repeat_rounded,
            ),
            label: Text(primaryLabel),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => _run(() => _actions.setExactDate(context, _s)),
            icon: const Icon(Icons.edit_calendar_rounded),
            label: Text(l10n.adminPickExactDate),
          ),
          if (_s.isVerified) ...[
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: _busy
                  ? null
                  : () => _run(() => _actions.revokeAccess(context, _s)),
              style: TextButton.styleFrom(
                foregroundColor: theme.colorScheme.error,
              ),
              icon: const Icon(Icons.block_rounded),
              label: Text(l10n.adminRevokeAccess),
            ),
          ],
        ],
      ),
    );
  }

  // ── Linked phone ──────────────────────────────────────────────────────────

  Widget _deviceSection(AppLocalizations l10n) {
    final theme = Theme.of(context);
    final device = _s.device;

    if (device == null) {
      return ListTile(
        leading: const Icon(Icons.smartphone_outlined),
        title: Text(l10n.adminDeviceNone),
        subtitle: Text(l10n.adminDeviceNoneHint),
      );
    }

    final isDark = theme.brightness == Brightness.dark;
    final error = theme.colorScheme.error;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading: Icon(
            device.platform == 'ios'
                ? Icons.phone_iphone_rounded
                : Icons.phone_android_rounded,
          ),
          title: Text(
            (device.name?.isNotEmpty ?? false) ? device.name! : '—',
            style: theme.textTheme.titleMedium,
          ),
        ),
        _InfoRow(l10n.adminDeviceLinkedSince, _dateTime(device.boundAt)),
        _InfoRow(l10n.adminDeviceLastActive, _dateTime(device.lastSeenAt)),
        if (device.blockedAttempts > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: error.withValues(alpha: isDark ? 0.18 : 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.phonelink_lock_rounded, color: error),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.adminDeviceBlocked(device.blockedAttempts),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurface,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (device.lastBlockedAt != null)
                          Text(
                            '${l10n.adminDeviceLastBlocked}: '
                            '${device.lastBlockedDevice ?? '—'} · '
                            '${_dateTime(device.lastBlockedAt)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => _run(() => _actions.resetDevice(context, _s)),
            icon: const Icon(Icons.phonelink_erase_rounded),
            label: Text(l10n.adminResetDevice),
          ),
        ),
      ],
    );
  }

  // ── Progress & account ────────────────────────────────────────────────────

  Widget _progressSection(AppLocalizations l10n) {
    return Column(
      children: [
        _InfoRow(l10n.adminXP, '${_s.xp}'),
        _InfoRow(l10n.profileLevel, '${_s.level}'),
        _InfoRow(l10n.adminTotalQuizzes, '${_s.totalQuizzes}'),
        _InfoRow(
          l10n.adminAverageScore,
          '${_s.averageScore.toStringAsFixed(1)}%',
        ),
        _InfoRow(l10n.adminDailyStreak, '${_s.dailyStreak} ${l10n.adminDays}'),
        _InfoRow(
          l10n.adminLastStudy,
          _s.lastStudyDate == null ? l10n.adminNever : _date(_s.lastStudyDate),
        ),
      ],
    );
  }

  Widget _accountSection(AppLocalizations l10n) {
    return Column(
      children: [
        _InfoRow(l10n.adminRole, _s.isAdmin ? 'Admin' : 'Student'),
        _InfoRow(l10n.adminLicenseType, _s.licenseType),
        _InfoRow(l10n.adminJoinedDate, _date(_s.createdAt)),
        _InfoRow(l10n.adminLastUpdated, _dateTime(_s.updatedAt)),
        _InfoRow(
          l10n.adminUserId,
          _s.id,
          monospace: true,
          onCopy: () => _actions.copy(context, _s.id),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 8),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Label on the left, value on the right; wraps instead of clipping.
class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value, {this.monospace = false, this.onCopy});

  final String label;
  final String value;
  final bool monospace;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 6, onCopy == null ? 16 : 4, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 5,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                fontFamily: monospace ? 'monospace' : null,
                fontSize: monospace ? 12 : null,
              ),
            ),
          ),
          if (onCopy != null)
            IconButton(
              tooltip: AppLocalizations.of(context)!.adminCopy,
              icon: const Icon(Icons.copy_rounded, size: 18),
              onPressed: onCopy,
            ),
        ],
      ),
    );
  }
}

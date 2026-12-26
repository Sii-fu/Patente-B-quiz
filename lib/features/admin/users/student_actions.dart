import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../l10n/app_localizations.dart';
import '../../../utils/date_format_helper.dart';
import '../services/admin_repository.dart';
import 'student_record.dart';

/// Admin actions shared by the student list and the student page. Each one
/// returns true when it changed the student, so the caller reloads.
class StudentActions {
  StudentActions(this.repository);

  final AdminRepository repository;

  // ── Access ────────────────────────────────────────────────────────────────

  /// Approve, extend or renew: asks for a period, then applies it.
  Future<bool> grantAccess(BuildContext context, StudentRecord s) async {
    HapticFeedback.selectionClick();
    final choice = await showModalBottomSheet<_AccessChoice>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _AccessPeriodSheet(student: s),
    );
    if (choice == null || !context.mounted) return false;

    if (choice.exactDate) return setExactDate(context, s);

    final ok = await repository.updateUserVerification(
      s.id,
      true,
      durationMonths: choice.months,
    );
    if (context.mounted) _report(context, ok);
    return ok;
  }

  /// Sets the access end to a chosen calendar day (end of that day).
  Future<bool> setExactDate(BuildContext context, StudentRecord s) async {
    final now = DateTime.now();
    final current = s.verifiedUntil;
    final initial = current != null && current.isAfter(now)
        ? current
        : addMonths(now, 1);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 5, 12, 31),
      helpText: AppLocalizations.of(context)!.adminAccessUntilLabel,
    );
    if (picked == null || !context.mounted) return false;

    final endOfDay = DateTime(picked.year, picked.month, picked.day, 23, 59, 59);
    final ok = await repository.setAccessUntil(s.id, endOfDay);
    if (context.mounted) _report(context, ok);
    return ok;
  }

  Future<bool> revokeAccess(BuildContext context, StudentRecord s) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await _confirm(
      context,
      icon: Icons.block_rounded,
      title: l10n.adminRevokeConfirmTitle,
      message: l10n.adminRevokeConfirmMessage(s.displayName(l10n)),
      action: l10n.adminRevoke,
    );
    if (!confirmed || !context.mounted) return false;

    HapticFeedback.mediumImpact();
    final ok = await repository.updateUserVerification(s.id, false);
    if (context.mounted) {
      _snack(
        context,
        ok ? l10n.adminUserUnverified : l10n.adminErrorUpdating,
        error: !ok,
      );
    }
    return ok;
  }

  // ── Device ────────────────────────────────────────────────────────────────

  Future<bool> resetDevice(BuildContext context, StudentRecord s) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await _confirm(
      context,
      icon: Icons.phonelink_erase_rounded,
      title: l10n.adminResetDeviceTitle,
      message: l10n.adminResetDeviceMessage(s.displayName(l10n)),
      action: l10n.adminResetDevice,
    );
    if (!confirmed || !context.mounted) return false;

    HapticFeedback.mediumImpact();
    final ok = await repository.resetUserDevice(s.id);
    if (context.mounted) {
      _snack(
        context,
        ok ? l10n.adminDeviceResetDone : l10n.adminDeviceResetFailed,
        error: !ok,
      );
    }
    return ok;
  }

  // ── Contact ───────────────────────────────────────────────────────────────

  Future<void> call(BuildContext context, String phone) =>
      _open(context, Uri(scheme: 'tel', path: _dialable(phone)));

  /// Opens the chat, with [text] typed in and ready for the admin to send.
  Future<void> whatsApp(BuildContext context, String phone, {String? text}) {
    final number = _dialable(phone);
    var digits = number.replaceAll('+', '');
    // WhatsApp needs the country code. Many students typed their Italian
    // mobile number without it.
    if (RegExp(r'^3\d{8,9}$').hasMatch(number)) digits = '39$digits';
    final query = text == null ? '' : '?text=${Uri.encodeComponent(text)}';
    return _open(context, Uri.parse('https://wa.me/$digits$query'));
  }

  void copy(BuildContext context, String value) {
    Clipboard.setData(ClipboardData(text: value));
    HapticFeedback.lightImpact();
    _snack(context, AppLocalizations.of(context)!.adminCopied);
  }

  /// Keeps a leading "+" and digits; "00" international prefix becomes "+".
  static String _dialable(String phone) {
    var p = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (p.startsWith('00')) p = '+${p.substring(2)}';
    return p;
  }

  Future<void> _open(BuildContext context, Uri uri) async {
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!opened && context.mounted) {
      _snack(context, AppLocalizations.of(context)!.adminCouldNotOpen, error: true);
    }
  }

  // ── Feedback ──────────────────────────────────────────────────────────────

  void _report(BuildContext context, bool ok) {
    final l10n = AppLocalizations.of(context)!;
    _snack(
      context,
      ok ? l10n.adminAccessUpdated : l10n.adminErrorUpdating,
      error: !ok,
    );
  }

  void _snack(BuildContext context, String text, {bool error = false}) {
    final scheme = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(text),
          backgroundColor: error ? scheme.error : null,
        ),
      );
  }

  Future<bool> _confirm(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String message,
    required String action,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final scheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          icon: Icon(icon, color: scheme.error),
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(l10n.profileCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: FilledButton.styleFrom(
                backgroundColor: scheme.error,
                foregroundColor: scheme.onError,
              ),
              child: Text(action),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }
}

/// What the admin picked in the access-period sheet.
class _AccessChoice {
  final int? months; // null with !exactDate = lifetime
  final bool exactDate;
  const _AccessChoice.months(this.months) : exactDate = false;
  const _AccessChoice.exactDate() : months = null, exactDate = true;
}

class _AccessPeriodSheet extends StatelessWidget {
  const _AccessPeriodSheet({required this.student});

  final StudentRecord student;

  /// Extensions count from the later of today and the current expiry, as
  /// `func_admin_verify_user` does, so renewing early never loses days.
  DateTime get _anchor {
    final now = DateTime.now();
    final until = student.verifiedUntil;
    return until != null && until.isAfter(now) ? until : now;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final until = student.verifiedUntil;
    final hasFutureExpiry = until != null && until.isAfter(DateTime.now());

    Widget option(String label, int? months) {
      final preview = months == null ? null : addMonths(_anchor, months);
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 24),
        leading: Icon(
          months == null
              ? Icons.all_inclusive_rounded
              : Icons.event_available_rounded,
        ),
        title: Text(label),
        subtitle: preview == null
            ? null
            : Text(
                '${l10n.adminNewExpiry}: ${formatExpiryDate(context, preview)}',
              ),
        onTap: () => Navigator.pop(context, _AccessChoice.months(months)),
      );
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
              child: Text(
                l10n.adminSelectCourseDuration,
                style: theme.textTheme.titleLarge,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
              child: Text(
                until == null
                    ? student.displayName(l10n)
                    : '${student.displayName(l10n)} · '
                          '${hasFutureExpiry ? l10n.adminCurrentlyExpires : l10n.adminAlreadyExpired}: '
                          '${formatExpiryDate(context, until)}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            option(l10n.adminDuration1Month, 1),
            option(l10n.adminDuration3Months, 3),
            option(l10n.adminDuration6Months, 6),
            option(l10n.adminDuration1Year, 12),
            option(l10n.adminDurationUnlimited, null),
            const Divider(indent: 24, endIndent: 24),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: const Icon(Icons.edit_calendar_rounded),
              title: Text(l10n.adminPickExactDate),
              onTap: () =>
                  Navigator.pop(context, const _AccessChoice.exactDate()),
            ),
          ],
        ),
      ),
    );
  }
}

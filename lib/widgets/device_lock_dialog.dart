import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/device_binding_service.dart';

/// Explains why the student was stopped by the one-phone rule.
Future<void> showDeviceLockDialog(
  BuildContext context,
  DeviceLockNotice notice,
  String? deviceName,
) {
  final l10n = AppLocalizations.of(context)!;
  final name = deviceName?.trim();
  final (icon, title, message) = switch (notice) {
    DeviceLockNotice.otherDevice => (
      Icons.phonelink_lock_rounded,
      l10n.deviceLockedTitle,
      name == null || name.isEmpty
          ? l10n.deviceLockedMessageGeneric
          : l10n.deviceLockedMessage(name),
    ),
    DeviceLockNotice.switchLimit => (
      Icons.phonelink_lock_rounded,
      l10n.deviceSwitchLimitTitle,
      l10n.deviceSwitchLimitMessage,
    ),
    DeviceLockNotice.reLogin => (
      Icons.lock_reset_rounded,
      l10n.deviceReloginTitle,
      l10n.deviceReloginMessage,
    ),
  };

  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      icon: Icon(icon, size: 32),
      title: Text(title),
      content: Text(message),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(l10n.deviceDialogOk),
        ),
      ],
    ),
  );
}

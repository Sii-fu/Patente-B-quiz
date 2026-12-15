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
  final isOtherDevice = notice == DeviceLockNotice.otherDevice;
  final name = deviceName?.trim();

  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      icon: Icon(
        isOtherDevice ? Icons.phonelink_lock_rounded : Icons.lock_reset_rounded,
        size: 32,
      ),
      title: Text(
        isOtherDevice ? l10n.deviceLockedTitle : l10n.deviceReloginTitle,
      ),
      content: Text(
        isOtherDevice
            ? (name == null || name.isEmpty
                  ? l10n.deviceLockedMessageGeneric
                  : l10n.deviceLockedMessage(name))
            : l10n.deviceReloginMessage,
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(l10n.deviceDialogOk),
        ),
      ],
    ),
  );
}

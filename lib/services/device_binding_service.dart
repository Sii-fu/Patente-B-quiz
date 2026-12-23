import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'secure_storage_service.dart';

/// Outcome of a device check against the server.
class DeviceCheckResult {
  /// True when this phone may use the account.
  final bool ok;

  /// Server code: bound, same_device, switched, admin, device_mismatch, not_bound,
  /// unauthenticated, or `error` when the check could not run.
  final String code;

  /// Name of the phone the account is linked to (for the lock message).
  final String? boundDeviceName;

  /// Why a mismatch was refused: in_use or switch_limit.
  final String? reason;

  const DeviceCheckResult(
    this.ok,
    this.code, {
    this.boundDeviceName,
    this.reason,
  });

  bool get isMismatch => code == 'device_mismatch';
  bool get isNotBound => code == 'not_bound';
}

/// The reason a student was signed out by the device lock, shown once on the
/// login screen.
enum DeviceLockNotice { otherDevice, switchLimit, reLogin }

/// Enforces "one account = one phone at a time".
///
/// * After a password login, [claim] links the account to this phone. It is
///   refused while another phone used the account in the last 6 hours, or
///   after 3 phone changes in 7 days (both limits live in the SQL function).
/// * On app start and resume, [verify] checks the link without ever creating
///   one, so a phone that kept an old session cannot take the account over
///   after an admin resets the device.
///
/// Network or server errors fail open (the app stays usable when the check
/// itself is broken, e.g. before the SQL migration is deployed); only an
/// explicit refusal from the server signs the student out.
class DeviceBindingService {
  DeviceBindingService._();
  static final DeviceBindingService instance = DeviceBindingService._();

  static const MethodChannel _channel = MethodChannel(
    'com.deshbanglapatente.patentebquiz/device',
  );
  static const String _fallbackIdKey = 'device_binding_id';

  /// Set when the lock signs a student out; the login screen reads it once.
  DeviceLockNotice? pendingNotice;
  String? pendingNoticeDeviceName;

  _DeviceInfo? _cached;

  /// True while a login is linking the phone; background checks wait it out
  /// so they do not see a not-yet-linked account and sign it out.
  bool claimInProgress = false;

  Future<_DeviceInfo> _deviceInfo() async {
    if (_cached != null) return _cached!;

    if (!kIsWeb && Platform.isAndroid) {
      try {
        final info = await _channel.invokeMapMethod<String, dynamic>(
          'getDeviceInfo',
        );
        final id = info?['id'] as String?;
        if (id != null && id.isNotEmpty) {
          return _cached = _DeviceInfo(
            'android:$id',
            info?['name'] as String?,
            'android',
          );
        }
      } catch (e) {
        debugPrint('Device channel failed, using stored id: $e');
      }
    }

    // iOS (Keychain survives reinstall) and any other platform: a random id
    // kept in secure storage.
    final storage = SecureStorageService.instance;
    var id = await storage.readString(_fallbackIdKey);
    if (id == null || id.isEmpty) {
      final rnd = Random.secure();
      id = List.generate(
        16,
        (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      await storage.writeString(_fallbackIdKey, id);
    }
    final platform = kIsWeb ? 'web' : Platform.operatingSystem;
    final name = !kIsWeb && Platform.isIOS ? 'iPhone / iPad' : platform;
    return _cached = _DeviceInfo('$platform:$id', name, platform);
  }

  /// Links the account to this phone right after a password login.
  Future<DeviceCheckResult> claim() async {
    claimInProgress = true;
    try {
      final device = await _deviceInfo();
      final res = await Supabase.instance.client.rpc(
        'claim_device',
        params: {
          'p_device_id': device.id,
          'p_device_name': device.name,
          'p_platform': device.platform,
        },
      );
      return _parse(res);
    } catch (e) {
      debugPrint('claim_device failed (allowing login): $e');
      return const DeviceCheckResult(true, 'error');
    } finally {
      claimInProgress = false;
    }
  }

  /// Checks that this phone is still the linked one. Never links.
  Future<DeviceCheckResult> verify() async {
    try {
      final device = await _deviceInfo();
      final res = await Supabase.instance.client.rpc(
        'verify_device',
        params: {'p_device_id': device.id},
      );
      return _parse(res);
    } catch (e) {
      debugPrint('verify_device failed (allowing access): $e');
      return const DeviceCheckResult(true, 'error');
    }
  }

  DeviceCheckResult _parse(dynamic res) {
    if (res is! Map) return const DeviceCheckResult(true, 'error');
    final ok = res['ok'] == true;
    final code = (res['code'] ?? 'error').toString();
    // Only these codes may lock a student out.
    if (!ok && code != 'device_mismatch' && code != 'not_bound') {
      return DeviceCheckResult(true, code);
    }
    return DeviceCheckResult(
      ok,
      code,
      boundDeviceName: res['device_name'] as String?,
      reason: res['reason'] as String?,
    );
  }

  /// Signs out after a refusal and remembers why, for the login screen.
  Future<void> signOutForLock(DeviceCheckResult result) async {
    pendingNotice = !result.isMismatch
        ? DeviceLockNotice.reLogin
        : result.reason == 'switch_limit'
        ? DeviceLockNotice.switchLimit
        : DeviceLockNotice.otherDevice;
    pendingNoticeDeviceName = result.boundDeviceName;
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (e) {
      debugPrint('Sign-out after device lock failed: $e');
    }
  }

  /// Returns and clears the pending notice.
  (DeviceLockNotice, String?)? takeNotice() {
    final notice = pendingNotice;
    if (notice == null) return null;
    final name = pendingNoticeDeviceName;
    pendingNotice = null;
    pendingNoticeDeviceName = null;
    return (notice, name);
  }
}

class _DeviceInfo {
  final String id;
  final String? name;
  final String platform;
  const _DeviceInfo(this.id, this.name, this.platform);
}

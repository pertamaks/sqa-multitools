import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Manages Windows MSIX `StartupTask` via native WinRT `MethodChannel`.
///
/// For non-MSIX (portable/installer) builds, [isMsix] returns `false` and
/// `launch_at_startup` should be used instead.
class WindowsStartupService {
  static const MethodChannel _channel =
      MethodChannel('com.sqa.multitools/startup_task');

  static const String _taskId = 'sqa_multitools_startup';

  static bool? _cachedIsMsix;

  /// Returns `true` if the app is currently running inside an MSIX package
  /// (e.g. Microsoft Store).
  static Future<bool> isMsix() async {
    if (!Platform.isWindows) return false;
    if (_cachedIsMsix != null) return _cachedIsMsix!;
    try {
      final result = await _channel.invokeMethod<bool>('isMsix');
      _cachedIsMsix = result ?? false;
    } catch (e) {
      debugPrint('WindowsStartupService.isMsix failed: $e');
      _cachedIsMsix = false;
    }
    return _cachedIsMsix!;
  }

  /// Returns the current `StartupTaskState` string (`enabled`, `disabled`,
  /// `disabledByUser`, `disabledByPolicy`, `enabledByPolicy`).
  static Future<String> getState() async {
    final state = await _channel.invokeMethod<String>(
      'getState',
      {'taskId': _taskId},
    );
    return state ?? 'disabled';
  }

  /// Returns `true` if the MSIX `StartupTask` is currently enabled.
  static Future<bool> isEnabled() async {
    final state = await getState();
    return state == 'enabled' || state == 'enabledByPolicy';
  }

  /// Requests Windows to enable the MSIX `StartupTask`.
  /// Returns `true` if it is now enabled.
  static Future<bool> requestEnable() async {
    final state = await _channel.invokeMethod<String>(
      'requestEnable',
      {'taskId': _taskId},
    );
    return state == 'enabled' || state == 'enabledByPolicy';
  }

  /// Disables the MSIX `StartupTask`.
  static Future<void> disable() async {
    await _channel.invokeMethod<String>(
      'disable',
      {'taskId': _taskId},
    );
  }
}

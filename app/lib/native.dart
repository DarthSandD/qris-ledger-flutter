/// Native bridge — MethodChannel 'qris_ledger_native'.
///
/// Every call is wrapped in try/catch and degrades to a safe fallback
/// (false / no-op) when the native side is missing, so the Dart UI can never
/// crash because native code is absent.
library;

import 'package:flutter/services.dart';

class NativeBridge {
  static const MethodChannel _ch =
      MethodChannel('qris_ledger_native');

  /// Open another app by package name. Returns true if an intent resolved.
  static Future<bool> openApp(String packageName) async {
    if (packageName.isEmpty) return false;
    try {
      final ok = await _ch.invokeMethod<bool>(
          'openApp', {'package': packageName});
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openUsageSettings() async {
    try {
      await _ch.invokeMethod<void>('openUsageSettings');
    } catch (_) {}
  }

  static Future<void> openOverlaySettings() async {
    try {
      await _ch.invokeMethod<void>('openOverlaySettings');
    } catch (_) {}
  }

  static Future<bool> isUsageGranted() async {
    try {
      final v = await _ch.invokeMethod<bool>('isUsageGranted');
      return v == true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isOverlayGranted() async {
    try {
      final v = await _ch.invokeMethod<bool>('isOverlayGranted');
      return v == true;
    } catch (_) {
      return false;
    }
  }

  /// Push the current Strict state to native storage + service.
  /// [overBuckets] entries: {bucket, overAmount}.
  static Future<void> updateStrictState({
    required bool enabled,
    required List<Map<String, dynamic>> overBuckets,
    required int unlockedUntil,
  }) async {
    try {
      await _ch.invokeMethod<void>('updateStrictState', {
        'enabled': enabled,
        'overBuckets': overBuckets,
        'unlockedUntil': unlockedUntil,
      });
    } catch (_) {}
  }

  static Future<void> startStrictService() async {
    try {
      await _ch.invokeMethod<void>('startStrictService');
    } catch (_) {}
  }

  static Future<void> stopStrictService() async {
    try {
      await _ch.invokeMethod<void>('stopStrictService');
    } catch (_) {}
  }
}

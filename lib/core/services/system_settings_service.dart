import 'dart:io';

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:injectable/injectable.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

@lazySingleton
class SystemSettingsService {
  static const MethodChannel _channel = MethodChannel('ciro/system_settings');

  Future<void> openNfcSettings() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('openNfcSettings');
    } on PlatformException {
      // No settings page to open; the caller keeps showing its own hint.
    }
  }

  Future<bool> openAppSettings() => ph.openAppSettings();

  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}

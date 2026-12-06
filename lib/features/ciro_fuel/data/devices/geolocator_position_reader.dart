import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:injectable/injectable.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

import '../../domain/services/current_position_reader.dart';

/// The phone's best position, for the 10 m station check (R15).
@Injectable(as: CurrentPositionReader)
class GeolocatorPositionReader implements CurrentPositionReader {
  GeolocatorPositionReader();

  static const _limit = Duration(seconds: 10);

  @override
  Future<PositionResult> currentPosition() async {
    var status = await ph.Permission.locationWhenInUse.status;
    if (!status.isGranted) {
      status = await ph.Permission.locationWhenInUse.request();
    }
    if (status.isPermanentlyDenied) return const PositionDeniedForever();
    if (!status.isGranted) return const PositionDenied();

    if (!await Geolocator.isLocationServiceEnabled()) {
      return const PositionServiceOff();
    }

    // iOS: "approximate" location is too coarse for a 10 m check.
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        if (await Geolocator.getLocationAccuracy() ==
            LocationAccuracyStatus.reduced) {
          await Geolocator.requestTemporaryFullAccuracy(
            purposeKey: 'CiroFuelStation',
          );
        }
      } catch (e) {
        debugPrint('[GeolocatorPositionReader] full accuracy: $e');
      }
    }

    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: _limit,
        ),
      );
      return PositionGranted(p.latitude, p.longitude, p.accuracy);
    } on TimeoutException {
      return const PositionTimeout();
    } on LocationServiceDisabledException {
      return const PositionServiceOff();
    } catch (e) {
      debugPrint('[GeolocatorPositionReader] $e');
      return const PositionTimeout();
    }
  }
}

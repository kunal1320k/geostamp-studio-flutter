import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/geo_stamp_state.dart';
import 'platform_export_stub.dart'
    if (dart.library.js_interop) 'platform_export_web.dart'
    if (dart.library.io) 'platform_export_io.dart';
import 'weather_mag_service.dart';

@immutable
class SaveImageResult {
  final bool saved;
  final String message;

  const SaveImageResult({
    required this.saved,
    required this.message,
  });
}

@immutable
class LocationFixResult {
  final double lat;
  final double lon;
  final double? alt;
  final double? headingDeg;
  final double? speedKmh;
  final String source;
  final bool isApproximate;

  const LocationFixResult({
    required this.lat,
    required this.lon,
    this.alt,
    this.headingDeg,
    this.speedKmh,
    required this.source,
    required this.isApproximate,
  });
}

@immutable
class HardwareTelemetrySample {
  final double? compassDeg;
  final double? magUt;
  final int? pressureHpa;
  final DateTime timestamp;

  const HardwareTelemetrySample({
    this.compassDeg,
    this.magUt,
    this.pressureHpa,
    required this.timestamp,
  });
}

class PlatformBridgeService {
  final http.Client _client;
  final Duration networkTimeout;

  PlatformBridgeService({
    http.Client? client,
    this.networkTimeout = const Duration(seconds: 7),
  }) : _client = client ?? http.Client();

  /// Saves encoded image bytes to Gallery (`GeoStamp` album on Android via `gal`)
  /// or triggers a browser Blob download on Web.
  Future<SaveImageResult> saveImageBytes(
    Uint8List bytes,
    String filename,
    String mimeType,
  ) async {
    try {
      final ok = await saveImageBytesPlatform(bytes, filename, mimeType);
      if (!ok) {
        return const SaveImageResult(
          saved: false,
          message: 'Storage/gallery permission denied.',
        );
      }
      return SaveImageResult(
        saved: true,
        message: kIsWeb
            ? 'Downloaded $filename'
            : 'Saved to Pictures/GeoStamp ($filename)',
      );
    } catch (e) {
      return SaveImageResult(
        saved: false,
        message: 'Export save failed: $e',
      );
    }
  }

  /// Fetches current device GPS location via [Geolocator], falling back to
  /// HTTPS IP geolocation (`geojs.io`, `ipwho.is`) if GPS is unavailable.
  Future<LocationFixResult?> fetchCurrentLocation({
    bool allowIpFallback = true,
  }) async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (serviceEnabled) {
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.whileInUse ||
            permission == LocationPermission.always) {
          try {
            final pos = await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.high,
                timeLimit: Duration(seconds: 9),
              ),
            );
            return _fromPosition(pos, 'gps');
          } catch (_) {
            // Retry with medium/network accuracy
            try {
              final pos = await Geolocator.getCurrentPosition(
                locationSettings: const LocationSettings(
                  accuracy: LocationAccuracy.medium,
                  timeLimit: Duration(seconds: 8),
                ),
              );
              return _fromPosition(pos, 'network');
            } catch (_) {
              final last = await Geolocator.getLastKnownPosition();
              if (last != null) {
                return _fromPosition(last, 'last-known');
              }
            }
          }
        }
      }
    } catch (_) {}

    if (!allowIpFallback) return null;
    return _fetchApproximateIpLocation();
  }

  LocationFixResult _fromPosition(Position pos, String source) {
    final speedKmh = (pos.speed.isFinite && pos.speed >= 0)
        ? pos.speed * 3.6
        : null;
    final heading = (pos.heading.isFinite && pos.heading >= 0)
        ? pos.heading % 360.0
        : null;
    final alt = pos.altitude.isFinite && pos.altitude != 0 ? pos.altitude : null;
    return LocationFixResult(
      lat: pos.latitude,
      lon: pos.longitude,
      alt: alt,
      headingDeg: heading,
      speedKmh: speedKmh,
      source: source,
      isApproximate: false,
    );
  }

  Future<LocationFixResult?> _fetchApproximateIpLocation() async {
    try {
      final r = await _client
          .get(Uri.https('get.geojs.io', '/v1/ip/geo.json'))
          .timeout(networkTimeout);
      if (r.statusCode == 200) {
        final j = jsonDecode(r.body) as Map<String, dynamic>;
        final lat = double.tryParse('${j['latitude']}');
        final lon = double.tryParse('${j['longitude']}');
        if (lat != null && lon != null) {
          final locLabel = [j['city'], j['region']]
              .whereType<String>()
              .where((s) => s.isNotEmpty)
              .join(', ');
          return LocationFixResult(
            lat: lat,
            lon: lon,
            source: locLabel.isNotEmpty ? 'IP ($locLabel)' : 'IP geojs.io',
            isApproximate: true,
          );
        }
      }
    } catch (_) {}

    try {
      final r2 = await _client
          .get(Uri.https('ipwho.is', '/'))
          .timeout(networkTimeout);
      if (r2.statusCode == 200) {
        final j2 = jsonDecode(r2.body) as Map<String, dynamic>;
        final lat = (j2['latitude'] as num?)?.toDouble();
        final lon = (j2['longitude'] as num?)?.toDouble();
        if (lat != null && lon != null) {
          final locLabel = [j2['city'], j2['region']]
              .whereType<String>()
              .where((s) => s.isNotEmpty)
              .join(', ');
          return LocationFixResult(
            lat: lat,
            lon: lon,
            source: locLabel.isNotEmpty ? 'IP ($locLabel)' : 'IP ipwho.is',
            isApproximate: true,
          );
        }
      }
    } catch (_) {}

    return null;
  }

  /// Throttled (~450ms) stream of hardware compass, magnetometer (µT), and barometer (hPa).
  /// On Web (`kIsWeb`), emits a clean simulated/IGRF fallback stream when [mockOnWeb] is enabled,
  /// or a single IGRF baseline sample without throwing platform exceptions.
  Stream<HardwareTelemetrySample> telemetryStream({
    bool mockOnWeb = false,
    double baseLat = 48.858370,
    double baseLon = 2.294481,
    double baseAlt = 35.0,
  }) {
    if (kIsWeb) {
      if (!mockOnWeb) {
        return Stream<HardwareTelemetrySample>.value(
          HardwareTelemetrySample(
            magUt: WeatherMagService.estimateMagneticFieldUt(
              baseLat,
              baseLon,
              altMeters: baseAlt,
            ),
            timestamp: DateTime.now(),
          ),
        );
      }
      var tick = 0;
      return Stream<HardwareTelemetrySample>.periodic(
        const Duration(milliseconds: 450),
        (_) {
          tick++;
          final baseMag = WeatherMagService.estimateMagneticFieldUt(
            baseLat,
            baseLon,
            altMeters: baseAlt,
          );
          final compass = ((36.0 + math.sin(tick * 0.25) * 14.0) % 360.0 + 360.0) % 360.0;
          final mag = double.parse(
            (baseMag + math.cos(tick * 0.3) * 0.6).toStringAsFixed(1),
          );
          final press = (1013.25 * math.pow(1 - 2.25577e-5 * baseAlt, 5.25588)).round();
          return HardwareTelemetrySample(
            compassDeg: compass.roundToDouble(),
            magUt: mag,
            pressureHpa: press,
            timestamp: DateTime.now(),
          );
        },
      );
    }

    late final StreamController<HardwareTelemetrySample> controller;
    StreamSubscription<CompassEvent>? compassSub;
    StreamSubscription<MagnetometerEvent>? magSub;
    StreamSubscription<BarometerEvent>? baroSub;

    double? latestCompass;
    double? latestMag;
    int? latestPressure;
    var lastDispatch = DateTime.fromMillisecondsSinceEpoch(0);

    void maybeEmit() {
      final now = DateTime.now();
      if (now.difference(lastDispatch).inMilliseconds < 450) return;
      lastDispatch = now;
      if (!controller.isClosed) {
        controller.add(
          HardwareTelemetrySample(
            compassDeg: latestCompass,
            magUt: latestMag,
            pressureHpa: latestPressure,
            timestamp: now,
          ),
        );
      }
    }

    controller = StreamController<HardwareTelemetrySample>.broadcast(
      onListen: () {
        final compassStream = FlutterCompass.events;
        if (compassStream != null) {
          compassSub = compassStream.listen(
            (event) {
              final h = event.heading;
              if (h != null && h.isFinite) {
                latestCompass = ((h % 360.0) + 360.0) % 360.0;
                maybeEmit();
              }
            },
            onError: (_) {},
          );
        }

        magSub = magnetometerEventStream(
          samplingPeriod: SensorInterval.uiInterval,
        ).listen(
          (event) {
            final mag = math.sqrt(
              event.x * event.x + event.y * event.y + event.z * event.z,
            );
            if (mag.isFinite && mag > 0) {
              latestMag = double.parse(mag.toStringAsFixed(1));
              maybeEmit();
            }
          },
          onError: (_) {},
        );

        baroSub = barometerEventStream(
          samplingPeriod: SensorInterval.uiInterval,
        ).listen(
          (event) {
            if (event.pressure.isFinite && event.pressure > 300) {
              latestPressure = event.pressure.round();
              maybeEmit();
            }
          },
          onError: (_) {},
        );
      },
      onCancel: () async {
        await compassSub?.cancel();
        await magSub?.cancel();
        await baroSub?.cancel();
      },
    );

    return controller.stream;
  }

  void dispose() {
    _client.close();
  }
}

class PreferenceService {
  static const String presetKey = 'geostamp_preset_v1';

  Future<Map<String, dynamic>?> loadPreset() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(presetKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return null;
  }

  Future<bool> savePreset(GeoStampProjectState state) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return await prefs.setString(presetKey, jsonEncode(state.toPresetJson()));
    } catch (_) {
      return false;
    }
  }

  Future<bool> clearPreset() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return await prefs.remove(presetKey);
    } catch (_) {
      return false;
    }
  }
}

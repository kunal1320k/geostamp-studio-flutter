import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/geo_stamp_state.dart';

@immutable
class WeatherElevationResult {
  final int? tempC;
  final int? windKmh;
  final int? humidityPct;
  final int? pressureHpa;
  final WeatherKind? weather;
  final double? elevationM;
  final double magUt;
  final double? windDirectionDeg;

  const WeatherElevationResult({
    this.tempC,
    this.windKmh,
    this.humidityPct,
    this.pressureHpa,
    this.weather,
    this.elevationM,
    required this.magUt,
    this.windDirectionDeg,
  });
}

class WeatherMagService {
  static const double _earthRadiusM = 6371000.0;
  static const double _equatorialB0Ut = 31.2;

  final http.Client _client;
  final Duration timeout;

  WeatherMagService({
    http.Client? client,
    this.timeout = const Duration(seconds: 9),
  }) : _client = client ?? http.Client();

  /// Earth geomagnetic dipole approximation (IGRF-aligned, B0 ≈ 31.2 µT at equator)
  /// with optional altitude dipole falloff (r^-3).
  static double estimateMagneticFieldUt(
    double lat,
    double lon, {
    double altMeters = 0,
  }) {
    final safeLat = (lat.isFinite ? lat : 0.0).clamp(-90.0, 90.0);
    // Include slight geomagnetic dipole tilt toward 80.65N, 72.68W (~11.5 deg tilt)
    final latRad = safeLat * math.pi / 180.0;
    final lonRad = ((lon.isFinite ? lon : 0.0) + 72.68) * math.pi / 180.0;
    const tiltRad = 9.4 * math.pi / 180.0;
    final sinMagLat = (math.sin(latRad) * math.cos(tiltRad) +
            math.cos(latRad) * math.sin(tiltRad) * math.cos(lonRad))
        .clamp(-1.0, 1.0);
    final surfaceUt =
        _equatorialB0Ut * math.sqrt(1.0 + 3.0 * sinMagLat * sinMagLat);
    final clampedAlt = (altMeters.isFinite ? altMeters : 0.0).clamp(-500.0, 100000.0);
    final rFactor = math.pow(_earthRadiusM / (_earthRadiusM + clampedAlt), 3);
    return double.parse((surfaceUt * rFactor).toStringAsFixed(1));
  }

  static WeatherKind wmoToWeatherKind(int code, int hour) {
    final isNight = hour < 6 || hour >= 19;
    if (code == 0 || code == 1) return isNight ? WeatherKind.night : WeatherKind.sun;
    if (code == 2) return WeatherKind.partly;
    if (code >= 51) return WeatherKind.rain;
    return WeatherKind.cloud;
  }

  /// Fetches Open-Meteo weather (live, recent past, or historical archive) and elevation.
  Future<WeatherElevationResult> fetchWeatherAndElevation(
    double lat,
    double lon, {
    DateTime? targetDate,
  }) async {
    final safeLat = lat.clamp(-90.0, 90.0).toDouble();
    final safeLon = lon.clamp(-180.0, 180.0).toDouble();
    final target = targetDate ?? DateTime.now();
    final now = DateTime.now();
    final diffDays = now.difference(target).inMinutes / (60.0 * 24.0);

    final yyyy = target.year.toString().padLeft(4, '0');
    final mm = target.month.toString().padLeft(2, '0');
    final dd = target.day.toString().padLeft(2, '0');
    final dateStr = '$yyyy-$mm-$dd';
    final targetHour = target.hour;

    final Uri weatherUri;
    final String mode;
    if (diffDays > 5.0) {
      mode = 'archive';
      weatherUri = Uri.https('archive-api.open-meteo.com', '/v1/archive', {
        'latitude': safeLat.toString(),
        'longitude': safeLon.toString(),
        'start_date': dateStr,
        'end_date': dateStr,
        'hourly':
            'temperature_2m,relative_humidity_2m,surface_pressure,wind_speed_10m,wind_direction_10m,weather_code',
        'timezone': 'auto',
      });
    } else if (diffDays > 0.25) {
      mode = 'recent';
      weatherUri = Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': safeLat.toString(),
        'longitude': safeLon.toString(),
        'past_days': '7',
        'forecast_days': '1',
        'hourly':
            'temperature_2m,relative_humidity_2m,surface_pressure,wind_speed_10m,wind_direction_10m,weather_code',
        'timezone': 'auto',
      });
    } else {
      mode = 'live';
      weatherUri = Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': safeLat.toString(),
        'longitude': safeLon.toString(),
        'current':
            'temperature_2m,relative_humidity_2m,surface_pressure,wind_speed_10m,wind_direction_10m,weather_code',
        'timezone': 'auto',
      });
    }

    final elevUri = Uri.https('api.open-meteo.com', '/v1/elevation', {
      'latitude': safeLat.toString(),
      'longitude': safeLon.toString(),
    });

    final weatherFuture = _getJsonSafe(weatherUri);
    final elevFuture = _getJsonSafe(elevUri);
    final responses = await Future.wait([weatherFuture, elevFuture]);

    final wJson = responses[0];
    final eJson = responses[1];

    double? tempD;
    double? windD;
    double? humD;
    double? pressD;
    double? windDirD;
    int? wCode;

    if (wJson != null) {
      if ((mode == 'archive' || mode == 'recent') && wJson['hourly'] is Map) {
        final hourly = wJson['hourly'] as Map<String, dynamic>;
        final times = (hourly['time'] as List?)?.cast<String>() ?? const <String>[];
        final prefix = '${dateStr}T${targetHour.toString().padLeft(2, '0')}';
        var idx = times.indexWhere((t) => t.startsWith(prefix));
        if (idx < 0 && times.isNotEmpty) {
          idx = targetHour.clamp(0, times.length - 1);
        }
        if (idx >= 0) {
          tempD = _numAt(hourly['temperature_2m'], idx);
          humD = _numAt(hourly['relative_humidity_2m'], idx);
          pressD = _numAt(hourly['surface_pressure'], idx);
          windD = _numAt(hourly['wind_speed_10m'], idx);
          windDirD = _numAt(hourly['wind_direction_10m'], idx);
          wCode = _numAt(hourly['weather_code'], idx)?.round();
        }
      } else if (wJson['current'] is Map) {
        final c = wJson['current'] as Map<String, dynamic>;
        tempD = (c['temperature_2m'] as num?)?.toDouble();
        humD = (c['relative_humidity_2m'] as num?)?.toDouble();
        pressD = (c['surface_pressure'] as num?)?.toDouble();
        windD = (c['wind_speed_10m'] as num?)?.toDouble();
        windDirD = (c['wind_direction_10m'] as num?)?.toDouble();
        wCode = (c['weather_code'] as num?)?.round();
      }
    }

    double? elevationM;
    if (eJson != null && eJson['elevation'] is List) {
      final list = eJson['elevation'] as List;
      if (list.isNotEmpty && list.first is num) {
        elevationM = (list.first as num).toDouble();
      }
    }

    return WeatherElevationResult(
      tempC: tempD?.round(),
      windKmh: windD?.round(),
      humidityPct: humD?.round(),
      pressureHpa: pressD?.round(),
      weather: wCode != null ? wmoToWeatherKind(wCode, targetHour) : null,
      elevationM: elevationM,
      magUt: estimateMagneticFieldUt(
        safeLat,
        safeLon,
        altMeters: elevationM ?? 0,
      ),
      windDirectionDeg: windDirD,
    );
  }

  Future<Map<String, dynamic>?> _getJsonSafe(Uri uri) async {
    try {
      final res = await _client.get(uri).timeout(timeout);
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) return decoded;
      }
    } catch (_) {}
    return null;
  }

  static double? _numAt(dynamic list, int idx) {
    if (list is List && idx >= 0 && idx < list.length && list[idx] is num) {
      return (list[idx] as num).toDouble();
    }
    return null;
  }

  void dispose() {
    _client.close();
  }
}

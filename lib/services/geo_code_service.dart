import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/geo_stamp_state.dart';

@immutable
class GeoCoord {
  final double lat;
  final double lon;

  const GeoCoord(this.lat, this.lon);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GeoCoord && lat == other.lat && lon == other.lon;

  @override
  int get hashCode => Object.hash(lat, lon);
}

@immutable
class ReverseGeocodeResult {
  final String addressLine1;
  final String addressLine2;
  final String country;
  final String plusCode;

  const ReverseGeocodeResult({
    required this.addressLine1,
    required this.addressLine2,
    required this.country,
    required this.plusCode,
  });
}

class GeoCodeService {
  static const String _olcAlphabet = '23456789CFGHJMPQRVWX';
  static const int _olcGridCols = 4;
  static const int _olcGridRows = 5;
  static const String _separator = '+';
  static const int _separatorPosition = 8;
  static const String _paddingChar = '0';

  final http.Client _client;
  final Duration timeout;

  GeoCodeService({
    http.Client? client,
    this.timeout = const Duration(seconds: 8),
  }) : _client = client ?? http.Client();

  static Map<String, String> get _headers => kIsWeb
      ? const {'Accept': 'application/json'}
      : const {
          'Accept': 'application/json',
          'User-Agent': 'GeoStampStudio/1.1 (https://github.com/kunal1320k/GeoStamp-Studio)',
        };

  static double _clipLatitude(double lat) => lat.clamp(-90.0, 90.0).toDouble();

  static double _normalizeLongitude(double lon) {
    var l = lon;
    while (l < -180.0) {
      l += 360.0;
    }
    while (l >= 180.0) {
      l -= 360.0;
    }
    return l;
  }

  /// Pure Dart Open Location Code (Plus Code) encoder.
  static String encode(double lat, double lon, {int codeLength = 10}) {
    var latitude = _clipLatitude(lat.isFinite ? lat : 0.0);
    var longitude = _normalizeLongitude(lon.isFinite ? lon : 0.0);
    final length = codeLength.clamp(4, 15);

    if (latitude == 90.0) {
      latitude -= 0.000125;
    }

    var latVal = latitude + 90.0;
    var lonVal = longitude + 180.0;

    final buffer = StringBuffer();
    var latRes = 400.0;
    var lonRes = 400.0;

    final pairCount = math.min(length, 10) ~/ 2;
    for (var i = 0; i < pairCount; i++) {
      latRes /= 20.0;
      lonRes /= 20.0;
      final latDigit = (latVal / latRes).floor().clamp(0, 19);
      final lonDigit = (lonVal / lonRes).floor().clamp(0, 19);
      latVal -= latDigit * latRes;
      lonVal -= lonDigit * lonRes;
      buffer.write(_olcAlphabet[latDigit]);
      buffer.write(_olcAlphabet[lonDigit]);
      if (i == 3 && length >= 8) {
        buffer.write(_separator);
      }
    }

    if (length < 8) {
      while (buffer.length < _separatorPosition) {
        buffer.write(_paddingChar);
      }
      buffer.write(_separator);
    } else {
      for (var i = 10; i < length; i++) {
        latRes /= _olcGridRows;
        lonRes /= _olcGridCols;
        final row = (latVal / latRes).floor().clamp(0, _olcGridRows - 1);
        final col = (lonVal / lonRes).floor().clamp(0, _olcGridCols - 1);
        latVal -= row * latRes;
        lonVal -= col * lonRes;
        buffer.write(_olcAlphabet[row * _olcGridCols + col]);
      }
    }

    return buffer.toString();
  }

  /// Validates an Open Location Code (full or short).
  static bool isValid(String code) {
    final upper = code.trim().toUpperCase();
    if (upper.isEmpty) return false;

    final sepIdx = upper.indexOf(_separator);
    if (sepIdx == -1 || sepIdx != upper.lastIndexOf(_separator)) {
      return false;
    }
    if (sepIdx > _separatorPosition || sepIdx.isOdd) {
      return false;
    }
    if (upper.length == 1) return false;

    // Padding check (only allowed before separator when full length is padded)
    if (upper.contains(_paddingChar)) {
      if (sepIdx < _separatorPosition) return false;
      if (upper.startsWith(_paddingChar)) return false;
      if (upper.length > sepIdx + 1) return false;
      final firstPad = upper.indexOf(_paddingChar);
      if (firstPad.isOdd) return false;
      for (var i = firstPad; i < sepIdx; i++) {
        if (upper[i] != _paddingChar) return false;
      }
    }

    // Characters after separator must be >= 2 unless padded code ending in '+'
    final afterSep = upper.length - sepIdx - 1;
    if (afterSep == 1) return false;

    for (var i = 0; i < upper.length; i++) {
      final ch = upper[i];
      if (ch == _separator || ch == _paddingChar) continue;
      if (!_olcAlphabet.contains(ch)) return false;
    }
    return true;
  }

  static bool isFullCode(String code) {
    if (!isValid(code)) return false;
    final upper = code.trim().toUpperCase();
    final sepIdx = upper.indexOf(_separator);
    if (sepIdx != _separatorPosition) return false;
    return !upper.startsWith('0');
  }

  static bool isShortCode(String code) {
    if (!isValid(code)) return false;
    final upper = code.trim().toUpperCase();
    final sepIdx = upper.indexOf(_separator);
    return sepIdx >= 0 && sepIdx < _separatorPosition;
  }

  /// Decodes a full Open Location Code to its center latitude/longitude.
  static GeoCoord? decode(String code) {
    if (!isValid(code)) return null;
    final clean = code.trim().toUpperCase().replaceAll('+', '').replaceAll(RegExp(r'0+$'), '');
    if (clean.length < 4) return null;

    for (var i = 0; i < clean.length; i++) {
      if (!_olcAlphabet.contains(clean[i])) return null;
    }

    var lat = 0.0;
    var lon = 0.0;
    var latRes = 400.0;
    var lonRes = 400.0;

    final pairLen = math.min(clean.length, 10);
    for (var i = 0; i + 1 < pairLen; i += 2) {
      latRes /= 20.0;
      lonRes /= 20.0;
      lat += _olcAlphabet.indexOf(clean[i]) * latRes;
      lon += _olcAlphabet.indexOf(clean[i + 1]) * lonRes;
    }

    for (var i = 10; i < clean.length; i++) {
      final idx = _olcAlphabet.indexOf(clean[i]);
      latRes /= _olcGridRows;
      lonRes /= _olcGridCols;
      lat += (idx ~/ _olcGridCols) * latRes;
      lon += (idx % _olcGridCols) * lonRes;
    }

    return GeoCoord(
      lat - 90.0 + latRes / 2.0,
      lon - 180.0 + lonRes / 2.0,
    );
  }

  /// Recovers the nearest full Open Location Code from a short code and reference coordinates.
  static String recoverNearest(String shortCode, double refLat, double refLon) {
    final upper = shortCode.trim().toUpperCase();
    if (!isValid(upper)) return upper;
    if (isFullCode(upper)) return upper;

    final plusIdx = upper.indexOf(_separator);
    if (plusIdx < 0 || plusIdx >= _separatorPosition) return upper;

    final paddingLen = _separatorPosition - plusIdx;
    final resolution = math.pow(20, 2 - paddingLen / 2.0).toDouble();
    final halfRes = resolution / 2.0;

    final clippedLat = _clipLatitude(refLat);
    final normLon = _normalizeLongitude(refLon);
    final refFull = encode(clippedLat, normLon).replaceAll('+', '');
    final candidate = refFull.substring(0, paddingLen) + upper;

    final dec = decode(candidate);
    if (dec == null) return upper;

    var adjLat = dec.lat;
    var adjLon = dec.lon;
    if (clippedLat + halfRes < adjLat && adjLat - resolution >= -90.0) {
      adjLat -= resolution;
    } else if (clippedLat - halfRes > adjLat && adjLat + resolution <= 90.0) {
      adjLat += resolution;
    }

    if (normLon + halfRes < adjLon) {
      adjLon -= resolution;
    } else if (normLon - halfRes > adjLon) {
      adjLon += resolution;
    }

    final prefix = encode(_clipLatitude(adjLat), _normalizeLongitude(adjLon))
        .replaceAll('+', '')
        .substring(0, paddingLen);
    return '$prefix$upper';
  }

  /// Parses raw `lat, lon`, `geo:` URIs, or Google Maps URLs (`@lat,lon`, `q=lat,lon`, `ll=lat,lon`, `!3dlat!4dlon`).
  static GeoCoord? parseCoordinatesOrUrl(String raw) {
    final q = raw.trim();
    if (q.isEmpty) return null;

    final patterns = <RegExp>[
      RegExp(r'^geo:\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)', caseSensitive: false),
      RegExp(r'@(-?\d+\.\d+),(-?\d+\.\d+)'),
      RegExp(r'[?&](?:q|ll)=(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)', caseSensitive: false),
      RegExp(r'!3d(-?\d+\.\d+)!4d(-?\d+\.\d+)'),
      RegExp(r'^\(?\s*(-?\d+(?:\.\d+)?)\s*[,\s]\s*(-?\d+(?:\.\d+)?)\s*\)?$'),
    ];

    for (final rx in patterns) {
      final m = rx.firstMatch(q);
      if (m != null) {
        final lat = double.tryParse(m.group(1)!);
        final lon = double.tryParse(m.group(2)!);
        if (lat != null &&
            lon != null &&
            lat >= -90.0 &&
            lat <= 90.0 &&
            lon >= -180.0 &&
            lon <= 180.0) {
          return GeoCoord(lat, lon);
        }
      }
    }
    return null;
  }

  static ({String code, bool isFull, String locality})? _extractPlusCode(String raw) {
    final m = RegExp(
      r'(?:^|[\s,])([23456789CFGHJMPQRVWX]{2,8}\+[23456789CFGHJMPQRVWX]{2,5})(?=$|[\s,])',
      caseSensitive: false,
    ).firstMatch(raw);
    if (m == null) return null;
    final code = m.group(1)!.toUpperCase();
    if (!isValid(code)) return null;
    final locality = raw
        .replaceFirst(m.group(1)!, ' ')
        .replaceAll(RegExp(r'^[\s,]+|[\s,]+$'), '')
        .replaceAll(RegExp(r'\s*,\s*,+'), ', ')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    return (
      code: code,
      isFull: code.indexOf('+') == 8,
      locality: locality,
    );
  }

  /// Searches coordinates, Google Maps URLs, Plus Codes, Photon, and Nominatim.
  Future<List<PlaceSearchResult>> searchPlace(
    String query, {
    double? referenceLat,
    double? referenceLon,
  }) async {
    final q = query.trim();
    if (q.isEmpty) return const [];

    // 1. Direct coordinates or Google Maps / geo: URL
    final directCoord = parseCoordinatesOrUrl(q);
    if (directCoord != null) {
      return [
        PlaceSearchResult(
          label:
              '${directCoord.lat.toStringAsFixed(6)}, ${directCoord.lon.toStringAsFixed(6)}',
          lat: directCoord.lat,
          lon: directCoord.lon,
          subtitle: 'Direct coordinates',
        ),
      ];
    }

    // 2. Open Location Code (full or short + optional locality)
    final plusParsed = _extractPlusCode(q);
    if (plusParsed != null) {
      if (plusParsed.isFull) {
        final dec = decode(plusParsed.code);
        if (dec != null) {
          return [
            PlaceSearchResult(
              label: 'Plus Code ${plusParsed.code}',
              lat: dec.lat,
              lon: dec.lon,
              subtitle:
                  '${dec.lat.toStringAsFixed(6)}, ${dec.lon.toStringAsFixed(6)}${plusParsed.locality.isNotEmpty ? ' • ${plusParsed.locality}' : ''}',
            ),
          ];
        }
      } else {
        var refLat = referenceLat ?? 48.858370;
        var refLon = referenceLon ?? 2.294481;
        var locResults = <PlaceSearchResult>[];
        if (plusParsed.locality.isNotEmpty) {
          locResults = await _geocodeTextCandidates(plusParsed.locality);
          if (locResults.isNotEmpty) {
            refLat = locResults.first.lat;
            refLon = locResults.first.lon;
          }
        }
        final full = recoverNearest(plusParsed.code, refLat, refLon);
        final dec = decode(full);
        if (dec != null) {
          return [
            PlaceSearchResult(
              label: '${plusParsed.code} → $full',
              lat: dec.lat,
              lon: dec.lon,
              subtitle:
                  '${plusParsed.locality.isNotEmpty ? plusParsed.locality : 'Near map'} (${dec.lat.toStringAsFixed(5)}, ${dec.lon.toStringAsFixed(5)})',
            ),
            ...locResults.take(3),
          ];
        }
      }
    }

    // 3. Photon + Nominatim place search
    return _geocodeTextCandidates(q);
  }

  Future<List<PlaceSearchResult>> _geocodeTextCandidates(String q) async {
    final variants = <String>[q];
    final simplified = q
        .replaceAll(
          RegExp(
            r'\b(Range|Division|Tehsil|Taluka|Sub-?division|Block|Circle)\b',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'\s*,\s*,+'), ', ')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    if (simplified.isNotEmpty && simplified != q) {
      variants.add(simplified);
    }
    final parts = simplified
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (parts.length > 2) {
      variants.add(parts.sublist(parts.length - 2).join(', '));
    }

    for (final variant in variants) {
      try {
        final photonUri = Uri.https('photon.komoot.io', '/api/', {
          'q': variant,
          'limit': '6',
        });
        final res = await _client.get(photonUri, headers: _headers).timeout(timeout);
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body) as Map<String, dynamic>;
          final features = (data['features'] as List?) ?? const [];
          if (features.isNotEmpty) {
            final results = <PlaceSearchResult>[];
            for (final rawFeature in features) {
              if (rawFeature is! Map<String, dynamic>) continue;
              final props = (rawFeature['properties'] as Map?) ?? const {};
              final geom = (rawFeature['geometry'] as Map?) ?? const {};
              final coords = geom['coordinates'] as List?;
              if (coords == null || coords.length < 2) continue;
              final lon = (coords[0] as num).toDouble();
              final lat = (coords[1] as num).toDouble();
              final labelParts = <String>[
                if (props['street'] is String && (props['street'] as String).isNotEmpty)
                  props['street'] as String,
                if (props['district'] is String && (props['district'] as String).isNotEmpty)
                  props['district'] as String,
                for (final key in ['city', 'town', 'village'])
                  if (props[key] is String && (props[key] as String).isNotEmpty)
                    props[key] as String,
                if (props['state'] is String && (props['state'] as String).isNotEmpty)
                  props['state'] as String,
                if (props['postcode'] is String && (props['postcode'] as String).isNotEmpty)
                  props['postcode'] as String,
                if (props['country'] is String && (props['country'] as String).isNotEmpty)
                  props['country'] as String,
              ];
              final name = (props['name'] as String?)?.trim();
              final label = (name != null && name.isNotEmpty)
                  ? name
                  : (labelParts.isNotEmpty ? labelParts.first : variant);
              results.add(
                PlaceSearchResult(
                  label: label,
                  lat: lat,
                  lon: lon,
                  subtitle: labelParts.join(', '),
                ),
              );
            }
            if (results.isNotEmpty) return results;
          }
        }
      } catch (_) {}

      try {
        final nomUri = Uri.https('nominatim.openstreetmap.org', '/search', {
          'format': 'json',
          'limit': '5',
          'q': variant,
        });
        final nRes = await _client.get(nomUri, headers: _headers).timeout(timeout);
        if (nRes.statusCode == 200) {
          final nData = jsonDecode(nRes.body);
          if (nData is List && nData.isNotEmpty) {
            final results = <PlaceSearchResult>[];
            for (final item in nData) {
              if (item is! Map<String, dynamic>) continue;
              final lat = double.tryParse('${item['lat']}');
              final lon = double.tryParse('${item['lon']}');
              final display = (item['display_name'] as String?) ?? variant;
              if (lat != null && lon != null) {
                results.add(
                  PlaceSearchResult(
                    label: display.split(',').first.trim(),
                    lat: lat,
                    lon: lon,
                    subtitle: display,
                  ),
                );
              }
            }
            if (results.isNotEmpty) return results;
          }
        }
      } catch (_) {}
    }

    return const [];
  }

  /// Reverse geocodes (lat, lon) via Nominatim HTTPS.
  Future<ReverseGeocodeResult?> reverseGeocode(double lat, double lon) async {
    final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
      'format': 'jsonv2',
      'lat': lat.toString(),
      'lon': lon.toString(),
      'zoom': '18',
      'addressdetails': '1',
    });

    final res = await _client.get(uri, headers: _headers).timeout(timeout);
    if (res.statusCode != 200) return null;

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final address = data['address'] as Map<String, dynamic>?;
    if (address == null) return null;

    final primary = (address['village'] ??
            address['town'] ??
            address['city'] ??
            address['suburb'] ??
            address['county'] ??
            address['hamlet'] ??
            data['name'] ??
            'Location')
        .toString();
    final region = (address['state'] ?? address['region'] ?? address['country'] ?? '').toString();
    final addressLine1 = region.isNotEmpty ? '$primary, $region,' : '$primary,';

    final fullPlus = encode(lat, lon);
    final shortPlus = fullPlus.length >= 4 ? fullPlus.substring(4) : fullPlus;
    final road = (address['road'] ?? address['neighbourhood'] ?? address['suburb'] ?? '').toString();
    final post = (address['postcode'] ?? '').toString();
    final country = (address['country'] ?? '').toString();

    final statePost = [
      if ((address['state'] ?? '').toString().isNotEmpty) address['state'].toString(),
      if (post.isNotEmpty) post,
    ].join(' ');

    final parts = <String>[
      shortPlus,
      if (road.isNotEmpty) road,
      if (primary.isNotEmpty) primary,
      if (statePost.isNotEmpty) statePost,
    ];

    return ReverseGeocodeResult(
      addressLine1: addressLine1,
      addressLine2: parts.join(', '),
      country: country,
      plusCode: fullPlus,
    );
  }

  void dispose() {
    _client.close();
  }
}

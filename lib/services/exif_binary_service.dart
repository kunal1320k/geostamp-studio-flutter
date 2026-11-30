import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../models/geo_stamp_state.dart';

@immutable
class ExifReadResult {
  final ExifFields fields;
  final double? lat;
  final double? lon;
  final double? alt;
  final DateTime? dateTimeOriginal;
  final bool hasExif;

  const ExifReadResult({
    required this.fields,
    this.lat,
    this.lon,
    this.alt,
    this.dateTimeOriginal,
    required this.hasExif,
  });
}

class _TiffEntry {
  final int tag;
  final int type;
  final int count;
  final Uint8List rawData;

  const _TiffEntry({
    required this.tag,
    required this.type,
    required this.count,
    required this.rawData,
  });
}

class ExifBinaryService {
  // TIFF field types
  static const int _typeByte = 1;
  static const int _typeAscii = 2;
  static const int _typeShort = 3;
  static const int _typeLong = 4;
  static const int _typeRational = 5;
  static const int _typeUndefined = 7;
  static const int _typeSRational = 10;

  // IFD0 tags
  static const int _tagMake = 0x010F;
  static const int _tagModel = 0x0110;
  static const int _tagOrientation = 0x0112;
  static const int _tagSoftware = 0x0131;
  static const int _tagDateTime = 0x0132;
  static const int _tagExifIfdPointer = 0x8769;
  static const int _tagGpsIfdPointer = 0x8825;

  // ExifIFD tags
  static const int _tagExposureTime = 0x829A;
  static const int _tagFNumber = 0x829D;
  static const int _tagIsoSpeedRatings = 0x8827;
  static const int _tagExifVersion = 0x9000;
  static const int _tagDateTimeOriginal = 0x9003;
  static const int _tagDateTimeDigitized = 0x9004;
  static const int _tagFocalLength = 0x920A;
  static const int _tagUserComment = 0x9286;

  // GPSIFD tags
  static const int _tagGpsVersionId = 0x0000;
  static const int _tagGpsLatitudeRef = 0x0001;
  static const int _tagGpsLatitude = 0x0002;
  static const int _tagGpsLongitudeRef = 0x0003;
  static const int _tagGpsLongitude = 0x0004;
  static const int _tagGpsAltitudeRef = 0x0005;
  static const int _tagGpsAltitude = 0x0006;
  static const int _tagGpsTimeStamp = 0x0007;
  static const int _tagGpsImgDirectionRef = 0x0010;
  static const int _tagGpsImgDirection = 0x0011;
  static const int _tagGpsDateStamp = 0x001D;

  static const Map<int, String> _ifd0Names = {
    0x010E: 'ImageDescription',
    0x010F: 'Make',
    0x0110: 'Model',
    0x0112: 'Orientation',
    0x011A: 'XResolution',
    0x011B: 'YResolution',
    0x0128: 'ResolutionUnit',
    0x0131: 'Software',
    0x0132: 'DateTime',
    0x013B: 'Artist',
    0x8298: 'Copyright',
    0x8769: 'ExifIFDPointer',
    0x8825: 'GPSInfoIFDPointer',
  };

  static const Map<int, String> _exifNames = {
    0x829A: 'ExposureTime',
    0x829D: 'FNumber',
    0x8822: 'ExposureProgram',
    0x8827: 'ISOSpeedRatings',
    0x9000: 'ExifVersion',
    0x9003: 'DateTimeOriginal',
    0x9004: 'DateTimeDigitized',
    0x9201: 'ShutterSpeedValue',
    0x9202: 'ApertureValue',
    0x9204: 'ExposureBiasValue',
    0x9207: 'MeteringMode',
    0x9209: 'Flash',
    0x920A: 'FocalLength',
    0x9286: 'UserComment',
    0xA001: 'ColorSpace',
    0xA002: 'PixelXDimension',
    0xA003: 'PixelYDimension',
    0xA405: 'FocalLengthIn35mmFilm',
  };

  static const Map<int, String> _gpsNames = {
    0x0000: 'GPSVersionID',
    0x0001: 'GPSLatitudeRef',
    0x0002: 'GPSLatitude',
    0x0003: 'GPSLongitudeRef',
    0x0004: 'GPSLongitude',
    0x0005: 'GPSAltitudeRef',
    0x0006: 'GPSAltitude',
    0x0007: 'GPSTimeStamp',
    0x0010: 'GPSImgDirectionRef',
    0x0011: 'GPSImgDirection',
    0x001D: 'GPSDateStamp',
  };

  static bool isJpeg(Uint8List bytes) =>
      bytes.length >= 4 && bytes[0] == 0xFF && bytes[1] == 0xD8;

  /// Parses JPEG APP1 EXIF/TIFF binary segments in pure Dart.
  static ExifReadResult readExif(Uint8List bytes) {
    if (!isJpeg(bytes)) {
      return const ExifReadResult(
        fields: ExifFields(
          rawDump:
              'Non-JPEG image loaded. Edited EXIF metadata will be embedded on JPEG export.',
        ),
        hasExif: false,
      );
    }

    final tiffBytes = _extractExifTiffBytes(bytes);
    if (tiffBytes == null || tiffBytes.length < 8) {
      return const ExifReadResult(
        fields: ExifFields(
          rawDump: 'No readable EXIF APP1 header found in this JPEG.',
        ),
        hasExif: false,
      );
    }

    final endian = _detectEndian(tiffBytes);
    if (endian == null) {
      return const ExifReadResult(
        fields: ExifFields(rawDump: 'Invalid TIFF byte-order header in EXIF.'),
        hasExif: false,
      );
    }

    final bd = ByteData.sublistView(tiffBytes);
    final magic = bd.getUint16(2, endian);
    if (magic != 0x002A) {
      return const ExifReadResult(
        fields: ExifFields(rawDump: 'Malformed TIFF magic number in EXIF.'),
        hasExif: false,
      );
    }

    final ifd0Offset = bd.getUint32(4, endian);
    final ifd0 = _readIfd(tiffBytes, bd, ifd0Offset, endian);

    Map<int, dynamic> exifIfd = const {};
    final exifPtr = _asInt(ifd0[_tagExifIfdPointer]);
    if (exifPtr != null && exifPtr > 0 && exifPtr < tiffBytes.length) {
      exifIfd = _readIfd(tiffBytes, bd, exifPtr, endian);
    }

    Map<int, dynamic> gpsIfd = const {};
    final gpsPtr = _asInt(ifd0[_tagGpsIfdPointer]);
    if (gpsPtr != null && gpsPtr > 0 && gpsPtr < tiffBytes.length) {
      gpsIfd = _readIfd(tiffBytes, bd, gpsPtr, endian);
    }

    final make = _asCleanString(ifd0[_tagMake]);
    final model = _asCleanString(ifd0[_tagModel]);
    final software = _asCleanString(ifd0[_tagSoftware]);

    var exposure = '';
    final rawExp = exifIfd[_tagExposureTime];
    if (rawExp is List && rawExp.isNotEmpty && rawExp.first is _Rational) {
      final r = rawExp.first as _Rational;
      if (r.den != 0) {
        if (r.num == 1 || (r.num < r.den && r.den % r.num == 0)) {
          final d = r.den ~/ r.num;
          exposure = '1/$d';
        } else {
          exposure = '${r.num}/${r.den}';
        }
      }
    }

    var fNumber = '';
    final rawF = exifIfd[_tagFNumber];
    if (rawF is List && rawF.isNotEmpty && rawF.first is _Rational) {
      final val = (rawF.first as _Rational).toDouble();
      if (val != null && val > 0) {
        fNumber = val.toStringAsFixed(1);
      }
    }

    var iso = '';
    final rawIso = _asInt(exifIfd[_tagIsoSpeedRatings]);
    if (rawIso != null && rawIso > 0) {
      iso = rawIso.toString();
    }

    var focalLength = '';
    final rawFocal = exifIfd[_tagFocalLength];
    if (rawFocal is List && rawFocal.isNotEmpty && rawFocal.first is _Rational) {
      final val = (rawFocal.first as _Rational).toDouble();
      if (val != null && val > 0) {
        focalLength = val.toStringAsFixed(1);
      }
    }

    var userComment = '';
    final rawComment = exifIfd[_tagUserComment];
    if (rawComment is Uint8List) {
      userComment = _decodeUserComment(rawComment);
    } else if (rawComment is String) {
      userComment = rawComment.replaceAll('\x00', '').trim();
    }

    final lat = _dmsToDeg(gpsIfd[_tagGpsLatitude], _asCleanString(gpsIfd[_tagGpsLatitudeRef]));
    final lon = _dmsToDeg(gpsIfd[_tagGpsLongitude], _asCleanString(gpsIfd[_tagGpsLongitudeRef]));

    double? alt;
    final rawAlt = gpsIfd[_tagGpsAltitude];
    if (rawAlt is List && rawAlt.isNotEmpty && rawAlt.first is _Rational) {
      final a = (rawAlt.first as _Rational).toDouble();
      if (a != null) {
        final altRef = _asInt(gpsIfd[_tagGpsAltitudeRef]) ?? 0;
        alt = altRef == 1 ? -a : a;
      }
    }

    final dtStr = _asCleanString(exifIfd[_tagDateTimeOriginal]).isNotEmpty
        ? _asCleanString(exifIfd[_tagDateTimeOriginal])
        : _asCleanString(ifd0[_tagDateTime]);
    final dtOriginal = _parseExifDateTime(dtStr);

    final dumpMap = <String, Map<String, dynamic>>{
      '0th': _formatIfdDump(ifd0, _ifd0Names),
      'Exif': _formatIfdDump(exifIfd, _exifNames),
      'GPS': _formatIfdDump(gpsIfd, _gpsNames),
    };
    final rawDump = const JsonEncoder.withIndent('  ').convert(dumpMap);

    const defaults = ExifFields();
    final fields = ExifFields(
      make: make.isNotEmpty ? make : defaults.make,
      model: model.isNotEmpty ? model : defaults.model,
      software: software.isNotEmpty ? software : defaults.software,
      exposure: exposure.isNotEmpty ? exposure : defaults.exposure,
      fNumber: fNumber.isNotEmpty ? fNumber : defaults.fNumber,
      iso: iso.isNotEmpty ? iso : defaults.iso,
      focalLength: focalLength.isNotEmpty ? focalLength : defaults.focalLength,
      userComment: userComment,
      rawDump: rawDump,
    );

    return ExifReadResult(
      fields: fields,
      lat: lat,
      lon: lon,
      alt: alt,
      dateTimeOriginal: dtOriginal,
      hasExif: true,
    );
  }

  /// Injects full IFD0 + ExifIFD + GPSIFD metadata into [jpegBytes].
  /// Existing APP1 EXIF segments are replaced cleanly.
  static Uint8List injectExif(Uint8List jpegBytes, GeoStampProjectState state) {
    if (!isJpeg(jpegBytes)) return jpegBytes;

    final tiffBytes = _buildExifTiff(state);
    final app1Payload = BytesBuilder(copy: false)
      ..add(const [0x45, 0x78, 0x69, 0x66, 0x00, 0x00]) // "Exif\0\0"
      ..add(tiffBytes);
    final app1Bytes = app1Payload.toBytes();
    final segLen = app1Bytes.length + 2;

    final out = BytesBuilder(copy: false);
    // Write SOI
    out.add(const [0xFF, 0xD8]);

    var offset = 2;
    var inserted = false;

    void writeApp1() {
      if (inserted) return;
      inserted = true;
      out.add(const [0xFF, 0xE1]);
      out.addByte((segLen >> 8) & 0xFF);
      out.addByte(segLen & 0xFF);
      out.add(app1Bytes);
    }

    while (offset < jpegBytes.length) {
      if (jpegBytes[offset] != 0xFF) {
        out.add(jpegBytes.sublist(offset));
        break;
      }
      while (offset < jpegBytes.length && jpegBytes[offset] == 0xFF) {
        offset++;
      }
      if (offset >= jpegBytes.length) break;
      final marker = jpegBytes[offset];
      offset++;

      // SOS (0xDA) or EOI (0xD9): write APP1 before scan if not yet inserted, then copy remainder verbatim
      if (marker == 0xDA || marker == 0xD9) {
        writeApp1();
        out.addByte(0xFF);
        out.addByte(marker);
        if (offset < jpegBytes.length) {
          out.add(jpegBytes.sublist(offset));
        }
        break;
      }

      // Standalone markers without length
      if (marker == 0x00 ||
          marker == 0x01 ||
          (marker >= 0xD0 && marker <= 0xD8)) {
        out.addByte(0xFF);
        out.addByte(marker);
        continue;
      }

      if (offset + 2 > jpegBytes.length) break;
      final length = (jpegBytes[offset] << 8) | jpegBytes[offset + 1];
      final segEnd = offset + length;
      if (length < 2 || segEnd > jpegBytes.length) {
        writeApp1();
        out.addByte(0xFF);
        out.addByte(marker);
        out.add(jpegBytes.sublist(offset));
        break;
      }

      // Strip any existing EXIF APP1 segments
      final isExifApp1 = marker == 0xE1 &&
          length >= 8 &&
          jpegBytes[offset + 2] == 0x45 &&
          jpegBytes[offset + 3] == 0x78 &&
          jpegBytes[offset + 4] == 0x69 &&
          jpegBytes[offset + 5] == 0x66 &&
          jpegBytes[offset + 6] == 0x00 &&
          jpegBytes[offset + 7] == 0x00;

      if (!isExifApp1) {
        if (marker != 0xE0 && !inserted) {
          writeApp1();
        }
        out.addByte(0xFF);
        out.addByte(marker);
        out.add(jpegBytes.sublist(offset, segEnd));
        // Place APP1 right after APP0 (JFIF) if present
        if (marker == 0xE0) {
          writeApp1();
        }
      }

      offset = segEnd;
    }

    return out.toBytes();
  }

  /// Strips all APP1..APP15 (`0xFFE1..0xFFEF`) and COM (`0xFFFE`) segments
  /// from [jpegBytes] for Privacy Clean JPEG export.
  static Uint8List stripAllAppSegments(Uint8List jpegBytes) {
    if (!isJpeg(jpegBytes)) return jpegBytes;

    final out = BytesBuilder(copy: false);
    out.add(const [0xFF, 0xD8]);

    var offset = 2;
    while (offset < jpegBytes.length) {
      if (jpegBytes[offset] != 0xFF) {
        out.add(jpegBytes.sublist(offset));
        break;
      }
      while (offset < jpegBytes.length && jpegBytes[offset] == 0xFF) {
        offset++;
      }
      if (offset >= jpegBytes.length) break;
      final marker = jpegBytes[offset];
      offset++;

      if (marker == 0xDA || marker == 0xD9) {
        out.addByte(0xFF);
        out.addByte(marker);
        if (offset < jpegBytes.length) {
          out.add(jpegBytes.sublist(offset));
        }
        break;
      }

      if (marker == 0x00 ||
          marker == 0x01 ||
          (marker >= 0xD0 && marker <= 0xD8)) {
        out.addByte(0xFF);
        out.addByte(marker);
        continue;
      }

      if (offset + 2 > jpegBytes.length) break;
      final length = (jpegBytes[offset] << 8) | jpegBytes[offset + 1];
      final segEnd = offset + length;
      if (length < 2 || segEnd > jpegBytes.length) {
        out.addByte(0xFF);
        out.addByte(marker);
        out.add(jpegBytes.sublist(offset));
        break;
      }

      final shouldStrip = (marker >= 0xE1 && marker <= 0xEF) || marker == 0xFE;
      if (!shouldStrip) {
        out.addByte(0xFF);
        out.addByte(marker);
        out.add(jpegBytes.sublist(offset, segEnd));
      }

      offset = segEnd;
    }

    return out.toBytes();
  }

  // ---------------------------------------------------------------------------
  // Internal TIFF Parsing Helpers
  // ---------------------------------------------------------------------------

  static Uint8List? _extractExifTiffBytes(Uint8List jpegBytes) {
    var offset = 2;
    while (offset < jpegBytes.length) {
      if (jpegBytes[offset] != 0xFF) break;
      while (offset < jpegBytes.length && jpegBytes[offset] == 0xFF) {
        offset++;
      }
      if (offset >= jpegBytes.length) break;
      final marker = jpegBytes[offset];
      offset++;

      if (marker == 0xDA || marker == 0xD9) break;
      if (marker == 0x00 ||
          marker == 0x01 ||
          (marker >= 0xD0 && marker <= 0xD8)) {
        continue;
      }
      if (offset + 2 > jpegBytes.length) break;
      final length = (jpegBytes[offset] << 8) | jpegBytes[offset + 1];
      final segEnd = offset + length;
      if (length < 2 || segEnd > jpegBytes.length) break;

      if (marker == 0xE1 &&
          length >= 8 &&
          jpegBytes[offset + 2] == 0x45 &&
          jpegBytes[offset + 3] == 0x78 &&
          jpegBytes[offset + 4] == 0x69 &&
          jpegBytes[offset + 5] == 0x66 &&
          jpegBytes[offset + 6] == 0x00 &&
          jpegBytes[offset + 7] == 0x00) {
        return Uint8List.sublistView(jpegBytes, offset + 8, segEnd);
      }
      offset = segEnd;
    }
    return null;
  }

  static Endian? _detectEndian(Uint8List tiff) {
    if (tiff.length < 2) return null;
    if (tiff[0] == 0x49 && tiff[1] == 0x49) return Endian.little; // II
    if (tiff[0] == 0x4D && tiff[1] == 0x4D) return Endian.big; // MM
    return null;
  }

  static int _typeSize(int type) {
    switch (type) {
      case _typeByte:
      case _typeAscii:
      case _typeUndefined:
      case 6: // SBYTE
        return 1;
      case _typeShort:
      case 8: // SSHORT
        return 2;
      case _typeLong:
      case 9: // SLONG
      case 11: // FLOAT
        return 4;
      case _typeRational:
      case _typeSRational:
      case 12: // DOUBLE
        return 8;
      default:
        return 1;
    }
  }

  static Map<int, dynamic> _readIfd(
    Uint8List tiff,
    ByteData bd,
    int ifdOffset,
    Endian endian,
  ) {
    final result = <int, dynamic>{};
    if (ifdOffset < 0 || ifdOffset + 2 > tiff.length) return result;
    final count = bd.getUint16(ifdOffset, endian);
    var pos = ifdOffset + 2;

    for (var i = 0; i < count; i++) {
      if (pos + 12 > tiff.length) break;
      final tag = bd.getUint16(pos, endian);
      final type = bd.getUint16(pos + 2, endian);
      final valCount = bd.getUint32(pos + 4, endian);
      final totalBytes = valCount * _typeSize(type);

      if (valCount > 0 && totalBytes <= 65536) {
        int dataOffset;
        if (totalBytes <= 4) {
          dataOffset = pos + 8;
        } else {
          dataOffset = bd.getUint32(pos + 8, endian);
        }

        if (dataOffset >= 0 && dataOffset + totalBytes <= tiff.length) {
          result[tag] = _decodeFieldValue(
            tiff,
            bd,
            type,
            valCount,
            dataOffset,
            endian,
          );
        }
      }

      pos += 12;
    }

    return result;
  }

  static dynamic _decodeFieldValue(
    Uint8List tiff,
    ByteData bd,
    int type,
    int count,
    int offset,
    Endian endian,
  ) {
    switch (type) {
      case _typeAscii:
        final bytes = Uint8List.sublistView(tiff, offset, offset + count);
        final zeroIdx = bytes.indexOf(0);
        final slice = zeroIdx >= 0 ? bytes.sublist(0, zeroIdx) : bytes;
        return utf8.decode(slice, allowMalformed: true);
      case _typeByte:
        if (count == 1) return tiff[offset];
        return Uint8List.sublistView(tiff, offset, offset + count).toList();
      case _typeUndefined:
        return Uint8List.fromList(
          Uint8List.sublistView(tiff, offset, offset + count),
        );
      case _typeShort:
        if (count == 1) return bd.getUint16(offset, endian);
        return [
          for (var i = 0; i < count; i++) bd.getUint16(offset + i * 2, endian),
        ];
      case _typeLong:
        if (count == 1) return bd.getUint32(offset, endian);
        return [
          for (var i = 0; i < count; i++) bd.getUint32(offset + i * 4, endian),
        ];
      case _typeRational:
        return [
          for (var i = 0; i < count; i++)
            _Rational(
              bd.getUint32(offset + i * 8, endian),
              bd.getUint32(offset + i * 8 + 4, endian),
            ),
        ];
      case _typeSRational:
        return [
          for (var i = 0; i < count; i++)
            _Rational(
              bd.getInt32(offset + i * 8, endian),
              bd.getInt32(offset + i * 8 + 4, endian),
            ),
        ];
      default:
        return Uint8List.sublistView(tiff, offset, offset + count).toList();
    }
  }

  static int? _asInt(dynamic v) {
    if (v is int) return v;
    if (v is List && v.isNotEmpty && v.first is int) return v.first as int;
    return null;
  }

  static String _asCleanString(dynamic v) {
    if (v is String) return v.replaceAll('\x00', '').trim();
    return '';
  }

  static String _decodeUserComment(Uint8List raw) {
    if (raw.length >= 8) {
      final prefix = ascii.decode(raw.sublist(0, 5), allowInvalid: true);
      if (prefix == 'ASCII') {
        return utf8
            .decode(raw.sublist(8), allowMalformed: true)
            .replaceAll('\x00', '')
            .trim();
      }
    }
    return utf8.decode(raw, allowMalformed: true).replaceAll('\x00', '').trim();
  }

  static double? _dmsToDeg(dynamic dmsRaw, String ref) {
    if (dmsRaw is! List || dmsRaw.length < 3) return null;
    double? part(dynamic item) {
      if (item is _Rational) return item.toDouble();
      if (item is num) return item.toDouble();
      return null;
    }

    final d = part(dmsRaw[0]);
    final m = part(dmsRaw[1]);
    final s = part(dmsRaw[2]);
    if (d == null || m == null || s == null) return null;
    var deg = d + m / 60.0 + s / 3600.0;
    if (ref.toUpperCase() == 'S' || ref.toUpperCase() == 'W') {
      deg = -deg;
    }
    return deg.isFinite ? deg : null;
  }

  static DateTime? _parseExifDateTime(String s) {
    final m = RegExp(r'^(\d{4}):(\d{2}):(\d{2})\s+(\d{2}):(\d{2}):(\d{2})')
        .firstMatch(s);
    if (m == null) return null;
    return DateTime.tryParse(
      '${m.group(1)}-${m.group(2)}-${m.group(3)}T${m.group(4)}:${m.group(5)}:${m.group(6)}',
    );
  }

  static Map<String, dynamic> _formatIfdDump(
    Map<int, dynamic> ifd,
    Map<int, String> names,
  ) {
    final out = <String, dynamic>{};
    for (final entry in ifd.entries) {
      final key = names[entry.key] ?? '0x${entry.key.toRadixString(16)}';
      final v = entry.value;
      if (v is Uint8List) {
        if (v.length > 64) {
          out[key] = '[Binary ${v.length} bytes]';
        } else {
          out[key] = v.toList();
        }
      } else if (v is List && v.isNotEmpty && v.first is _Rational) {
        out[key] = v.map((e) => (e as _Rational).toString()).toList();
      } else if (v is String && v.length > 140) {
        out[key] = '[Text ${v.length} chars]';
      } else {
        out[key] = v;
      }
    }
    return out;
  }

  // ---------------------------------------------------------------------------
  // Internal TIFF Serialization Helpers
  // ---------------------------------------------------------------------------

  static Uint8List _buildExifTiff(GeoStampProjectState state) {
    const endian = Endian.little;
    final dt = DateTime.tryParse(state.stamp.dateTimeIso) ?? DateTime.now();
    final exifDateStr = _formatExifDate(dt);
    final utc = dt.toUtc();
    final gpsDateStr =
        '${utc.year.toString().padLeft(4, '0')}:${utc.month.toString().padLeft(2, '0')}:${utc.day.toString().padLeft(2, '0')}';

    final make = _sanitizeAscii(state.exif.make);
    final model = _sanitizeAscii(state.exif.model);
    final software = _sanitizeAscii(state.exif.software);
    final comment = _sanitizeAscii(state.exif.userComment);

    // ExifIFD entries
    final exifEntries = <_TiffEntry>[
      _shortEntry(_tagExifVersion, const [0x30, 0x32, 0x33, 0x32], type: _typeUndefined),
      _asciiEntry(_tagDateTimeOriginal, exifDateStr),
      _asciiEntry(_tagDateTimeDigitized, exifDateStr),
    ];

    final expRational = _parseExposureRational(state.exif.exposure);
    if (expRational != null) {
      exifEntries.add(
        _rationalEntry(_tagExposureTime, expRational, endian),
      );
    }

    final fn = double.tryParse(state.exif.fNumber.trim());
    if (fn != null && fn > 0) {
      exifEntries.add(
        _rationalEntry(_tagFNumber, [(fn * 100).round(), 100], endian),
      );
    }

    final iso = int.tryParse(state.exif.iso.trim());
    if (iso != null && iso > 0) {
      exifEntries.add(_u16Entry(_tagIsoSpeedRatings, [iso], endian));
    }

    final fl = double.tryParse(state.exif.focalLength.trim());
    if (fl != null && fl > 0) {
      exifEntries.add(
        _rationalEntry(_tagFocalLength, [(fl * 100).round(), 100], endian),
      );
    }

    if (comment.isNotEmpty) {
      final commentBytes = Uint8List.fromList([
        ...ascii.encode('ASCII\x00\x00\x00'),
        ...ascii.encode(comment),
      ]);
      exifEntries.add(
        _TiffEntry(
          tag: _tagUserComment,
          type: _typeUndefined,
          count: commentBytes.length,
          rawData: commentBytes,
        ),
      );
    }

    // GPSIFD entries
    final lat = state.telemetry.lat;
    final lon = state.telemetry.lon;
    final alt = state.telemetry.alt;
    final compass = ((state.telemetry.compassDeg % 360.0) + 360.0) % 360.0;

    final gpsEntries = <_TiffEntry>[
      _TiffEntry(
        tag: _tagGpsVersionId,
        type: _typeByte,
        count: 4,
        rawData: Uint8List.fromList([2, 2, 0, 0]),
      ),
      _asciiEntry(_tagGpsLatitudeRef, lat >= 0 ? 'N' : 'S'),
      _rationalEntry(_tagGpsLatitude, _degToDmsPairs(lat), endian),
      _asciiEntry(_tagGpsLongitudeRef, lon >= 0 ? 'E' : 'W'),
      _rationalEntry(_tagGpsLongitude, _degToDmsPairs(lon), endian),
      _TiffEntry(
        tag: _tagGpsAltitudeRef,
        type: _typeByte,
        count: 1,
        rawData: Uint8List.fromList([alt < 0 ? 1 : 0]),
      ),
      _rationalEntry(
        _tagGpsAltitude,
        [(alt.abs() * 100).round(), 100],
        endian,
      ),
      _rationalEntry(
        _tagGpsTimeStamp,
        [utc.hour, 1, utc.minute, 1, utc.second, 1],
        endian,
      ),
      _asciiEntry(_tagGpsImgDirectionRef, 'M'),
      _rationalEntry(
        _tagGpsImgDirection,
        [(compass * 100).round(), 100],
        endian,
      ),
      _asciiEntry(_tagGpsDateStamp, gpsDateStr),
    ];

    // IFD0 entries (pointers will be patched once offsets are calculated)
    final ifd0BaseEntries = <_TiffEntry>[
      if (make.isNotEmpty) _asciiEntry(_tagMake, make),
      if (model.isNotEmpty) _asciiEntry(_tagModel, model),
      _u16Entry(_tagOrientation, const [1], endian),
      if (software.isNotEmpty) _asciiEntry(_tagSoftware, software),
      _asciiEntry(_tagDateTime, exifDateStr),
    ];

    // Sort all IFD tables ascending by tag ID (TIFF 6.0 requirement)
    exifEntries.sort((a, b) => a.tag.compareTo(b.tag));
    gpsEntries.sort((a, b) => a.tag.compareTo(b.tag));

    // Layout:
    // 0..7: TIFF Header (II, 0x002A, ifd0Offset = 8)
    // IFD0 (N entries = base + 2 pointers): 2 + N*12 + 4 bytes, plus IFD0 overflow data
    // ExifIFD: 2 + E*12 + 4 bytes, plus Exif overflow data
    // GPSIFD: 2 + G*12 + 4 bytes, plus GPS overflow data
    final ifd0Count = ifd0BaseEntries.length + 2;
    const ifd0Start = 8;
    final ifd0TableSize = 2 + ifd0Count * 12 + 4;
    final ifd0DataStart = ifd0Start + ifd0TableSize;
    var ifd0DataSize = 0;
    for (final e in ifd0BaseEntries) {
      if (e.rawData.length > 4) {
        ifd0DataSize += _alignedEven(e.rawData.length);
      }
    }

    final exifIfdStart = ifd0DataStart + ifd0DataSize;
    final exifTableSize = 2 + exifEntries.length * 12 + 4;
    final exifDataStart = exifIfdStart + exifTableSize;
    var exifDataSize = 0;
    for (final e in exifEntries) {
      if (e.rawData.length > 4) {
        exifDataSize += _alignedEven(e.rawData.length);
      }
    }

    final gpsIfdStart = exifDataStart + exifDataSize;
    final gpsTableSize = 2 + gpsEntries.length * 12 + 4;
    final gpsDataStart = gpsIfdStart + gpsTableSize;
    var gpsDataSize = 0;
    for (final e in gpsEntries) {
      if (e.rawData.length > 4) {
        gpsDataSize += _alignedEven(e.rawData.length);
      }
    }

    final ifd0Entries = <_TiffEntry>[
      ...ifd0BaseEntries,
      _u32Entry(_tagExifIfdPointer, [exifIfdStart], endian),
      _u32Entry(_tagGpsIfdPointer, [gpsIfdStart], endian),
    ]..sort((a, b) => a.tag.compareTo(b.tag));

    final totalSize = gpsDataStart + gpsDataSize;
    final buffer = Uint8List(totalSize);
    final bd = ByteData.sublistView(buffer);

    // TIFF Header
    buffer[0] = 0x49;
    buffer[1] = 0x49;
    bd.setUint16(2, 0x002A, endian);
    bd.setUint32(4, ifd0Start, endian);

    _writeIfdBlock(buffer, bd, ifd0Start, ifd0DataStart, ifd0Entries, endian);
    _writeIfdBlock(buffer, bd, exifIfdStart, exifDataStart, exifEntries, endian);
    _writeIfdBlock(buffer, bd, gpsIfdStart, gpsDataStart, gpsEntries, endian);

    return buffer;
  }

  static void _writeIfdBlock(
    Uint8List buffer,
    ByteData bd,
    int tableStart,
    int dataStart,
    List<_TiffEntry> entries,
    Endian endian,
  ) {
    bd.setUint16(tableStart, entries.length, endian);
    var entryPos = tableStart + 2;
    var dataPos = dataStart;

    for (final entry in entries) {
      bd.setUint16(entryPos, entry.tag, endian);
      bd.setUint16(entryPos + 2, entry.type, endian);
      bd.setUint32(entryPos + 4, entry.count, endian);
      if (entry.rawData.length <= 4) {
        buffer.setRange(entryPos + 8, entryPos + 8 + entry.rawData.length, entry.rawData);
      } else {
        bd.setUint32(entryPos + 8, dataPos, endian);
        buffer.setRange(dataPos, dataPos + entry.rawData.length, entry.rawData);
        dataPos += _alignedEven(entry.rawData.length);
      }
      entryPos += 12;
    }
    // Next IFD offset = 0
    bd.setUint32(entryPos, 0, endian);
  }

  static int _alignedEven(int len) => len.isOdd ? len + 1 : len;

  static _TiffEntry _asciiEntry(int tag, String value) {
    final bytes = Uint8List.fromList([...ascii.encode(value), 0]);
    return _TiffEntry(
      tag: tag,
      type: _typeAscii,
      count: bytes.length,
      rawData: bytes,
    );
  }

  static _TiffEntry _shortEntry(
    int tag,
    List<int> bytes, {
    int type = _typeByte,
  }) {
    final u8 = Uint8List.fromList(bytes);
    return _TiffEntry(tag: tag, type: type, count: u8.length, rawData: u8);
  }

  static _TiffEntry _u16Entry(int tag, List<int> values, Endian endian) {
    final u8 = Uint8List(values.length * 2);
    final bd = ByteData.sublistView(u8);
    for (var i = 0; i < values.length; i++) {
      bd.setUint16(i * 2, values[i].clamp(0, 65535), endian);
    }
    return _TiffEntry(
      tag: tag,
      type: _typeShort,
      count: values.length,
      rawData: u8,
    );
  }

  static _TiffEntry _u32Entry(int tag, List<int> values, Endian endian) {
    final u8 = Uint8List(values.length * 4);
    final bd = ByteData.sublistView(u8);
    for (var i = 0; i < values.length; i++) {
      bd.setUint32(i * 4, values[i], endian);
    }
    return _TiffEntry(
      tag: tag,
      type: _typeLong,
      count: values.length,
      rawData: u8,
    );
  }

  static _TiffEntry _rationalEntry(int tag, List<int> numDenPairs, Endian endian) {
    final count = numDenPairs.length ~/ 2;
    final u8 = Uint8List(count * 8);
    final bd = ByteData.sublistView(u8);
    for (var i = 0; i < count; i++) {
      final num = numDenPairs[i * 2].clamp(0, 0x7FFFFFFF);
      final den = numDenPairs[i * 2 + 1].clamp(1, 0x7FFFFFFF);
      bd.setUint32(i * 8, num, endian);
      bd.setUint32(i * 8 + 4, den, endian);
    }
    return _TiffEntry(
      tag: tag,
      type: _typeRational,
      count: count,
      rawData: u8,
    );
  }

  static List<int> _degToDmsPairs(double deg) {
    final abs = deg.abs();
    var d = abs.floor();
    final mFloat = (abs - d) * 60.0;
    var m = mFloat.floor();
    var s = ((mFloat - m) * 60.0 * 10000.0).round();
    if (s >= 600000) {
      s = 0;
      m += 1;
    }
    if (m >= 60) {
      m = 0;
      d += 1;
    }
    return [d, 1, m, 1, s, 10000];
  }

  static List<int>? _parseExposureRational(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;
    if (s.contains('/')) {
      final parts = s.split('/');
      if (parts.length == 2) {
        final a = double.tryParse(parts[0].trim());
        final b = double.tryParse(parts[1].trim());
        if (a != null && b != null && a > 0 && b > 0) {
          return [a.round(), b.round()];
        }
      }
    } else {
      final v = double.tryParse(s);
      if (v != null && v > 0) {
        return [(v * 10000).round(), 10000];
      }
    }
    return null;
  }

  static String _sanitizeAscii(String value) {
    final buf = StringBuffer();
    for (final code in value.codeUnits) {
      if (code >= 0x20 && code <= 0x7E) {
        buf.writeCharCode(code);
      }
    }
    return buf.toString().trim();
  }

  static String _formatExifDate(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final mo = d.month.toString().padLeft(2, '0');
    final da = d.day.toString().padLeft(2, '0');
    final h = d.hour.toString().padLeft(2, '0');
    final mi = d.minute.toString().padLeft(2, '0');
    final s = d.second.toString().padLeft(2, '0');
    return '$y:$mo:$da $h:$mi:$s';
  }
}

class _Rational {
  final int num;
  final int den;

  const _Rational(this.num, this.den);

  double? toDouble() => den == 0 ? null : num / den;

  @override
  String toString() => '$num/$den';
}

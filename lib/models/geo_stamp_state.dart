import 'dart:convert';

import 'package:flutter/foundation.dart';

enum AppThemeMode { dark, light }

enum StampTemplate { classic, minimal, field }

enum WeatherKind { sun, partly, cloud, rain, night }

enum MapLayerKind { esriSat, osm, cartoDark, googleSat }

enum ExportTarget { jpgExif, pngLossless, jpgPrivacy }

enum InspectorTool { crop, map, stamp, env, exif, settings }

@immutable
class CropRectNorm {
  final double x;
  final double y;
  final double w;
  final double h;

  const CropRectNorm({
    required this.x,
    required this.y,
    required this.w,
    required this.h,
  });

  const CropRectNorm.full()
      : x = 0.0,
        y = 0.0,
        w = 1.0,
        h = 1.0;

  bool get isFull =>
      x <= 0.0005 && y <= 0.0005 && w >= 0.9995 && h >= 0.9995;

  CropRectNorm copyWith({
    double? x,
    double? y,
    double? w,
    double? h,
  }) {
    return CropRectNorm(
      x: (x ?? this.x).clamp(0.0, 1.0).toDouble(),
      y: (y ?? this.y).clamp(0.0, 1.0).toDouble(),
      w: (w ?? this.w).clamp(0.02, 1.0).toDouble(),
      h: (h ?? this.h).clamp(0.02, 1.0).toDouble(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'x': x,
        'y': y,
        'w': w,
        'h': h,
      };

  factory CropRectNorm.fromJson(Map<String, dynamic> json) {
    final x = (json['x'] as num?)?.toDouble() ?? 0.0;
    final y = (json['y'] as num?)?.toDouble() ?? 0.0;
    final w = (json['w'] as num?)?.toDouble() ?? 1.0;
    final h = (json['h'] as num?)?.toDouble() ?? 1.0;
    return CropRectNorm(
      x: x.clamp(0.0, 0.98).toDouble(),
      y: y.clamp(0.0, 0.98).toDouble(),
      w: w.clamp(0.02, 1.0 - x.clamp(0.0, 0.98)).toDouble(),
      h: h.clamp(0.02, 1.0 - y.clamp(0.0, 0.98)).toDouble(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CropRectNorm &&
          x == other.x &&
          y == other.y &&
          w == other.w &&
          h == other.h;

  @override
  int get hashCode => Object.hash(x, y, w, h);
}

@immutable
class ExifFields {
  final String make;
  final String model;
  final String software;
  final String exposure;
  final String fNumber;
  final String iso;
  final String focalLength;
  final String userComment;
  final String rawDump;

  const ExifFields({
    this.make = 'GeoStamp',
    this.model = 'GeoStamp Studio',
    this.software = 'GeoStamp Studio',
    this.exposure = '1/125',
    this.fNumber = '1.8',
    this.iso = '100',
    this.focalLength = '4.7',
    this.userComment = '',
    this.rawDump = 'Upload a JPEG image to inspect its raw EXIF tags.',
  });

  ExifFields copyWith({
    String? make,
    String? model,
    String? software,
    String? exposure,
    String? fNumber,
    String? iso,
    String? focalLength,
    String? userComment,
    String? rawDump,
  }) {
    return ExifFields(
      make: make ?? this.make,
      model: model ?? this.model,
      software: software ?? this.software,
      exposure: exposure ?? this.exposure,
      fNumber: fNumber ?? this.fNumber,
      iso: iso ?? this.iso,
      focalLength: focalLength ?? this.focalLength,
      userComment: userComment ?? this.userComment,
      rawDump: rawDump ?? this.rawDump,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'make': make,
        'model': model,
        'software': software,
        'exposure': exposure,
        'fNumber': fNumber,
        'iso': iso,
        'focalLength': focalLength,
        'userComment': userComment,
      };

  factory ExifFields.fromJson(Map<String, dynamic> json) {
    return ExifFields(
      make: json['make'] as String? ?? 'GeoStamp',
      model: json['model'] as String? ?? 'GeoStamp Studio',
      software: json['software'] as String? ?? 'GeoStamp Studio',
      exposure: json['exposure'] as String? ?? '1/125',
      fNumber: json['fNumber'] as String? ?? '1.8',
      iso: json['iso'] as String? ?? '100',
      focalLength: json['focalLength'] as String? ?? '4.7',
      userComment: json['userComment'] as String? ?? '',
      rawDump: json['rawDump'] as String? ??
          'Upload a JPEG image to inspect its raw EXIF tags.',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExifFields &&
          make == other.make &&
          model == other.model &&
          software == other.software &&
          exposure == other.exposure &&
          fNumber == other.fNumber &&
          iso == other.iso &&
          focalLength == other.focalLength &&
          userComment == other.userComment &&
          rawDump == other.rawDump;

  @override
  int get hashCode => Object.hash(
        make,
        model,
        software,
        exposure,
        fNumber,
        iso,
        focalLength,
        userComment,
        rawDump,
      );
}

@immutable
class TelemetryState {
  final double lat;
  final double lon;
  final double alt;
  final double speedKmh;
  final double compassDeg;
  final double magUt;
  final int? tempC;
  final int? windKmh;
  final int? humidityPct;
  final int? pressureHpa;
  final WeatherKind weather;
  final String addressLine1;
  final String addressLine2;
  final String country;
  final String plusCode;
  final bool autoFetchAddress;
  final bool autoFetchWeather;

  const TelemetryState({
    this.lat = 48.858370,
    this.lon = 2.294481,
    this.alt = 35.0,
    this.speedKmh = 0.0,
    this.compassDeg = 45.0,
    this.magUt = 51.3,
    this.tempC = 19,
    this.windKmh = 6,
    this.humidityPct = 62,
    this.pressureHpa = 1016,
    this.weather = WeatherKind.sun,
    this.addressLine1 = 'Paris, Île-de-France,',
    this.addressLine2 = 'V75V+8Q, Champ de Mars, 5 Av. Anatole France, 75007 Paris',
    this.country = 'France',
    this.plusCode = '8FW4V75V+8Q',
    this.autoFetchAddress = true,
    this.autoFetchWeather = true,
  });

  TelemetryState copyWith({
    double? lat,
    double? lon,
    double? alt,
    double? speedKmh,
    double? compassDeg,
    double? magUt,
    int? tempC,
    int? windKmh,
    int? humidityPct,
    int? pressureHpa,
    WeatherKind? weather,
    String? addressLine1,
    String? addressLine2,
    String? country,
    String? plusCode,
    bool? autoFetchAddress,
    bool? autoFetchWeather,
    bool clearTempC = false,
    bool clearWindKmh = false,
    bool clearHumidityPct = false,
    bool clearPressureHpa = false,
  }) {
    return TelemetryState(
      lat: lat ?? this.lat,
      lon: lon ?? this.lon,
      alt: alt ?? this.alt,
      speedKmh: speedKmh ?? this.speedKmh,
      compassDeg: compassDeg ?? this.compassDeg,
      magUt: magUt ?? this.magUt,
      tempC: clearTempC ? null : (tempC ?? this.tempC),
      windKmh: clearWindKmh ? null : (windKmh ?? this.windKmh),
      humidityPct: clearHumidityPct ? null : (humidityPct ?? this.humidityPct),
      pressureHpa: clearPressureHpa ? null : (pressureHpa ?? this.pressureHpa),
      weather: weather ?? this.weather,
      addressLine1: addressLine1 ?? this.addressLine1,
      addressLine2: addressLine2 ?? this.addressLine2,
      country: country ?? this.country,
      plusCode: plusCode ?? this.plusCode,
      autoFetchAddress: autoFetchAddress ?? this.autoFetchAddress,
      autoFetchWeather: autoFetchWeather ?? this.autoFetchWeather,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'lat': lat,
        'lon': lon,
        'alt': alt,
        'speedKmh': speedKmh,
        'compassDeg': compassDeg,
        'magUt': magUt,
        'tempC': tempC,
        'windKmh': windKmh,
        'humidityPct': humidityPct,
        'pressureHpa': pressureHpa,
        'weather': weather.name,
        'addressLine1': addressLine1,
        'addressLine2': addressLine2,
        'country': country,
        'plusCode': plusCode,
        'autoFetchAddress': autoFetchAddress,
        'autoFetchWeather': autoFetchWeather,
      };

  factory TelemetryState.fromJson(Map<String, dynamic> json) {
    return TelemetryState(
      lat: (json['lat'] as num?)?.toDouble() ?? 48.858370,
      lon: (json['lon'] as num?)?.toDouble() ?? 2.294481,
      alt: (json['alt'] as num?)?.toDouble() ?? 35.0,
      speedKmh: (json['speedKmh'] as num?)?.toDouble() ?? 0.0,
      compassDeg: (json['compassDeg'] as num?)?.toDouble() ?? 45.0,
      magUt: (json['magUt'] as num?)?.toDouble() ?? 51.3,
      tempC: (json['tempC'] as num?)?.round(),
      windKmh: (json['windKmh'] as num?)?.round(),
      humidityPct: (json['humidityPct'] as num?)?.round(),
      pressureHpa: (json['pressureHpa'] as num?)?.round(),
      weather: WeatherKind.values.firstWhere(
        (w) => w.name == json['weather'],
        orElse: () => WeatherKind.sun,
      ),
      addressLine1: json['addressLine1'] as String? ?? 'Paris, Île-de-France,',
      addressLine2: json['addressLine2'] as String? ??
          'V75V+8Q, Champ de Mars, 5 Av. Anatole France, 75007 Paris',
      country: json['country'] as String? ?? 'France',
      plusCode: json['plusCode'] as String? ?? '8FW4V75V+8Q',
      autoFetchAddress: json['autoFetchAddress'] as bool? ?? true,
      autoFetchWeather: json['autoFetchWeather'] as bool? ?? true,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TelemetryState &&
          lat == other.lat &&
          lon == other.lon &&
          alt == other.alt &&
          speedKmh == other.speedKmh &&
          compassDeg == other.compassDeg &&
          magUt == other.magUt &&
          tempC == other.tempC &&
          windKmh == other.windKmh &&
          humidityPct == other.humidityPct &&
          pressureHpa == other.pressureHpa &&
          weather == other.weather &&
          addressLine1 == other.addressLine1 &&
          addressLine2 == other.addressLine2 &&
          country == other.country &&
          plusCode == other.plusCode &&
          autoFetchAddress == other.autoFetchAddress &&
          autoFetchWeather == other.autoFetchWeather;

  @override
  int get hashCode => Object.hash(
        lat,
        lon,
        alt,
        speedKmh,
        compassDeg,
        magUt,
        tempC,
        windKmh,
        humidityPct,
        pressureHpa,
        weather,
        addressLine1,
        addressLine2,
        country,
        plusCode,
        autoFetchAddress,
        autoFetchWeather,
      );
}

@immutable
class StampConfig {
  final bool enabled;
  final bool showMapThumb;
  final bool showTopBadge;
  final bool showCustomIcon;
  final bool showPlusCode;
  final bool showNote;
  final bool showTempCompass;
  final bool showEnvRow;
  final bool showAltitude;
  final bool showRedPin;
  final StampTemplate template;
  final double sizeScale;
  final double opacity;
  final String brandTitle;
  final String mapCornerLabel;
  final String noteText;
  final String customField;
  final String dateTimeIso;
  final Uint8List? customLogoBytes;

  const StampConfig({
    this.enabled = true,
    this.showMapThumb = true,
    this.showTopBadge = true,
    this.showCustomIcon = true,
    this.showPlusCode = true,
    this.showNote = true,
    this.showTempCompass = true,
    this.showEnvRow = true,
    this.showAltitude = true,
    this.showRedPin = true,
    this.template = StampTemplate.classic,
    this.sizeScale = 1.0,
    this.opacity = 0.78,
    this.brandTitle = 'GeoStamp Studio',
    this.mapCornerLabel = 'Google',
    this.noteText = 'Note : Captured with GeoStamp Studio',
    this.customField = '',
    this.dateTimeIso = '',
    this.customLogoBytes,
  });

  StampConfig copyWith({
    bool? enabled,
    bool? showMapThumb,
    bool? showTopBadge,
    bool? showCustomIcon,
    bool? showPlusCode,
    bool? showNote,
    bool? showTempCompass,
    bool? showEnvRow,
    bool? showAltitude,
    bool? showRedPin,
    StampTemplate? template,
    double? sizeScale,
    double? opacity,
    String? brandTitle,
    String? mapCornerLabel,
    String? noteText,
    String? customField,
    String? dateTimeIso,
    Uint8List? customLogoBytes,
    bool clearCustomLogo = false,
  }) {
    return StampConfig(
      enabled: enabled ?? this.enabled,
      showMapThumb: showMapThumb ?? this.showMapThumb,
      showTopBadge: showTopBadge ?? this.showTopBadge,
      showCustomIcon: showCustomIcon ?? this.showCustomIcon,
      showPlusCode: showPlusCode ?? this.showPlusCode,
      showNote: showNote ?? this.showNote,
      showTempCompass: showTempCompass ?? this.showTempCompass,
      showEnvRow: showEnvRow ?? this.showEnvRow,
      showAltitude: showAltitude ?? this.showAltitude,
      showRedPin: showRedPin ?? this.showRedPin,
      template: template ?? this.template,
      sizeScale: (sizeScale ?? this.sizeScale).clamp(0.65, 1.45).toDouble(),
      opacity: (opacity ?? this.opacity).clamp(0.2, 0.98).toDouble(),
      brandTitle: brandTitle ?? this.brandTitle,
      mapCornerLabel: mapCornerLabel ?? this.mapCornerLabel,
      noteText: noteText ?? this.noteText,
      customField: customField ?? this.customField,
      dateTimeIso: dateTimeIso ?? this.dateTimeIso,
      customLogoBytes:
          clearCustomLogo ? null : (customLogoBytes ?? this.customLogoBytes),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'enabled': enabled,
        'showMapThumb': showMapThumb,
        'showTopBadge': showTopBadge,
        'showCustomIcon': showCustomIcon,
        'showPlusCode': showPlusCode,
        'showNote': showNote,
        'showTempCompass': showTempCompass,
        'showEnvRow': showEnvRow,
        'showAltitude': showAltitude,
        'showRedPin': showRedPin,
        'template': template.name,
        'sizeScale': sizeScale,
        'opacity': opacity,
        'brandTitle': brandTitle,
        'mapCornerLabel': mapCornerLabel,
        'noteText': noteText,
        'customField': customField,
        'dateTimeIso': dateTimeIso,
        if (customLogoBytes != null)
          'customLogoBase64': base64Encode(customLogoBytes!),
      };

  factory StampConfig.fromJson(Map<String, dynamic> json) {
    Uint8List? logoBytes;
    final b64 = json['customLogoBase64'] as String?;
    if (b64 != null && b64.isNotEmpty) {
      try {
        logoBytes = base64Decode(b64);
      } catch (_) {}
    }
    return StampConfig(
      enabled: json['enabled'] as bool? ?? true,
      showMapThumb: json['showMapThumb'] as bool? ?? true,
      showTopBadge: json['showTopBadge'] as bool? ?? true,
      showCustomIcon: json['showCustomIcon'] as bool? ?? true,
      showPlusCode: json['showPlusCode'] as bool? ?? true,
      showNote: json['showNote'] as bool? ?? true,
      showTempCompass: json['showTempCompass'] as bool? ?? true,
      showEnvRow: json['showEnvRow'] as bool? ?? true,
      showAltitude: json['showAltitude'] as bool? ?? true,
      showRedPin: json['showRedPin'] as bool? ?? true,
      template: StampTemplate.values.firstWhere(
        (t) => t.name == json['template'],
        orElse: () => StampTemplate.classic,
      ),
      sizeScale: (json['sizeScale'] as num?)?.toDouble() ?? 1.0,
      opacity: (json['opacity'] as num?)?.toDouble() ?? 0.78,
      brandTitle: json['brandTitle'] as String? ?? 'GeoStamp Studio',
      mapCornerLabel: json['mapCornerLabel'] as String? ?? 'Google',
      noteText:
          json['noteText'] as String? ?? 'Note : Captured with GeoStamp Studio',
      customField: json['customField'] as String? ?? '',
      dateTimeIso: json['dateTimeIso'] as String? ?? '',
      customLogoBytes: logoBytes,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StampConfig &&
          enabled == other.enabled &&
          showMapThumb == other.showMapThumb &&
          showTopBadge == other.showTopBadge &&
          showCustomIcon == other.showCustomIcon &&
          showPlusCode == other.showPlusCode &&
          showNote == other.showNote &&
          showTempCompass == other.showTempCompass &&
          showEnvRow == other.showEnvRow &&
          showAltitude == other.showAltitude &&
          showRedPin == other.showRedPin &&
          template == other.template &&
          sizeScale == other.sizeScale &&
          opacity == other.opacity &&
          brandTitle == other.brandTitle &&
          mapCornerLabel == other.mapCornerLabel &&
          noteText == other.noteText &&
          customField == other.customField &&
          dateTimeIso == other.dateTimeIso &&
          listEquals(customLogoBytes, other.customLogoBytes);

  @override
  int get hashCode => Object.hash(
        enabled,
        showMapThumb,
        showTopBadge,
        showCustomIcon,
        showPlusCode,
        showNote,
        showTempCompass,
        showEnvRow,
        showAltitude,
        showRedPin,
        template,
        sizeScale,
        opacity,
        brandTitle,
        mapCornerLabel,
        noteText,
        customField,
        dateTimeIso,
        customLogoBytes?.length,
      );
}

@immutable
class PhotoTransform {
  final int quarterTurns;
  final bool flipH;
  final CropRectNorm crop;
  final double zoom;
  final double panX;
  final double panY;
  final String aspectLabel;

  const PhotoTransform({
    this.quarterTurns = 0,
    this.flipH = false,
    this.crop = const CropRectNorm.full(),
    this.zoom = 1.0,
    this.panX = 0.0,
    this.panY = 0.0,
    this.aspectLabel = 'Free',
  });

  PhotoTransform copyWith({
    int? quarterTurns,
    bool? flipH,
    CropRectNorm? crop,
    double? zoom,
    double? panX,
    double? panY,
    String? aspectLabel,
  }) {
    return PhotoTransform(
      quarterTurns: ((quarterTurns ?? this.quarterTurns) % 4 + 4) % 4,
      flipH: flipH ?? this.flipH,
      crop: crop ?? this.crop,
      zoom: (zoom ?? this.zoom).clamp(1.0, 6.0).toDouble(),
      panX: panX ?? this.panX,
      panY: panY ?? this.panY,
      aspectLabel: aspectLabel ?? this.aspectLabel,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PhotoTransform &&
          quarterTurns == other.quarterTurns &&
          flipH == other.flipH &&
          crop == other.crop &&
          zoom == other.zoom &&
          panX == other.panX &&
          panY == other.panY &&
          aspectLabel == other.aspectLabel;

  @override
  int get hashCode =>
      Object.hash(quarterTurns, flipH, crop, zoom, panX, panY, aspectLabel);
}

@immutable
class AppSettings {
  final AppThemeMode themeMode;
  final MapLayerKind mapLayer;
  final int mapZoom;
  final bool mockSensorsOnWeb;

  const AppSettings({
    this.themeMode = AppThemeMode.dark,
    this.mapLayer = MapLayerKind.esriSat,
    this.mapZoom = 16,
    this.mockSensorsOnWeb = false,
  });

  AppSettings copyWith({
    AppThemeMode? themeMode,
    MapLayerKind? mapLayer,
    int? mapZoom,
    bool? mockSensorsOnWeb,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      mapLayer: mapLayer ?? this.mapLayer,
      mapZoom: (mapZoom ?? this.mapZoom).clamp(2, 19),
      mockSensorsOnWeb: mockSensorsOnWeb ?? this.mockSensorsOnWeb,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'themeMode': themeMode.name,
        'mapLayer': mapLayer.name,
        'mapZoom': mapZoom,
        'mockSensorsOnWeb': mockSensorsOnWeb,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      themeMode: AppThemeMode.values.firstWhere(
        (t) => t.name == json['themeMode'],
        orElse: () => AppThemeMode.dark,
      ),
      mapLayer: MapLayerKind.values.firstWhere(
        (l) => l.name == json['mapLayer'],
        orElse: () => MapLayerKind.esriSat,
      ),
      mapZoom: (json['mapZoom'] as num?)?.toInt().clamp(2, 19) ?? 16,
      mockSensorsOnWeb: json['mockSensorsOnWeb'] as bool? ?? false,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppSettings &&
          themeMode == other.themeMode &&
          mapLayer == other.mapLayer &&
          mapZoom == other.mapZoom &&
          mockSensorsOnWeb == other.mockSensorsOnWeb;

  @override
  int get hashCode => Object.hash(themeMode, mapLayer, mapZoom, mockSensorsOnWeb);
}

@immutable
class GeoStampProjectState {
  final Uint8List? imageBytes;
  final String? imageName;
  final int imageWidth;
  final int imageHeight;
  final TelemetryState telemetry;
  final StampConfig stamp;
  final PhotoTransform transform;
  final ExifFields exif;
  final AppSettings settings;
  final bool cameraMode;
  final String? statusMessage;

  const GeoStampProjectState({
    this.imageBytes,
    this.imageName,
    this.imageWidth = 0,
    this.imageHeight = 0,
    this.telemetry = const TelemetryState(),
    this.stamp = const StampConfig(),
    this.transform = const PhotoTransform(),
    this.exif = const ExifFields(),
    this.settings = const AppSettings(),
    this.cameraMode = false,
    this.statusMessage,
  });

  factory GeoStampProjectState.initial() => GeoStampProjectState(
        stamp: StampConfig(
          dateTimeIso: DateTime.now().toIso8601String(),
        ),
        statusMessage: 'Ready',
      );

  GeoStampProjectState copyWith({
    Uint8List? imageBytes,
    String? imageName,
    int? imageWidth,
    int? imageHeight,
    TelemetryState? telemetry,
    StampConfig? stamp,
    PhotoTransform? transform,
    ExifFields? exif,
    AppSettings? settings,
    bool? cameraMode,
    String? statusMessage,
    bool clearImage = false,
    bool clearStatus = false,
  }) {
    return GeoStampProjectState(
      imageBytes: clearImage ? null : (imageBytes ?? this.imageBytes),
      imageName: clearImage ? null : (imageName ?? this.imageName),
      imageWidth: clearImage ? 0 : (imageWidth ?? this.imageWidth),
      imageHeight: clearImage ? 0 : (imageHeight ?? this.imageHeight),
      telemetry: telemetry ?? this.telemetry,
      stamp: stamp ?? this.stamp,
      transform: transform ?? this.transform,
      exif: exif ?? this.exif,
      settings: settings ?? this.settings,
      cameraMode: cameraMode ?? this.cameraMode,
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
    );
  }

  Map<String, dynamic> toPresetJson() => <String, dynamic>{
        'telemetry': telemetry.toJson(),
        'stamp': stamp.toJson(),
        'exif': exif.toJson(),
        'settings': settings.toJson(),
      };

  GeoStampProjectState applyPresetJson(Map<String, dynamic> json) {
    return copyWith(
      telemetry: json['telemetry'] is Map<String, dynamic>
          ? TelemetryState.fromJson(json['telemetry'] as Map<String, dynamic>)
          : telemetry,
      stamp: json['stamp'] is Map<String, dynamic>
          ? StampConfig.fromJson(json['stamp'] as Map<String, dynamic>)
          : stamp,
      exif: json['exif'] is Map<String, dynamic>
          ? ExifFields.fromJson(json['exif'] as Map<String, dynamic>)
          : exif,
      settings: json['settings'] is Map<String, dynamic>
          ? AppSettings.fromJson(json['settings'] as Map<String, dynamic>)
          : settings,
    );
  }
}

@immutable
class PlaceSearchResult {
  final String label;
  final double lat;
  final double lon;
  final String? subtitle;

  const PlaceSearchResult({
    required this.label,
    required this.lat,
    required this.lon,
    this.subtitle,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlaceSearchResult &&
          label == other.label &&
          lat == other.lat &&
          lon == other.lon &&
          subtitle == other.subtitle;

  @override
  int get hashCode => Object.hash(label, lat, lon, subtitle);
}

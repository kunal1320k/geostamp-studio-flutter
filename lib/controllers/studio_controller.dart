import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/geo_stamp_state.dart';
import '../rendering/stamp_renderer.dart';
import '../services/exif_binary_service.dart';
import '../services/geo_code_service.dart';
import '../services/platform_bridge_service.dart';
import '../services/tile_stitcher_service.dart';
import '../services/weather_mag_service.dart';

/// Central application controller managing [GeoStampProjectState], GPU-cached
/// images (`decodedSource`, `mapThumbImage`, `brandIconImage`, `stampIcons`),
/// debounced geocoding/weather/tile updates, hardware sensor subscriptions,
/// presets, crop/rotate/flip transforms, and full-resolution image exports.
class StudioController extends ChangeNotifier {
  StudioController({
    GeoStampProjectState? initialState,
    GeoCodeService? geoCodeService,
    WeatherMagService? weatherService,
    TileStitcherService? tileStitcher,
    PlatformBridgeService? platformBridge,
    PreferenceService? preferenceService,
    this.skipStartupNetwork = false,
  })  : _state = initialState ?? GeoStampProjectState.initial(),
        _geoCodeService = geoCodeService ?? GeoCodeService(),
        _weatherService = weatherService ?? WeatherMagService(),
        _tileStitcher = tileStitcher ?? TileStitcherService(),
        _platformBridge = platformBridge ?? PlatformBridgeService(),
        _preferenceService = preferenceService ?? PreferenceService();

  final GeoCodeService _geoCodeService;
  final WeatherMagService _weatherService;
  final TileStitcherService _tileStitcher;
  final PlatformBridgeService _platformBridge;
  final PreferenceService _preferenceService;
  final ImagePicker _imagePicker = ImagePicker();
  final bool skipStartupNetwork;

  GeoStampProjectState _state;
  GeoStampProjectState get state => _state;

  InspectorTool _activeTool = InspectorTool.map;
  InspectorTool get activeTool => _activeTool;

  bool _mobileSheetOpen = false;
  bool get mobileSheetOpen => _mobileSheetOpen;

  ui.Image? _decodedSource;
  ui.Image? get decodedSource => _decodedSource;

  ui.Image? _mapThumbImage;
  ui.Image? get mapThumbImage => _mapThumbImage;

  ui.Image? _brandIconImage;
  ui.Image? get brandIconImage => _brandIconImage;

  final Map<String, ui.Image> _stampIcons = <String, ui.Image>{};
  Map<String, ui.Image> get stampIcons => Map.unmodifiable(_stampIcons);

  Uint8List? _originalBytes;
  String? _originalName;

  ExifReadResult? _detectedExif;
  ExifReadResult? get detectedExif => _detectedExif;

  bool _showExifBanner = false;
  bool get showExifBanner => _showExifBanner;

  List<PlaceSearchResult> _searchResults = const <PlaceSearchResult>[];
  List<PlaceSearchResult> get searchResults => _searchResults;

  bool _isSearching = false;
  bool get isSearching => _isSearching;

  bool _isFetchingLocation = false;
  bool get isFetchingLocation => _isFetchingLocation;

  bool _isFetchingEnv = false;
  bool get isFetchingEnv => _isFetchingEnv;

  bool _isExporting = false;
  bool get isExporting => _isExporting;

  String? _toastMessage;
  int _toastNonce = 0;
  String? get toastMessage => _toastMessage;
  int get toastNonce => _toastNonce;

  Timer? _mapThumbDebounce;
  Timer? _geoDebounce;
  Timer? _searchDebounce;
  StreamSubscription<HardwareTelemetrySample>? _sensorSub;

  int _mapThumbSeq = 0;
  int _geoSeq = 0;
  int _decodeSeq = 0;
  bool _initialized = false;
  bool _isDisposed = false;

  static const List<String> _stampIconAssets = <String>[
    'brand-badge',
    'thumb-pin',
    'map-pointer',
    'sun',
    'partly',
    'cloud',
    'rain',
    'night',
    'compass',
    'wind',
    'humidity',
    'pressure',
    'magnetic',
  ];

  /// Initializes icon caches, sample canvas, saved preset, and sensor stream.
  Future<void> initialize() async {
    if (_initialized || _isDisposed) return;
    _initialized = true;

    await _preloadStampIcons();

    if (!skipStartupNetwork) {
      await loadPreset(silent: true);
      if (_state.imageBytes == null) {
        await loadSamplePhoto();
      }
      _startTelemetryStream();
      unawaited(refreshMapThumbnail());
    }
  }

  /// Preloads bundled PNG icons used inside [StampOverlayPainter].
  Future<void> _preloadStampIcons() async {
    for (final name in _stampIconAssets) {
      if (_isDisposed) return;
      try {
        final data = await rootBundle.load('assets/icons/$name.png');
        final bytes = data.buffer.asUint8List();
        final img = await _decodeUiImage(bytes);
        if (img != null && !_isDisposed) {
          _stampIcons[name] = img;
        }
      } catch (_) {
        // Vector fallbacks inside StampOverlayPainter handle missing test assets.
      }
    }
    if (!_isDisposed) notifyListeners();
  }

  /// Generates a crisp 1080x1440 gradient bokeh sample photo for instant preview.
  Future<void> loadSamplePhoto() async {
    final img = await createSampleUiImage(width: 1080, height: 1440);
    if (_isDisposed) {
      img.dispose();
      return;
    }
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    final pngBytes = byteData?.buffer.asUint8List();
    if (_isDisposed) {
      img.dispose();
      return;
    }
    _decodedSource?.dispose();
    _decodedSource = img;
    _originalBytes = pngBytes;
    _originalName = 'sample_canvas.png';
    _detectedExif = null;
    _showExifBanner = false;
    _state = _state.copyWith(
      imageBytes: pngBytes,
      imageName: 'Sample Photo',
      imageWidth: img.width,
      imageHeight: img.height,
      transform: const PhotoTransform(),
      statusMessage: 'Ready • Sample 1080 × 1440 px',
    );
    notifyListeners();
  }

  /// Builds a deterministic sample [ui.Image] matching the web studio canvas.
  static Future<ui.Image> createSampleUiImage({
    int width = 1080,
    int height = 1440,
  }) async {
    final recorder = ui.PictureRecorder();
    final w = width.toDouble();
    final h = height.toDouble();
    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w, h));

    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(w, h),
          const <Color>[
            Color(0xFF93C5FD),
            Color(0xFFA855F7),
            Color(0xFFBE185D),
            Color(0xFF334155),
          ],
          const <double>[0.0, 0.35, 0.7, 1.0],
        ),
    );

    final bokehs = <({double x, double y, double r, Color color})>[
      (x: 0.23, y: 0.26, r: 0.24, color: const Color(0x2EFFFFFF)),
      (x: 0.76, y: 0.43, r: 0.31, color: const Color(0x38F472B6)),
      (x: 0.39, y: 0.64, r: 0.28, color: const Color(0x2938BDF8)),
    ];
    for (final b in bokehs) {
      canvas.drawCircle(
        Offset(w * b.x, h * b.y),
        w * b.r,
        Paint()..color = b.color,
      );
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    picture.dispose();
    return image;
  }

  /// Attaches an externally created [ui.Image] directly (useful in widget tests).
  void setSampleImageForTesting(ui.Image image, {String name = 'Sample Photo'}) {
    _decodedSource = image;
    _state = _state.copyWith(
      imageName: name,
      imageWidth: image.width,
      imageHeight: image.height,
      statusMessage: '$name • ${image.width} × ${image.height} px',
    );
    notifyListeners();
  }

  void _emitToast(String msg) {
    if (_isDisposed) return;
    _toastMessage = msg;
    _toastNonce++;
    notifyListeners();
  }

  void updateStatus(String msg) {
    if (_isDisposed) return;
    _state = _state.copyWith(statusMessage: msg);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Navigation, Tool Tabs & Camera Mode
  // ---------------------------------------------------------------------------

  void selectTool(InspectorTool tool, {bool openMobileSheet = true}) {
    _activeTool = tool;
    if (openMobileSheet) {
      _mobileSheetOpen = true;
    }
    notifyListeners();
  }

  void closeMobileSheet() {
    _mobileSheetOpen = false;
    if (_activeTool == InspectorTool.crop) {
      _activeTool = InspectorTool.map;
    }
    notifyListeners();
  }

  void setCameraMode(bool enabled) {
    if (_state.cameraMode == enabled) return;
    _state = _state.copyWith(cameraMode: enabled);
    if (enabled) {
      _mobileSheetOpen = false;
    }
    notifyListeners();
    _startTelemetryStream();
  }

  // ---------------------------------------------------------------------------
  // Image Upload & Custom Logo
  // ---------------------------------------------------------------------------

  Future<void> pickImageFromFiles() async {
    try {
      final file = await FilePicker.pickFile(type: FileType.image);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        _emitToast('Could not read selected image.');
        return;
      }
      await loadImageBytes(bytes, file.name);
    } catch (e) {
      _emitToast('Image picker failed: $e');
    }
  }

  Future<void> pickImageFromGallery() async {
    try {
      final picked = await _imagePicker.pickImage(source: ImageSource.gallery);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty) return;
      await loadImageBytes(bytes, picked.name);
    } catch (_) {
      await pickImageFromFiles();
    }
  }

  Future<void> loadImageBytes(
    Uint8List bytes,
    String filename, {
    bool isCameraCapture = false,
  }) async {
    final seq = ++_decodeSeq;
    final img = await _decodeUiImage(bytes);
    if (_isDisposed || seq != _decodeSeq) {
      img?.dispose();
      return;
    }
    if (img == null) {
      _emitToast('Unsupported or corrupted image file.');
      return;
    }

    _decodedSource?.dispose();
    _decodedSource = img;
    _originalBytes = bytes;
    _originalName = filename;

    ExifReadResult? exifRes;
    if (!isCameraCapture) {
      exifRes = ExifBinaryService.readExif(bytes);
    }
    _detectedExif = exifRes;
    _showExifBanner = exifRes != null &&
        (exifRes.lat != null || exifRes.dateTimeOriginal != null);

    final nextExif = (exifRes != null && exifRes.hasExif)
        ? exifRes.fields
        : _state.exif.copyWith(
            rawDump: exifRes?.fields.rawDump ?? _state.exif.rawDump,
          );

    _state = _state.copyWith(
      imageBytes: bytes,
      imageName: filename,
      imageWidth: img.width,
      imageHeight: img.height,
      exif: nextExif,
      transform: const PhotoTransform(),
      cameraMode: false,
      statusMessage: '$filename • ${img.width} × ${img.height} px',
    );
    notifyListeners();
    if (isCameraCapture) {
      _emitToast('Captured ${img.width} × ${img.height} px');
    } else if (_showExifBanner) {
      _emitToast('EXIF metadata detected — tap Sync to apply');
    }
  }

  Future<void> applyDetectedExifToProject() async {
    final exif = _detectedExif;
    if (exif == null) return;
    _showExifBanner = false;

    if (exif.dateTimeOriginal != null) {
      _state = _state.copyWith(
        stamp: _state.stamp.copyWith(
          dateTimeIso: exif.dateTimeOriginal!.toIso8601String(),
        ),
      );
    }

    if (exif.lat != null && exif.lon != null) {
      if (exif.alt != null) {
        _state = _state.copyWith(
          telemetry: _state.telemetry.copyWith(alt: exif.alt),
        );
      }
      notifyListeners();
      await updateLocation(
        exif.lat!,
        exif.lon!,
        reverseGeo: true,
        fetchWeather: true,
      );
      _emitToast('Synced map, address & weather from EXIF');
    } else {
      notifyListeners();
      _emitToast('Synced timestamp from EXIF');
    }
  }

  void dismissExifBanner() {
    _showExifBanner = false;
    notifyListeners();
  }

  Future<void> pickCustomLogo() async {
    try {
      final file = await FilePicker.pickFile(type: FileType.image);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return;
      final img = await _decodeUiImage(bytes);
      if (_isDisposed || img == null) {
        img?.dispose();
        return;
      }
      _brandIconImage?.dispose();
      _brandIconImage = img;
      _state = _state.copyWith(
        stamp: _state.stamp.copyWith(customLogoBytes: bytes),
      );
      notifyListeners();
      _emitToast('Custom logo applied');
    } catch (e) {
      _emitToast('Could not load logo: $e');
    }
  }

  void clearCustomLogo() {
    _brandIconImage?.dispose();
    _brandIconImage = null;
    _state = _state.copyWith(
      stamp: _state.stamp.copyWith(clearCustomLogo: true),
    );
    notifyListeners();
    _emitToast('Restored default app icon');
  }

  // ---------------------------------------------------------------------------
  // Crop, Rotate & Flip
  // ---------------------------------------------------------------------------

  void setAspectRatioLabel(String label) {
    final img = _decodedSource;
    final imgW =
        (img?.width ?? (_state.imageWidth > 0 ? _state.imageWidth : 1080))
            .toDouble();
    final imgH =
        (img?.height ?? (_state.imageHeight > 0 ? _state.imageHeight : 1440))
            .toDouble();
    final turns = _state.transform.quarterTurns;
    final orientedW = turns.isOdd ? imgH : imgW;
    final orientedH = turns.isOdd ? imgW : imgH;

    final targetAspect = _parseAspect(label, orientedW, orientedH);
    var nextCrop = _state.transform.crop;
    if (targetAspect != null) {
      final normRatio = targetAspect * (orientedH / math.max(1.0, orientedW));
      final cx = nextCrop.x + nextCrop.w / 2.0;
      final cy = nextCrop.y + nextCrop.h / 2.0;
      var nw = nextCrop.w < 0.2 ? 0.84 : nextCrop.w;
      var nh = nw / normRatio;
      if (nh > 0.92) {
        nh = 0.92;
        nw = nh * normRatio;
      }
      if (nw > 0.92) {
        nw = 0.92;
        nh = nw / normRatio;
      }
      nw = nw.clamp(0.1, 1.0);
      nh = nh.clamp(0.1, 1.0);
      final nx = (cx - nw / 2.0).clamp(0.0, 1.0 - nw);
      final ny = (cy - nh / 2.0).clamp(0.0, 1.0 - nh);
      nextCrop = CropRectNorm(x: nx, y: ny, w: nw, h: nh);
    }

    _state = _state.copyWith(
      transform: _state.transform.copyWith(
        aspectLabel: label,
        crop: nextCrop,
      ),
    );
    notifyListeners();
  }

  void updateCropRect(CropRectNorm crop) {
    _state = _state.copyWith(
      transform: _state.transform.copyWith(crop: crop),
    );
    notifyListeners();
  }

  void rotateLeft() {
    _state = _state.copyWith(
      transform: _state.transform.copyWith(
        quarterTurns: _state.transform.quarterTurns - 1,
        crop: const CropRectNorm.full(),
      ),
    );
    notifyListeners();
  }

  void rotateRight() {
    _state = _state.copyWith(
      transform: _state.transform.copyWith(
        quarterTurns: _state.transform.quarterTurns + 1,
        crop: const CropRectNorm.full(),
      ),
    );
    notifyListeners();
  }

  void flipHorizontal() {
    _state = _state.copyWith(
      transform: _state.transform.copyWith(
        flipH: !_state.transform.flipH,
      ),
    );
    notifyListeners();
  }

  void resetCrop() {
    _state = _state.copyWith(
      transform: const PhotoTransform(),
    );
    notifyListeners();
    _emitToast('Crop & orientation reset');
  }

  Future<void> restoreOriginalPhoto() async {
    if (_originalBytes != null && _originalName != null) {
      final img = await _decodeUiImage(_originalBytes!);
      if (_isDisposed) {
        img?.dispose();
        return;
      }
      if (img != null) {
        _decodedSource?.dispose();
        _decodedSource = img;
      }
    }
    _state = _state.copyWith(transform: const PhotoTransform());
    notifyListeners();
    _emitToast('Restored original photo');
  }

  void setViewportZoom(double zoom) {
    _state = _state.copyWith(
      transform: _state.transform.copyWith(zoom: zoom),
    );
    notifyListeners();
  }

  double? _parseAspect(String label, double orientedW, double orientedH) {
    final norm = label.trim().toLowerCase();
    if (norm.isEmpty || norm == 'free') return null;
    if (norm == 'orig' || norm == 'original') {
      return orientedW / math.max(1.0, orientedH);
    }
    if (norm.contains(':')) {
      final parts = norm.split(':');
      if (parts.length == 2) {
        final a = double.tryParse(parts[0].trim());
        final b = double.tryParse(parts[1].trim());
        if (a != null && b != null && a > 0 && b > 0) return a / b;
      }
    }
    return double.tryParse(norm);
  }

  // ---------------------------------------------------------------------------
  // Map, Geolocation, Search, Weather & Debounced Tile Thumbnail
  // ---------------------------------------------------------------------------

  Future<void> updateLocation(
    double lat,
    double lon, {
    bool? reverseGeo,
    bool? fetchWeather,
  }) async {
    final safeLat =
        double.parse(lat.clamp(-90.0, 90.0).toStringAsFixed(6));
    var normLon = lon;
    while (normLon < -180.0) {
      normLon += 360.0;
    }
    while (normLon >= 180.0) {
      normLon -= 360.0;
    }
    final safeLon = double.parse(normLon.toStringAsFixed(6));
    final plusCode = GeoCodeService.encode(safeLat, safeLon);
    final magUt = WeatherMagService.estimateMagneticFieldUt(
      safeLat,
      safeLon,
      altMeters: _state.telemetry.alt,
    );

    _state = _state.copyWith(
      telemetry: _state.telemetry.copyWith(
        lat: safeLat,
        lon: safeLon,
        plusCode: plusCode,
        magUt: magUt,
      ),
    );
    notifyListeners();

    _scheduleMapThumbRefresh();

    final wantGeo = reverseGeo ?? _state.telemetry.autoFetchAddress;
    final wantWeather = fetchWeather ?? _state.telemetry.autoFetchWeather;
    if ((wantGeo || wantWeather) && !skipStartupNetwork) {
      _geoDebounce?.cancel();
      _geoDebounce = Timer(const Duration(milliseconds: 420), () {
        if (wantGeo) unawaited(reverseGeocodeCurrentLocation());
        if (wantWeather) unawaited(fetchEnvironmentalData());
      });
    }
  }

  void setMapLayer(MapLayerKind layer) {
    if (_state.settings.mapLayer == layer) return;
    _state = _state.copyWith(
      settings: _state.settings.copyWith(mapLayer: layer),
    );
    notifyListeners();
    _scheduleMapThumbRefresh();
  }

  void setMapZoom(int zoom) {
    final clamped = zoom.clamp(2, 19);
    if (_state.settings.mapZoom == clamped) return;
    _state = _state.copyWith(
      settings: _state.settings.copyWith(mapZoom: clamped),
    );
    notifyListeners();
    _scheduleMapThumbRefresh();
  }

  void _scheduleMapThumbRefresh() {
    if (skipStartupNetwork) return;
    _mapThumbDebounce?.cancel();
    _mapThumbDebounce = Timer(const Duration(milliseconds: 350), () {
      unawaited(refreshMapThumbnail());
    });
  }

  Future<void> refreshMapThumbnail() async {
    if (_isDisposed || skipStartupNetwork) return;
    final seq = ++_mapThumbSeq;
    final img = await _tileStitcher.fetchMapThumbnail(
      _state.telemetry.lat,
      _state.telemetry.lon,
      _state.settings.mapZoom,
      _state.settings.mapLayer,
    );
    if (_isDisposed || seq != _mapThumbSeq) {
      img?.dispose();
      return;
    }
    if (img != null) {
      _mapThumbImage?.dispose();
      _mapThumbImage = img;
      notifyListeners();
    }
  }

  void onSearchQueryChanged(String query) {
    _searchDebounce?.cancel();
    final q = query.trim();
    if (q.length < 3) {
      if (_searchResults.isNotEmpty) {
        _searchResults = const <PlaceSearchResult>[];
        notifyListeners();
      }
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 420), () {
      unawaited(searchPlaces(q));
    });
  }

  Future<void> searchPlaces(String query, {bool directJump = false}) async {
    final q = query.trim();
    if (q.isEmpty) {
      _searchResults = const <PlaceSearchResult>[];
      notifyListeners();
      return;
    }

    _isSearching = true;
    notifyListeners();
    try {
      final results = await _geoCodeService.searchPlace(
        q,
        referenceLat: _state.telemetry.lat,
        referenceLon: _state.telemetry.lon,
      );
      if (_isDisposed) return;
      _searchResults = results;
      _isSearching = false;
      if (directJump && results.isNotEmpty) {
        final first = results.first;
        _searchResults = const <PlaceSearchResult>[];
        notifyListeners();
        await updateLocation(
          first.lat,
          first.lon,
          reverseGeo: true,
          fetchWeather: true,
        );
        _emitToast('Moved to ${first.label}');
      } else {
        notifyListeners();
      }
    } catch (_) {
      if (_isDisposed) return;
      _isSearching = false;
      notifyListeners();
      _emitToast('Place search unavailable.');
    }
  }

  Future<void> selectSearchResult(PlaceSearchResult item) async {
    _searchResults = const <PlaceSearchResult>[];
    notifyListeners();
    await updateLocation(
      item.lat,
      item.lon,
      reverseGeo: true,
      fetchWeather: true,
    );
    _emitToast('Selected ${item.label}');
  }

  void clearSearchResults() {
    if (_searchResults.isEmpty) return;
    _searchResults = const <PlaceSearchResult>[];
    notifyListeners();
  }

  Future<void> locateMe() async {
    if (_isFetchingLocation) return;
    _isFetchingLocation = true;
    updateStatus('Acquiring GPS location...');
    try {
      final fix = await _platformBridge.fetchCurrentLocation(
        allowIpFallback: true,
      );
      if (_isDisposed) return;
      if (fix == null) {
        updateStatus('Location unavailable — click map or enter coordinates');
        _emitToast('Location unavailable on this device.');
        return;
      }

      _state = _state.copyWith(
        telemetry: _state.telemetry.copyWith(
          alt: fix.alt ?? _state.telemetry.alt,
          compassDeg: fix.headingDeg ?? _state.telemetry.compassDeg,
          speedKmh: fix.speedKmh ?? _state.telemetry.speedKmh,
        ),
      );
      await updateLocation(
        fix.lat,
        fix.lon,
        reverseGeo: true,
        fetchWeather: true,
      );
      if (!_isDisposed) {
        updateStatus(
          fix.isApproximate
              ? 'Approximate location (${fix.source})'
              : 'GPS locked (${fix.source})',
        );
        _emitToast(
          fix.isApproximate
              ? 'Approximate IP location applied (${fix.source})'
              : 'GPS locked (${fix.source})',
        );
      }
    } finally {
      _isFetchingLocation = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<void> reverseGeocodeCurrentLocation() async {
    if (_isDisposed) return;
    final seq = ++_geoSeq;
    updateStatus('Fetching address...');
    final res = await _geoCodeService.reverseGeocode(
      _state.telemetry.lat,
      _state.telemetry.lon,
    );
    if (_isDisposed || seq != _geoSeq) return;
    if (res != null) {
      _state = _state.copyWith(
        telemetry: _state.telemetry.copyWith(
          addressLine1: res.addressLine1,
          addressLine2: res.addressLine2,
          country: res.country,
          plusCode: res.plusCode,
        ),
        statusMessage: 'Address updated',
      );
      notifyListeners();
    } else {
      updateStatus('Address lookup unavailable — manual edit active');
    }
  }

  Future<void> fetchEnvironmentalData() async {
    if (_isFetchingEnv || _isDisposed) return;
    _isFetchingEnv = true;
    updateStatus('Syncing weather & elevation...');
    try {
      final targetDate = DateTime.tryParse(_state.stamp.dateTimeIso);
      final res = await _weatherService.fetchWeatherAndElevation(
        _state.telemetry.lat,
        _state.telemetry.lon,
        targetDate: targetDate,
      );
      if (_isDisposed) return;
      _state = _state.copyWith(
        telemetry: _state.telemetry.copyWith(
          tempC: res.tempC ?? _state.telemetry.tempC,
          windKmh: res.windKmh ?? _state.telemetry.windKmh,
          humidityPct: res.humidityPct ?? _state.telemetry.humidityPct,
          pressureHpa: res.pressureHpa ?? _state.telemetry.pressureHpa,
          weather: res.weather ?? _state.telemetry.weather,
          alt: res.elevationM ?? _state.telemetry.alt,
          magUt: res.magUt,
        ),
        statusMessage: 'Environmental telemetry synced',
      );
      notifyListeners();
      _emitToast('Telemetry synced from Open-Meteo');
    } catch (_) {
      if (!_isDisposed) {
        updateStatus('Weather sync unavailable — manual values active');
        _emitToast('Weather API unreachable; using manual values.');
      }
    } finally {
      _isFetchingEnv = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Telemetry, Stamp, EXIF & Settings Mutators
  // ---------------------------------------------------------------------------

  void updateTelemetry(TelemetryState Function(TelemetryState) transform) {
    _state = _state.copyWith(telemetry: transform(_state.telemetry));
    notifyListeners();
  }

  void updateStamp(StampConfig Function(StampConfig) transform) {
    _state = _state.copyWith(stamp: transform(_state.stamp));
    notifyListeners();
  }

  void syncTimestampNow() {
    _state = _state.copyWith(
      stamp: _state.stamp.copyWith(
        dateTimeIso: DateTime.now().toIso8601String(),
      ),
    );
    notifyListeners();
    _emitToast('Timestamp synced to now');
  }

  void updateExif(ExifFields Function(ExifFields) transform) {
    _state = _state.copyWith(exif: transform(_state.exif));
    notifyListeners();
  }

  void clearExifFields() {
    _state = _state.copyWith(
      exif: ExifFields(
        make: '',
        model: '',
        software: '',
        exposure: '',
        fNumber: '',
        iso: '',
        focalLength: '',
        userComment: '',
        rawDump: _state.exif.rawDump,
      ),
    );
    notifyListeners();
    _emitToast('EXIF fields cleared');
  }

  void setThemeMode(AppThemeMode mode) {
    if (_state.settings.themeMode == mode) return;
    _state = _state.copyWith(
      settings: _state.settings.copyWith(themeMode: mode),
    );
    notifyListeners();
  }

  void setMockSensorsOnWeb(bool enabled) {
    if (_state.settings.mockSensorsOnWeb == enabled) return;
    _state = _state.copyWith(
      settings: _state.settings.copyWith(mockSensorsOnWeb: enabled),
    );
    notifyListeners();
    _startTelemetryStream();
  }

  void _startTelemetryStream() {
    _sensorSub?.cancel();
    if (_isDisposed || skipStartupNetwork) return;
    _sensorSub = _platformBridge
        .telemetryStream(
          mockOnWeb: _state.settings.mockSensorsOnWeb,
          baseLat: _state.telemetry.lat,
          baseLon: _state.telemetry.lon,
          baseAlt: _state.telemetry.alt,
        )
        .listen((sample) {
      if (_isDisposed) return;
      final shouldApplyLive =
          _state.cameraMode || _state.settings.mockSensorsOnWeb;
      if (!shouldApplyLive) return;
      _state = _state.copyWith(
        telemetry: _state.telemetry.copyWith(
          compassDeg: sample.compassDeg ?? _state.telemetry.compassDeg,
          magUt: sample.magUt ?? _state.telemetry.magUt,
          pressureHpa: sample.pressureHpa ?? _state.telemetry.pressureHpa,
        ),
      );
      notifyListeners();
    }, onError: (_) {});
  }

  // ---------------------------------------------------------------------------
  // Presets & Export
  // ---------------------------------------------------------------------------

  Future<void> savePreset() async {
    final ok = await _preferenceService.savePreset(_state);
    _emitToast(ok ? 'Preset saved locally' : 'Could not save preset');
  }

  Future<void> loadPreset({bool silent = false}) async {
    final json = await _preferenceService.loadPreset();
    if (_isDisposed) return;
    if (json == null) {
      if (!silent) _emitToast('No saved preset found');
      return;
    }
    _state = _state.applyPresetJson(json);
    final logoBytes = _state.stamp.customLogoBytes;
    if (logoBytes != null && logoBytes.isNotEmpty) {
      final img = await _decodeUiImage(logoBytes);
      if (!_isDisposed && img != null) {
        _brandIconImage?.dispose();
        _brandIconImage = img;
      }
    }
    if (_isDisposed) return;
    notifyListeners();
    _startTelemetryStream();
    unawaited(refreshMapThumbnail());
    if (!silent) _emitToast('Preset loaded');
  }

  Future<void> resetPresetAndDefaults() async {
    await _preferenceService.clearPreset();
    if (_isDisposed) return;
    _brandIconImage?.dispose();
    _brandIconImage = null;
    final fresh = GeoStampProjectState.initial();
    _state = fresh.copyWith(
      imageBytes: _state.imageBytes,
      imageName: _state.imageName,
      imageWidth: _state.imageWidth,
      imageHeight: _state.imageHeight,
    );
    notifyListeners();
    _startTelemetryStream();
    unawaited(refreshMapThumbnail());
    _emitToast('Reset all settings to defaults');
  }

  Future<SaveImageResult> exportPhoto(ExportTarget target) async {
    if (_isExporting) {
      return const SaveImageResult(
        saved: false,
        message: 'Export already in progress.',
      );
    }
    _isExporting = true;
    updateStatus('Rendering full-resolution export...');
    try {
      final bytes = await composeAndEncodeExport(
        state: _state,
        decodedSource: _decodedSource,
        mapThumbImage: _mapThumbImage,
        brandIconImage: _brandIconImage,
        stampIcons: _stampIcons,
        target: target,
      );
      final ts = DateTime.now()
          .toIso8601String()
          .replaceAll(RegExp(r'[:.]'), '-')
          .substring(0, 19);
      final isPng = target == ExportTarget.pngLossless;
      final ext = isPng ? 'png' : 'jpg';
      final mime = isPng ? 'image/png' : 'image/jpeg';
      final filename = 'GeoStamp_${target.name}_$ts.$ext';

      final res = await _platformBridge.saveImageBytes(bytes, filename, mime);
      if (!_isDisposed) {
        updateStatus(res.message);
        _emitToast(res.message);
      }
      return res;
    } catch (e) {
      final res = SaveImageResult(
        saved: false,
        message: 'Export failed: $e',
      );
      if (!_isDisposed) {
        updateStatus(res.message);
        _emitToast(res.message);
      }
      return res;
    } finally {
      _isExporting = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<ui.Image?> _decodeUiImage(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      return frame.image;
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _mapThumbDebounce?.cancel();
    _geoDebounce?.cancel();
    _searchDebounce?.cancel();
    _sensorSub?.cancel();
    _decodedSource?.dispose();
    _mapThumbImage?.dispose();
    _brandIconImage?.dispose();
    for (final img in _stampIcons.values) {
      img.dispose();
    }
    _stampIcons.clear();
    _platformBridge.dispose();
    super.dispose();
  }
}

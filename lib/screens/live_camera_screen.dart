import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';

import '../controllers/studio_controller.dart';
import '../rendering/stamp_renderer.dart';
import '../theme/app_theme.dart';
import '../widgets/app_icon_badge.dart';

/// Live Geo Camera viewfinder with 2Hz [StampOverlayPainter] HUD, 1x/2x zoom,
/// exposure/brightness slider, camera flip, gallery fallback, and graceful
/// simulated viewfinder fallback when no hardware camera is available.
class LiveCameraScreen extends StatefulWidget {
  const LiveCameraScreen({
    super.key,
    required this.controller,
    this.onClose,
  });

  final StudioController controller;
  final VoidCallback? onClose;

  @override
  State<LiveCameraScreen> createState() => _LiveCameraScreenState();
}

class _LiveCameraScreenState extends State<LiveCameraScreen>
    with WidgetsBindingObserver {
  List<CameraDescription> _cameras = const <CameraDescription>[];
  CameraController? _camController;
  int _cameraIndex = 0;
  bool _initializing = true;
  bool _usingMockViewfinder = false;
  String? _cameraStatusNote;
  double _zoom = 1.0;
  double _brightness = 1.0; // 0.5..1.7
  bool _isCapturing = false;
  Timer? _hudTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
    // 2Hz live stamp timestamp & HUD refresh
    _hudTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!mounted) return;
      widget.controller.updateStamp(
        (s) => s.copyWith(dateTimeIso: DateTime.now().toIso8601String()),
      );
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final cam = _camController;
    if (cam == null || !cam.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      unawaited(cam.dispose());
      _camController = null;
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_startCameraAt(_cameraIndex));
    }
  }

  Future<void> _initCamera() async {
    setState(() {
      _initializing = true;
      _usingMockViewfinder = false;
      _cameraStatusNote = null;
    });
    try {
      final cams = await availableCameras();
      if (!mounted) return;
      if (cams.isEmpty) {
        setState(() {
          _cameras = const <CameraDescription>[];
          _initializing = false;
          _usingMockViewfinder = true;
          _cameraStatusNote = 'Demo Viewfinder (no webcam detected)';
        });
        return;
      }
      _cameras = cams;
      final backIdx = cams.indexWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
      );
      _cameraIndex = backIdx >= 0 ? backIdx : 0;
      await _startCameraAt(_cameraIndex);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _usingMockViewfinder = true;
        _cameraStatusNote = 'Demo Viewfinder (camera unavailable)';
      });
    }
  }

  Future<void> _startCameraAt(int index) async {
    final previous = _camController;
    _camController = null;
    if (previous != null) {
      await previous.dispose();
    }
    if (_cameras.isEmpty) return;

    final desc = _cameras[index % _cameras.length];
    final next = CameraController(
      desc,
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );
    try {
      await next.initialize();
      if (!mounted) {
        await next.dispose();
        return;
      }
      setState(() {
        _camController = next;
        _initializing = false;
        _usingMockViewfinder = false;
        _cameraStatusNote = null;
      });
      await _applyHardwareZoomAndExposure();
    } catch (_) {
      await next.dispose();
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _usingMockViewfinder = true;
        _cameraStatusNote = 'Demo Viewfinder (permission denied or busy)';
      });
    }
  }

  Future<void> _applyHardwareZoomAndExposure() async {
    final cam = _camController;
    if (cam == null || !cam.value.isInitialized) return;
    try {
      final minZ = await cam.getMinZoomLevel();
      final maxZ = await cam.getMaxZoomLevel();
      await cam.setZoomLevel(_zoom.clamp(minZ, maxZ));
    } catch (_) {}
    try {
      final minE = await cam.getMinExposureOffset();
      final maxE = await cam.getMaxExposureOffset();
      final norm = ((_brightness - 1.0) / 0.7).clamp(-1.0, 1.0);
      final target = norm >= 0 ? norm * maxE : -norm * minE;
      await cam.setExposureOffset(target.clamp(minE, maxE));
    } catch (_) {}
  }

  Future<void> _flipCamera() async {
    if (_cameras.length <= 1) {
      setState(() {
        _cameraStatusNote = _usingMockViewfinder
            ? 'Demo Viewfinder (switched lens simulation)'
            : 'Single camera available';
      });
      return;
    }
    _cameraIndex = (_cameraIndex + 1) % _cameras.length;
    setState(() => _initializing = true);
    await _startCameraAt(_cameraIndex);
  }

  Future<void> _setZoom(double z) async {
    setState(() => _zoom = z);
    await _applyHardwareZoomAndExposure();
  }

  Future<void> _setBrightness(double val) async {
    setState(() => _brightness = val);
    await _applyHardwareZoomAndExposure();
  }

  Future<void> _capturePhoto() async {
    if (_isCapturing) return;
    setState(() => _isCapturing = true);
    try {
      widget.controller.updateStamp(
        (s) => s.copyWith(dateTimeIso: DateTime.now().toIso8601String()),
      );
      final ts = DateTime.now().millisecondsSinceEpoch;
      final cam = _camController;
      if (cam != null && cam.value.isInitialized && !_usingMockViewfinder) {
        final file = await cam.takePicture();
        final bytes = await file.readAsBytes();
        if (bytes.isNotEmpty) {
          await widget.controller.loadImageBytes(
            bytes,
            'Cam_$ts.jpg',
            isCameraCapture: true,
          );
          _exitCamera();
          return;
        }
      }

      // Demo viewfinder capture fallback (renders crisp 1080x1440 scene)
      final demoBytes = await _renderMockCaptureBytes();
      if (demoBytes != null) {
        await widget.controller.loadImageBytes(
          demoBytes,
          'GeoCam_Demo_$ts.png',
          isCameraCapture: true,
        );
        _exitCamera();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Capture failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isCapturing = false);
    }
  }

  Future<Uint8List?> _renderMockCaptureBytes() async {
    const w = 1080;
    const h = 1440;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    );
    _paintMockScene(canvas, Size(w.toDouble(), h.toDouble()), _brightness, _zoom);
    final picture = recorder.endRecording();
    final img = await picture.toImage(w, h);
    picture.dispose();
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    return bd?.buffer.asUint8List();
  }

  void _exitCamera() {
    if (widget.onClose != null) {
      widget.onClose!.call();
    } else {
      widget.controller.setCameraMode(false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hudTimer?.cancel();
    _camController?.dispose();
    super.dispose();
  }

  static String _cardinal(double deg) {
    const dirs = <String>['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    final norm = ((deg % 360.0) + 360.0) % 360.0;
    return dirs[(norm / 45.0).round() % 8];
  }

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final st = widget.controller.state;
        final tel = st.telemetry;
        final heading = tel.compassDeg.round();

        return Material(
          color: Colors.black,
          child: SafeArea(
            child: Column(
              children: [
                // Top camera bar
                Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  color: const Color(0xD9090812),
                  child: Row(
                    children: [
                      _CamActionChip(
                        iconName: 'back',
                        fallbackIcon: Icons.arrow_back_rounded,
                        label: 'Editor',
                        onTap: _exitCamera,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              const AppIconBadge(
                                iconName: 'cam-gps',
                                size: 15,
                                fallbackIcon: Icons.gps_fixed,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                '${tel.lat.toStringAsFixed(4)}, ${tel.lon.toStringAsFixed(4)}',
                                style: const TextStyle(
                                  color: Color(0xFFDDD6FE),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 10),
                              const AppIconBadge(
                                iconName: 'cam-compass',
                                size: 15,
                                fallbackIcon: Icons.explore,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                '$heading° ${_cardinal(tel.compassDeg)}',
                                style: const TextStyle(
                                  color: Color(0xFFA69EC9),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _CamActionChip(
                        iconName: 'cam-gps',
                        fallbackIcon: Icons.my_location,
                        label: 'GPS',
                        onTap: widget.controller.locateMe,
                      ),
                      const SizedBox(width: 6),
                      _CamActionChip(
                        iconName: 'flip-camera',
                        fallbackIcon: Icons.cameraswitch_rounded,
                        label: 'Flip',
                        onTap: _flipCamera,
                      ),
                    ],
                  ),
                ),

                // Center viewfinder + brightness slider + 2Hz stamp overlay
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _buildViewfinderLayer(),
                      // 2Hz Live Stamp Overlay HUD
                      IgnorePointer(
                        child: CustomPaint(
                          painter: StampOverlayPainter(
                            state: st,
                            mapThumbImage: widget.controller.mapThumbImage,
                            brandIconImage: widget.controller.brandIconImage,
                            stampIcons: widget.controller.stampIcons,
                          ),
                        ),
                      ),
                      if (_cameraStatusNote != null)
                        Positioned(
                          top: 10,
                          left: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xB8090812),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: c.borderStrong),
                            ),
                            child: Text(
                              _cameraStatusNote!,
                              style: const TextStyle(
                                color: Color(0xFFE9D5FF),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      // Vertical exposure / brightness pill on right edge
                      Positioned(
                        right: 12,
                        top: 0,
                        bottom: 0,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0x88090812),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: const Color(0x33C4B5FD),
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const AppIconBadge(
                                  iconName: 'brightness',
                                  size: 16,
                                  fallbackIcon: Icons.brightness_6,
                                ),
                                SizedBox(
                                  height: 130,
                                  child: RotatedBox(
                                    quarterTurns: 3,
                                    child: Slider(
                                      min: 0.5,
                                      max: 1.7,
                                      value: _brightness,
                                      onChanged: _setBrightness,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${((_brightness - 1.0) * 10).round()}',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Bottom camera controls
                Container(
                  color: Colors.black,
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _ZoomPill(
                            label: '1x',
                            active: (_zoom - 1.0).abs() < 0.1,
                            onTap: () => _setZoom(1.0),
                          ),
                          const SizedBox(width: 10),
                          _ZoomPill(
                            label: '2x',
                            active: (_zoom - 2.0).abs() < 0.1,
                            onTap: () => _setZoom(2.0),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _CamActionChip(
                            iconName: 'gallery',
                            fallbackIcon: Icons.photo_library_outlined,
                            label: 'Gallery',
                            onTap: widget.controller.pickImageFromGallery,
                          ),
                          GestureDetector(
                            onTap: _isCapturing ? null : _capturePhoto,
                            child: Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white,
                                border: Border.all(
                                  color: Colors.black,
                                  width: 4,
                                ),
                                boxShadow: const <BoxShadow>[
                                  BoxShadow(
                                    color: Colors.white,
                                    spreadRadius: 2.5,
                                  ),
                                ],
                              ),
                              child: _isCapturing
                                  ? const Padding(
                                      padding: EdgeInsets.all(16),
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                          _CamActionChip(
                            iconName: 'sync-weather',
                            fallbackIcon: Icons.cloud_sync_outlined,
                            label: 'Sync Env',
                            onTap: widget.controller.fetchEnvironmentalData,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildViewfinderLayer() {
    if (_initializing) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFFA78BFA)),
      );
    }

    final brightnessDelta = (_brightness - 1.0).clamp(-0.5, 0.7);
    final colorFilter = ColorFilter.matrix(<double>[
      _brightness, 0, 0, 0, brightnessDelta * 25,
      0, _brightness, 0, 0, brightnessDelta * 25,
      0, 0, _brightness, 0, brightnessDelta * 25,
      0, 0, 0, 1, 0,
    ]);

    final cam = _camController;
    if (cam != null && cam.value.isInitialized && !_usingMockViewfinder) {
      return ClipRect(
        child: Transform.scale(
          scale: _zoom,
          child: ColorFiltered(
            colorFilter: colorFilter,
            child: Center(child: CameraPreview(cam)),
          ),
        ),
      );
    }

    return CustomPaint(
      painter: _MockViewfinderPainter(
        brightness: _brightness,
        zoom: _zoom,
      ),
    );
  }
}

void _paintMockScene(
  Canvas canvas,
  Size size,
  double brightness,
  double zoom,
) {
  canvas.save();
  canvas.translate(size.width / 2, size.height / 2);
  canvas.scale(zoom);
  canvas.translate(-size.width / 2, -size.height / 2);

  final rect = Offset.zero & size;
  canvas.drawRect(
    rect,
    Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(size.width, size.height),
        const <Color>[
          Color(0xFF1D2442),
          Color(0xFF3B1F5C),
          Color(0xFF111827),
        ],
        const <double>[0.0, 0.55, 1.0],
      ),
  );

  // Subtle horizon / mountain silhouettes for realistic viewfinder framing
  final ridge = Path()
    ..moveTo(0, size.height * 0.62)
    ..lineTo(size.width * 0.24, size.height * 0.48)
    ..lineTo(size.width * 0.48, size.height * 0.56)
    ..lineTo(size.width * 0.74, size.height * 0.42)
    ..lineTo(size.width, size.height * 0.54)
    ..lineTo(size.width, size.height)
    ..lineTo(0, size.height)
    ..close();
  canvas.drawPath(ridge, Paint()..color = const Color(0x660F172A));

  // Viewfinder reticle
  final center = size.center(Offset.zero);
  final reticlePaint = Paint()
    ..color = const Color(0x66C4B5FD)
    ..style = PaintingStyle.stroke
    ..strokeWidth = math.max(1.2, size.width * 0.002);
  canvas.drawCircle(center, size.shortestSide * 0.09, reticlePaint);
  canvas.drawLine(
    Offset(center.dx - 18, center.dy),
    Offset(center.dx + 18, center.dy),
    reticlePaint,
  );
  canvas.drawLine(
    Offset(center.dx, center.dy - 18),
    Offset(center.dx, center.dy + 18),
    reticlePaint,
  );
  canvas.restore();

  if ((brightness - 1.0).abs() > 0.02) {
    final overlayAlpha =
        ((brightness - 1.0).abs() * 0.45).clamp(0.0, 0.45);
    canvas.drawRect(
      rect,
      Paint()
        ..color = (brightness > 1.0 ? Colors.white : Colors.black)
            .withValues(alpha: overlayAlpha),
    );
  }
}

class _MockViewfinderPainter extends CustomPainter {
  const _MockViewfinderPainter({
    required this.brightness,
    required this.zoom,
  });

  final double brightness;
  final double zoom;

  @override
  void paint(Canvas canvas, Size size) {
    _paintMockScene(canvas, size, brightness, zoom);
  }

  @override
  bool shouldRepaint(covariant _MockViewfinderPainter oldDelegate) {
    return oldDelegate.brightness != brightness || oldDelegate.zoom != zoom;
  }
}

class _CamActionChip extends StatelessWidget {
  const _CamActionChip({
    required this.iconName,
    required this.fallbackIcon,
    required this.label,
    required this.onTap,
  });

  final String iconName;
  final IconData fallbackIcon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF18152B),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: Color(0x3DC4B5FD)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIconBadge(
                iconName: iconName,
                size: 14,
                fallbackIcon: fallbackIcon,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: const TextStyle(
                  color: Color(0xFFF4F1FF),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ZoomPill extends StatelessWidget {
  const _ZoomPill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active ? const Color(0xFFA78BFA) : const Color(0x1FFFFFFF),
          border: Border.all(
            color: active ? const Color(0xFFA78BFA) : const Color(0x33FFFFFF),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? const Color(0xFF090812) : Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

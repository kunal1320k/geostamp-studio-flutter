import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../models/geo_stamp_state.dart';
import '../theme/lucide_icons.dart';

/// Interactive geolocation map powered by [FlutterMap] with Esri Satellite,
/// OpenStreetMap, Carto Dark, and Google Satellite layers, tap-to-place pin,
/// draggable centered custom `map-pointer.png` marker, and zoom `+`/`-`
/// overlay controls.
class InteractiveGeoMap extends StatefulWidget {
  const InteractiveGeoMap({
    super.key,
    required this.lat,
    required this.lon,
    required this.layer,
    this.zoom = 16,
    required this.onLocationChanged,
    this.onZoomChanged,
    this.height = 240,
    this.borderRadius = 12.0,
    this.centerOnTap = false,
  });

  final double lat;
  final double lon;
  final MapLayerKind layer;
  final int zoom;
  final void Function(double lat, double lon) onLocationChanged;
  final ValueChanged<int>? onZoomChanged;
  final double? height;
  final double borderRadius;
  final bool centerOnTap;

  static String tileUrlForLayer(MapLayerKind layer) {
    switch (layer) {
      case MapLayerKind.esriSat:
        return 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}';
      case MapLayerKind.osm:
        return 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
      case MapLayerKind.cartoDark:
        return 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}.png';
      case MapLayerKind.googleSat:
        return 'https://mt1.google.com/vt/lyrs=y&x={x}&y={y}&z={z}';
    }
  }

  static List<String> subdomainsForLayer(MapLayerKind layer) {
    if (layer == MapLayerKind.cartoDark) {
      return const ['a', 'b', 'c', 'd'];
    }
    return const [];
  }

  @override
  State<InteractiveGeoMap> createState() => _InteractiveGeoMapState();
}

class _InteractiveGeoMapState extends State<InteractiveGeoMap> {
  late final MapController _mapController;
  bool _mapReady = false;
  LatLng? _draggingPoint;
  Offset? _dragScreenOffset;
  LatLng? _lastEmittedFromWidget;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant InteractiveGeoMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_mapReady) return;

    final coordsChanged = (oldWidget.lat - widget.lat).abs() > 1e-6 ||
        (oldWidget.lon - widget.lon).abs() > 1e-6;
    final zoomChanged = oldWidget.zoom != widget.zoom;

    if (coordsChanged || zoomChanged) {
      final matchesLocalGesture = _lastEmittedFromWidget != null &&
          (_lastEmittedFromWidget!.latitude - widget.lat).abs() < 1e-6 &&
          (_lastEmittedFromWidget!.longitude - widget.lon).abs() < 1e-6;
      if (!matchesLocalGesture || zoomChanged) {
        final target = LatLng(
          _clampLat(widget.lat),
          _normalizeLon(widget.lon),
        );
        final currentZoom = _mapController.camera.zoom;
        final nextZoom =
            zoomChanged ? widget.zoom.toDouble().clamp(2.0, 19.0) : currentZoom;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _mapController.move(target, nextZoom);
        });
      }
      _lastEmittedFromWidget = null;
    }
  }

  static double _clampLat(double lat) => lat.clamp(-85.051128, 85.051128);

  static double _normalizeLon(double lon) {
    var v = lon;
    while (v < -180.0) {
      v += 360.0;
    }
    while (v > 180.0) {
      v -= 360.0;
    }
    return v;
  }

  void _emitLocation(LatLng point, {bool recenter = false}) {
    final safe = LatLng(
      double.parse(_clampLat(point.latitude).toStringAsFixed(6)),
      double.parse(_normalizeLon(point.longitude).toStringAsFixed(6)),
    );
    _lastEmittedFromWidget = safe;
    widget.onLocationChanged(safe.latitude, safe.longitude);
    if (recenter && _mapReady) {
      _mapController.move(safe, _mapController.camera.zoom);
    }
  }

  void _stepZoom(int delta) {
    if (!_mapReady) return;
    final current = _mapController.camera.zoom;
    final next = (current + delta).clamp(2.0, 19.0);
    _mapController.move(_mapController.camera.center, next);
    widget.onZoomChanged?.call(next.round());
  }

  void _recenterToPin() {
    if (!_mapReady) return;
    _mapController.move(
      LatLng(_clampLat(widget.lat), _normalizeLon(widget.lon)),
      _mapController.camera.zoom,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final pinPoint = _draggingPoint ??
        LatLng(_clampLat(widget.lat), _normalizeLon(widget.lon));

    final borderCol = isDark
        ? const Color(0x2EFFFFFF)
        : const Color(0x330F172A);
    final overlayBg = isDark
        ? const Color(0xD9111114)
        : const Color(0xEBFFFFFF);

    final mapBody = ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0D0D11) : const Color(0xFFE2E8F0),
          borderRadius: BorderRadius.circular(widget.borderRadius),
          border: Border.all(color: borderCol),
        ),
        child: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: pinPoint,
                initialZoom: widget.zoom.toDouble().clamp(2.0, 19.0),
                minZoom: 2.0,
                maxZoom: 19.0,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
                onMapReady: () {
                  _mapReady = true;
                },
                onTap: (_, tappedPoint) {
                  _emitLocation(
                    tappedPoint,
                    recenter: widget.centerOnTap,
                  );
                },
                onPositionChanged: (camera, hasGesture) {
                  if (hasGesture) {
                    final z = camera.zoom.round().clamp(2, 19);
                    if (z != widget.zoom) {
                      widget.onZoomChanged?.call(z);
                    }
                  }
                },
              ),
              children: [
                TileLayer(
                  key: ValueKey<MapLayerKind>(widget.layer),
                  urlTemplate: InteractiveGeoMap.tileUrlForLayer(widget.layer),
                  subdomains: InteractiveGeoMap.subdomainsForLayer(widget.layer),
                  userAgentPackageName: 'com.geostamp.studio',
                  maxNativeZoom: 19,
                  maxZoom: 19,
                  evictErrorTileStrategy: EvictErrorTileStrategy.none,
                  errorTileCallback: (_, _, _) {},
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: pinPoint,
                      width: 36,
                      height: 42,
                      // Alignment.topCenter positions the bottom-center tip of
                      // the 36x42 widget directly on Marker.point.
                      alignment: Alignment.topCenter,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _recenterToPin,
                        onPanStart: (details) {
                          if (!_mapReady) return;
                          _dragScreenOffset =
                              _mapController.camera.latLngToScreenOffset(pinPoint);
                          setState(() {
                            _draggingPoint = pinPoint;
                          });
                        },
                        onPanUpdate: (details) {
                          if (!_mapReady || _dragScreenOffset == null) return;
                          final nextOffset = _dragScreenOffset! + details.delta;
                          _dragScreenOffset = nextOffset;
                          final nextLatLng =
                              _mapController.camera.screenOffsetToLatLng(
                            nextOffset,
                          );
                          setState(() {
                            _draggingPoint = LatLng(
                              _clampLat(nextLatLng.latitude),
                              _normalizeLon(nextLatLng.longitude),
                            );
                          });
                        },
                        onPanEnd: (_) {
                          final finalPt = _draggingPoint;
                          setState(() {
                            _draggingPoint = null;
                            _dragScreenOffset = null;
                          });
                          if (finalPt != null) {
                            _emitLocation(finalPt);
                          }
                        },
                        onPanCancel: () {
                          setState(() {
                            _draggingPoint = null;
                            _dragScreenOffset = null;
                          });
                        },
                        child: _MapPinMarkerWidget(
                          isDragging: _draggingPoint != null,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),

            // Top-left coordinate readout pill
            Positioned(
              left: 8,
              top: 8,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: overlayBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: borderCol),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x40000000),
                        blurRadius: 6,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Text(
                    '${pinPoint.latitude.toStringAsFixed(5)}, ${pinPoint.longitude.toStringAsFixed(5)}',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? const Color(0xFFF4F1FF)
                          : const Color(0xFF1C1535),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),

            // Top-right Zoom + / - & Recenter overlay controls
            Positioned(
              right: 8,
              top: 8,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _MapOverlayButton(
                    tooltip: 'Zoom in',
                    bg: overlayBg,
                    borderColor: borderCol,
                    onTap: () => _stepZoom(1),
                    child: Icon(
                      LucideIcons.plus,
                      size: 16,
                      color: isDark
                          ? const Color(0xFFF4F1FF)
                          : const Color(0xFF1C1535),
                    ),
                  ),
                  const SizedBox(height: 4),
                  _MapOverlayButton(
                    tooltip: 'Zoom out',
                    bg: overlayBg,
                    borderColor: borderCol,
                    onTap: () => _stepZoom(-1),
                    child: Icon(
                      LucideIcons.minus,
                      size: 16,
                      color: isDark
                          ? const Color(0xFFF4F1FF)
                          : const Color(0xFF1C1535),
                    ),
                  ),
                  const SizedBox(height: 4),
                  _MapOverlayButton(
                    tooltip: 'Center on pin',
                    bg: overlayBg,
                    borderColor: borderCol,
                    onTap: _recenterToPin,
                    child: Icon(
                      LucideIcons.locateFixed,
                      size: 15,
                      color: isDark
                          ? const Color(0xFF38BDF8)
                          : const Color(0xFF0284C7),
                    ),
                  ),
                ],
              ),
            ),

            // Bottom-left subtle hint
            Positioned(
              left: 8,
              bottom: 8,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: overlayBg,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: borderCol),
                  ),
                  child: Text(
                    'Tap map or drag pin',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: isDark
                          ? const Color(0xFFA1A1AA)
                          : const Color(0xFF64748B),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (widget.height != null) {
      return SizedBox(height: widget.height, child: mapBody);
    }
    return mapBody;
  }
}

class _MapOverlayButton extends StatelessWidget {
  const _MapOverlayButton({
    required this.tooltip,
    required this.bg,
    required this.borderColor,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final Color bg;
  final Color borderColor;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: borderColor),
        ),
        elevation: 3,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: 30,
            height: 30,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

class _MapPinMarkerWidget extends StatelessWidget {
  const _MapPinMarkerWidget({required this.isDragging});

  final bool isDragging;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: isDragging ? 1.18 : 1.0,
      duration: const Duration(milliseconds: 120),
      alignment: Alignment.bottomCenter,
      child: SizedBox(
        width: 36,
        height: 42,
        child: CustomPaint(
          painter: _GoogleRedPinPainter(isDragging: isDragging),
        ),
      ),
    );
  }
}

class _GoogleRedPinPainter extends CustomPainter {
  const _GoogleRedPinPainter({required this.isDragging});

  final bool isDragging;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final tipY = size.height - 2.0;
    final r = size.width * 0.34;
    final headCy = r + 3.0;

    // Ground contact shadow ellipse
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, tipY),
        width: isDragging ? 14 : 11,
        height: isDragging ? 5 : 4,
      ),
      Paint()
        ..color = const Color(0x66000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );

    final pinPath = ui.Path()
      ..moveTo(cx, tipY)
      ..cubicTo(
        cx - r * 1.18,
        tipY - size.height * 0.28,
        cx - r * 1.05,
        headCy + r * 0.28,
        cx - r,
        headCy,
      )
      ..arcToPoint(
        Offset(cx + r, headCy),
        radius: Radius.circular(r),
        clockwise: true,
      )
      ..cubicTo(
        cx + r * 1.05,
        headCy + r * 0.28,
        cx + r * 1.18,
        tipY - size.height * 0.28,
        cx,
        tipY,
      )
      ..close();

    // Drop shadow behind pin
    canvas.drawPath(
      pinPath.shift(const Offset(0, 1.5)),
      Paint()
        ..color = const Color(0x55000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.0),
    );

    // Classic Google Maps red gradient fill
    canvas.drawPath(
      pinPath,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(cx, headCy - r),
          Offset(cx, tipY),
          isDragging
              ? const [Color(0xFFF87171), Color(0xFFDC2626)]
              : const [Color(0xFFEA4335), Color(0xFFC5221F)],
        )
        ..style = PaintingStyle.fill,
    );

    // Crisp outer rim
    canvas.drawPath(
      pinPath,
      Paint()
        ..color = const Color(0xFF991B1B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );

    // Inner dark-red / white locator core
    canvas.drawCircle(
      Offset(cx, headCy),
      r * 0.40,
      Paint()..color = const Color(0xFF7F1D1D),
    );
    canvas.drawCircle(
      Offset(cx, headCy),
      r * 0.20,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _GoogleRedPinPainter oldDelegate) =>
      oldDelegate.isDragging != isDragging;
}

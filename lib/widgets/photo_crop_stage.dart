import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:material_ui/material_ui.dart';

import '../models/geo_stamp_state.dart';
import '../rendering/stamp_renderer.dart';
import '../theme/app_theme.dart';
import '../theme/lucide_icons.dart';

/// Lightroom-style interactive photo preview & crop stage.
///
/// Features:
/// - Drag-and-drop image upload via [DropTarget] (`desktop_drop`) + tap-to-upload
///   empty placeholder.
/// - Smooth `1.0x..6.0x` zoom & pan via [InteractiveViewer].
/// - Accurate cropped preview with live [StampOverlayPainter] anchored inside
///   the active crop rectangle.
/// - 8-handle draggable [CropOverlay] (`free`, `1:1`, `4:3`, `3:4`, `16:9`,
///   `9:16`, `4:5`, `2:3`) with rule-of-thirds grid; stage panning is isolated
///   from handle drags so dragging a handle never pans the viewport.
class PhotoCropStage extends StatefulWidget {
  const PhotoCropStage({
    super.key,
    required this.state,
    this.decodedSource,
    this.mapThumbImage,
    this.brandIconImage,
    this.stampIcons = const <String, ui.Image>{},
    this.cropMode = false,
    this.onCropChanged,
    this.onTapUpload,
    this.onFileDropped,
    this.onZoomChanged,
    this.stagePadding = 16.0,
  });

  final GeoStampProjectState state;
  final ui.Image? decodedSource;
  final ui.Image? mapThumbImage;
  final ui.Image? brandIconImage;
  final Map<String, ui.Image> stampIcons;
  final bool cropMode;
  final ValueChanged<CropRectNorm>? onCropChanged;
  final VoidCallback? onTapUpload;
  final void Function(Uint8List bytes, String filename)? onFileDropped;
  final ValueChanged<double>? onZoomChanged;
  final double stagePadding;

  @override
  State<PhotoCropStage> createState() => _PhotoCropStageState();
}

class _PhotoCropStageState extends State<PhotoCropStage> {
  final TransformationController _txController = TransformationController();
  bool _isDraggingFile = false;
  bool _isDraggingCropHandle = false;
  ui.Image? _selfDecodedImage;
  Uint8List? _lastDecodedBytes;
  double _currentZoom = 1.0;

  @override
  void initState() {
    super.initState();
    _txController.addListener(_onTransformChanged);
    _maybeDecodeFallbackBytes();
  }

  @override
  void didUpdateWidget(covariant PhotoCropStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.decodedSource == null &&
        widget.state.imageBytes != oldWidget.state.imageBytes) {
      _maybeDecodeFallbackBytes();
    }
    if (widget.decodedSource != null && _selfDecodedImage != null) {
      _selfDecodedImage?.dispose();
      _selfDecodedImage = null;
      _lastDecodedBytes = null;
    }
    if ((widget.state.transform.zoom - 1.0).abs() < 0.01 &&
        (oldWidget.state.transform.zoom - 1.0).abs() >= 0.01) {
      _resetZoom();
    }
    if (widget.cropMode != oldWidget.cropMode) {
      _resetZoom();
    }
  }

  @override
  void dispose() {
    _txController.removeListener(_onTransformChanged);
    _txController.dispose();
    _selfDecodedImage?.dispose();
    super.dispose();
  }

  void _onTransformChanged() {
    final scale = _txController.value.getMaxScaleOnAxis();
    if ((scale - _currentZoom).abs() > 0.01) {
      _currentZoom = scale;
      widget.onZoomChanged?.call(scale);
    }
  }

  void _resetZoom() {
    _txController.value = Matrix4.identity();
    if (_currentZoom != 1.0) {
      _currentZoom = 1.0;
      widget.onZoomChanged?.call(1.0);
    }
  }

  Future<void> _maybeDecodeFallbackBytes() async {
    final bytes = widget.state.imageBytes;
    if (widget.decodedSource != null || bytes == null) return;
    if (identical(bytes, _lastDecodedBytes)) return;
    _lastDecodedBytes = bytes;
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() {
        _selfDecodedImage?.dispose();
        _selfDecodedImage = frame.image;
      });
    } catch (_) {
      // Ignore invalid image bytes; placeholder will remain visible.
    }
  }

  ui.Image? get _activeImage => widget.decodedSource ?? _selfDecodedImage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = context.geoColors;
    final activeImg = _activeImage;
    final hasImage = activeImg != null || widget.state.imageBytes != null;

    return DropTarget(
      onDragEntered: (_) => setState(() => _isDraggingFile = true),
      onDragExited: (_) => setState(() => _isDraggingFile = false),
      onDragDone: (details) async {
        setState(() => _isDraggingFile = false);
        if (details.files.isEmpty || widget.onFileDropped == null) return;
        final file = details.files.first;
        final bytes = await file.readAsBytes();
        if (bytes.isNotEmpty) {
          widget.onFileDropped?.call(bytes, file.name);
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, -0.2),
                radius: 1.0,
                colors: [c.stageStart, c.stageEnd],
              ),
            ),
            child: !hasImage
                ? _EmptyDropPlaceholder(
                    isDark: theme.brightness == Brightness.dark,
                    onTapUpload: widget.onTapUpload,
                  )
                : activeImg == null
                    ? const Center(child: CircularProgressIndicator())
                    : _buildPhotoStage(context, activeImg, theme.brightness == Brightness.dark),
          ),

          if (_isDraggingFile)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  margin: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xCC09090B),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: const Color(0xFF38BDF8),
                      width: 2.2,
                    ),
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0x2438BDF8),
                            border: Border.all(
                              color: const Color(0x667DD3FC),
                              width: 1.5,
                            ),
                          ),
                          child: const Icon(
                            LucideIcons.imageUp,
                            size: 28,
                            color: Color(0xFF7DD3FC),
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Drop photo to open in GeoStamp Studio',
                          style: TextStyle(
                            color: Color(0xFFFAFAFA),
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPhotoStage(
    BuildContext context,
    ui.Image image,
    bool isDark,
  ) {
    final transform = widget.state.transform;
    final turns = ((transform.quarterTurns % 4) + 4) % 4;
    final orientedW = (turns.isOdd ? image.height : image.width).toDouble();
    final orientedH = (turns.isOdd ? image.width : image.height).toDouble();

    final crop = widget.cropMode ? const CropRectNorm.full() : transform.crop;
    final displayAspect = (crop.w * orientedW) / math.max(1.0, crop.h * orientedH);

    return LayoutBuilder(
      builder: (context, constraints) {
        final stageSize = constraints.biggest;
        if (stageSize.width <= 0 || stageSize.height <= 0) {
          return const SizedBox.shrink();
        }

        final availW = math.max(40.0, stageSize.width - widget.stagePadding * 2);
        final availH =
            math.max(40.0, stageSize.height - widget.stagePadding * 2);

        double fitW = availW;
        double fitH = fitW / math.max(0.05, displayAspect);
        if (fitH > availH) {
          fitH = availH;
          fitW = fitH * displayAspect;
        }
        final baseRect = Rect.fromCenter(
          center: stageSize.center(Offset.zero),
          width: fitW,
          height: fitH,
        );

        return Stack(
          fit: StackFit.expand,
          children: [
            InteractiveViewer(
              transformationController: _txController,
              minScale: 1.0,
              maxScale: 6.0,
              panEnabled: !_isDraggingCropHandle,
              scaleEnabled: !_isDraggingCropHandle,
              boundaryMargin: const EdgeInsets.all(80),
              child: SizedBox.fromSize(
                size: stageSize,
                child: Stack(
                  children: [
                    Positioned.fromRect(
                      rect: baseRect,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black,
                          boxShadow: [
                            BoxShadow(
                              color: isDark
                                  ? const Color(0xBF000000)
                                  : const Color(0x471C1535),
                              blurRadius: 34,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        child: CustomPaint(
                          painter: _OrientedPhotoPainter(
                            image: image,
                            quarterTurns: turns,
                            flipH: transform.flipH,
                            crop: crop,
                          ),
                          foregroundPainter: widget.cropMode
                              ? null
                              : StampOverlayPainter(
                                  state: widget.state,
                                  mapThumbImage: widget.mapThumbImage,
                                  brandIconImage: widget.brandIconImage,
                                  stampIcons: widget.stampIcons,
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Crop overlay sits above InteractiveViewer and tracks its matrix
            // so 8 handles stay crisp and never fight stage pan gestures.
            if (widget.cropMode)
              ValueListenableBuilder<Matrix4>(
                valueListenable: _txController,
                builder: (context, matrix, _) {
                  final tl = MatrixUtils.transformPoint(matrix, baseRect.topLeft);
                  final br =
                      MatrixUtils.transformPoint(matrix, baseRect.bottomRight);
                  final screenImgRect = Rect.fromPoints(tl, br);
                  final cropRect = transform.crop;
                  final cropScreenRect = Rect.fromLTWH(
                    screenImgRect.left + cropRect.x * screenImgRect.width,
                    screenImgRect.top + cropRect.y * screenImgRect.height,
                    cropRect.w * screenImgRect.width,
                    cropRect.h * screenImgRect.height,
                  );

                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      // Live Stamp preview anchored inside active crop rectangle
                      IgnorePointer(
                        child: CustomPaint(
                          painter: StampOverlayPainter(
                            state: widget.state,
                            mapThumbImage: widget.mapThumbImage,
                            brandIconImage: widget.brandIconImage,
                            stampIcons: widget.stampIcons,
                            targetRect: cropScreenRect,
                          ),
                        ),
                      ),
                      _CropOverlay(
                        imageRect: screenImgRect,
                        crop: cropRect,
                        orientedWidth: orientedW,
                        orientedHeight: orientedH,
                        aspectLabel: transform.aspectLabel,
                        onDragStateChanged: (dragging) {
                          if (_isDraggingCropHandle != dragging) {
                            setState(() => _isDraggingCropHandle = dragging);
                          }
                        },
                        onCropChanged: (next) =>
                            widget.onCropChanged?.call(next),
                      ),
                    ],
                  );
                },
              ),

            // Zoom reset badge when zoomed > 1.02x
            ValueListenableBuilder<Matrix4>(
              valueListenable: _txController,
              builder: (context, matrix, _) {
                final scale = matrix.getMaxScaleOnAxis();
                if (scale <= 1.03) return const SizedBox.shrink();
                return Positioned(
                  right: 12,
                  bottom: 12,
                  child: Material(
                    color: const Color(0xCC111114),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                      side: const BorderSide(color: Color(0x5238BDF8)),
                    ),
                    child: InkWell(
                      onTap: _resetZoom,
                      borderRadius: BorderRadius.circular(18),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              LucideIcons.minimize2,
                              size: 13.5,
                              color: Color(0xFF38BDF8),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${(scale * 100).round()}% • Reset',
                              style: const TextStyle(
                                color: Color(0xFFFAFAFA),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class _EmptyDropPlaceholder extends StatelessWidget {
  const _EmptyDropPlaceholder({
    required this.isDark,
    this.onTapUpload,
  });

  final bool isDark;
  final VoidCallback? onTapUpload;

  @override
  Widget build(BuildContext context) {
    final border = isDark ? const Color(0x2EFFFFFF) : const Color(0x330F172A);
    final cardBg = isDark ? const Color(0xCC15151A) : const Color(0xEBFFFFFF);
    final textColor =
        isDark ? const Color(0xFFFAFAFA) : const Color(0xFF0F172A);
    final mutedColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF64748B);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Material(
            color: cardBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: border, width: 1.4),
            ),
            child: InkWell(
              onTap: onTapUpload,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 28,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isDark
                            ? const Color(0x2438BDF8)
                            : const Color(0x1C0284C7),
                        border: Border.all(color: border),
                      ),
                      child: Icon(
                        LucideIcons.imageUp,
                        size: 27,
                        color: isDark
                            ? const Color(0xFF38BDF8)
                            : const Color(0xFF0284C7),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Upload or Drop a Photo',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Tap to choose from gallery/files or drag & drop an image here. EXIF GPS & camera tags are auto-loaded.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: mutedColor,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OrientedPhotoPainter extends CustomPainter {
  const _OrientedPhotoPainter({
    required this.image,
    required this.quarterTurns,
    required this.flipH,
    required this.crop,
  });

  final ui.Image image;
  final int quarterTurns;
  final bool flipH;
  final CropRectNorm crop;

  @override
  void paint(Canvas canvas, Size size) {
    final origW = image.width.toDouble();
    final origH = image.height.toDouble();
    if (origW <= 0 || origH <= 0 || size.width <= 0 || size.height <= 0) {
      return;
    }

    final orientedW = quarterTurns.isOdd ? origH : origW;
    final orientedH = quarterTurns.isOdd ? origW : origH;
    final cropW = math.max(1.0, crop.w * orientedW);
    final cropH = math.max(1.0, crop.h * orientedH);
    final cropLeft = crop.x * orientedW;
    final cropTop = crop.y * orientedH;

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / cropW, size.height / cropH);
    canvas.translate(-cropLeft, -cropTop);
    canvas.translate(orientedW / 2.0, orientedH / 2.0);
    if (flipH) {
      canvas.scale(-1.0, 1.0);
    }
    if (quarterTurns != 0) {
      canvas.rotate(quarterTurns * math.pi / 2.0);
    }
    canvas.drawImage(
      image,
      Offset(-origW / 2.0, -origH / 2.0),
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _OrientedPhotoPainter oldDelegate) {
    return oldDelegate.image != image ||
        oldDelegate.quarterTurns != quarterTurns ||
        oldDelegate.flipH != flipH ||
        oldDelegate.crop != crop;
  }
}

enum _CropHandle { move, nw, n, ne, e, se, s, sw, w }

class _CropOverlay extends StatefulWidget {
  const _CropOverlay({
    required this.imageRect,
    required this.crop,
    required this.orientedWidth,
    required this.orientedHeight,
    required this.aspectLabel,
    required this.onDragStateChanged,
    required this.onCropChanged,
  });

  final Rect imageRect;
  final CropRectNorm crop;
  final double orientedWidth;
  final double orientedHeight;
  final String aspectLabel;
  final ValueChanged<bool> onDragStateChanged;
  final ValueChanged<CropRectNorm> onCropChanged;

  static double? parseAspectRatio(
    String label,
    double orientedW,
    double orientedH,
  ) {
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
    final parsed = double.tryParse(norm);
    return (parsed != null && parsed > 0) ? parsed : null;
  }

  @override
  State<_CropOverlay> createState() => _CropOverlayState();
}

class _CropOverlayState extends State<_CropOverlay> {
  static const double _minNorm = 0.08;
  _CropHandle? _activeHandle;
  CropRectNorm? _dragStartCrop;
  Offset _dragAccum = Offset.zero;

  void _beginDrag(_CropHandle handle) {
    _activeHandle = handle;
    _dragStartCrop = widget.crop;
    _dragAccum = Offset.zero;
    widget.onDragStateChanged(true);
  }

  void _endDrag() {
    _activeHandle = null;
    _dragStartCrop = null;
    _dragAccum = Offset.zero;
    widget.onDragStateChanged(false);
  }

  void _updateDrag(Offset delta) {
    final start = _dragStartCrop;
    final handle = _activeHandle;
    if (start == null || handle == null) return;
    if (widget.imageRect.width <= 1 || widget.imageRect.height <= 1) return;

    _dragAccum += delta;
    final dx = _dragAccum.dx / widget.imageRect.width;
    final dy = _dragAccum.dy / widget.imageRect.height;

    if (handle == _CropHandle.move) {
      final nx = (start.x + dx).clamp(0.0, 1.0 - start.w);
      final ny = (start.y + dy).clamp(0.0, 1.0 - start.h);
      widget.onCropChanged(
        CropRectNorm(x: nx, y: ny, w: start.w, h: start.h),
      );
      return;
    }

    final targetAspect = _CropOverlay.parseAspectRatio(
      widget.aspectLabel,
      widget.orientedWidth,
      widget.orientedHeight,
    );
    final normRatio = targetAspect != null
        ? targetAspect * (widget.orientedHeight / math.max(1.0, widget.orientedWidth))
        : null;

    var left = start.x;
    var top = start.y;
    var right = start.x + start.w;
    var bottom = start.y + start.h;

    if (handle == _CropHandle.nw ||
        handle == _CropHandle.w ||
        handle == _CropHandle.sw) {
      left = (start.x + dx).clamp(0.0, right - _minNorm);
    }
    if (handle == _CropHandle.ne ||
        handle == _CropHandle.e ||
        handle == _CropHandle.se) {
      right = (start.x + start.w + dx).clamp(left + _minNorm, 1.0);
    }
    if (handle == _CropHandle.nw ||
        handle == _CropHandle.n ||
        handle == _CropHandle.ne) {
      top = (start.y + dy).clamp(0.0, bottom - _minNorm);
    }
    if (handle == _CropHandle.sw ||
        handle == _CropHandle.s ||
        handle == _CropHandle.se) {
      bottom = (start.y + start.h + dy).clamp(top + _minNorm, 1.0);
    }

    var x = left;
    var y = top;
    var w = right - left;
    var h = bottom - top;

    if (normRatio != null && normRatio.isFinite && normRatio > 0) {
      final minW = math.max(_minNorm, _minNorm * normRatio);
      final minH = math.max(_minNorm, _minNorm / normRatio);

      switch (handle) {
        case _CropHandle.n:
          final maxW = 1.0 - x;
          w = (h * normRatio).clamp(minW, maxW);
          h = w / normRatio;
          if (h > bottom) {
            h = bottom;
            w = h * normRatio;
          }
          y = bottom - h;
        case _CropHandle.s:
          final maxW = 1.0 - x;
          w = (h * normRatio).clamp(minW, maxW);
          h = w / normRatio;
          if (y + h > 1.0) {
            h = 1.0 - y;
            w = h * normRatio;
          }
        case _CropHandle.w:
          final maxH = 1.0 - y;
          h = (w / normRatio).clamp(minH, maxH);
          w = h * normRatio;
          if (w > right) {
            w = right;
            h = w / normRatio;
          }
          x = right - w;
        case _CropHandle.e:
          final maxH = 1.0 - y;
          h = (w / normRatio).clamp(minH, maxH);
          w = h * normRatio;
          if (x + w > 1.0) {
            w = 1.0 - x;
            h = w / normRatio;
          }
        case _CropHandle.nw:
          final maxW = right;
          final maxH = bottom;
          w = math.max(w, h * normRatio).clamp(minW, maxW);
          h = w / normRatio;
          if (h > maxH) {
            h = maxH;
            w = h * normRatio;
          }
          x = right - w;
          y = bottom - h;
        case _CropHandle.ne:
          final maxW = 1.0 - left;
          final maxH = bottom;
          w = math.max(w, h * normRatio).clamp(minW, maxW);
          h = w / normRatio;
          if (h > maxH) {
            h = maxH;
            w = h * normRatio;
          }
          x = left;
          y = bottom - h;
        case _CropHandle.sw:
          final maxW = right;
          final maxH = 1.0 - top;
          w = math.max(w, h * normRatio).clamp(minW, maxW);
          h = w / normRatio;
          if (h > maxH) {
            h = maxH;
            w = h * normRatio;
          }
          x = right - w;
          y = top;
        case _CropHandle.se:
          final maxW = 1.0 - left;
          final maxH = 1.0 - top;
          w = math.max(w, h * normRatio).clamp(minW, maxW);
          h = w / normRatio;
          if (h > maxH) {
            h = maxH;
            w = h * normRatio;
          }
          x = left;
          y = top;
        case _CropHandle.move:
          break;
      }
    }

    widget.onCropChanged(
      CropRectNorm(
        x: x.clamp(0.0, 1.0 - _minNorm),
        y: y.clamp(0.0, 1.0 - _minNorm),
        w: w.clamp(_minNorm, 1.0 - x.clamp(0.0, 1.0 - _minNorm)),
        h: h.clamp(_minNorm, 1.0 - y.clamp(0.0, 1.0 - _minNorm)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cropRect = Rect.fromLTWH(
      widget.imageRect.left + widget.crop.x * widget.imageRect.width,
      widget.imageRect.top + widget.crop.y * widget.imageRect.height,
      widget.crop.w * widget.imageRect.width,
      widget.crop.h * widget.imageRect.height,
    );

    const handleHitSize = 30.0;
    const halfHit = handleHitSize / 2.0;

    Widget handleWidget({
      required _CropHandle handle,
      required double cx,
      required double cy,
      required bool isHorizontalEdge,
      required bool isVerticalEdge,
      required MouseCursor cursor,
    }) {
      final visualW = isHorizontalEdge ? 26.0 : (isVerticalEdge ? 12.0 : 18.0);
      final visualH = isHorizontalEdge ? 12.0 : (isVerticalEdge ? 26.0 : 18.0);
      return Positioned(
        left: cx - halfHit,
        top: cy - halfHit,
        width: handleHitSize,
        height: handleHitSize,
        child: MouseRegion(
          cursor: cursor,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (_) => _beginDrag(handle),
            onPanUpdate: (d) => _updateDrag(d.delta),
            onPanEnd: (_) => _endDrag(),
            onPanCancel: _endDrag,
            child: Center(
              child: Container(
                width: visualW,
                height: visualH,
                decoration: BoxDecoration(
                  color: const Color(0xFF38BDF8),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: const Color(0xFF04131D),
                    width: 2,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x73000000),
                      blurRadius: 4,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        // Darkened mask outside crop box (passes pointer events through to InteractiveViewer)
        IgnorePointer(
          child: CustomPaint(
            painter: _CropMaskPainter(
              imageRect: widget.imageRect,
              cropRect: cropRect,
            ),
          ),
        ),

        // Interior move region + border + rule-of-thirds grid
        Positioned.fromRect(
          rect: cropRect,
          child: MouseRegion(
            cursor: SystemMouseCursors.move,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => _beginDrag(_CropHandle.move),
              onPanUpdate: (d) => _updateDrag(d.delta),
              onPanEnd: (_) => _endDrag(),
              onPanCancel: _endDrag,
              child: CustomPaint(
                painter: _CropBoxGridPainter(),
              ),
            ),
          ),
        ),

        // 8 draggable resize handles
        handleWidget(
          handle: _CropHandle.nw,
          cx: cropRect.left,
          cy: cropRect.top,
          isHorizontalEdge: false,
          isVerticalEdge: false,
          cursor: SystemMouseCursors.resizeUpLeftDownRight,
        ),
        handleWidget(
          handle: _CropHandle.ne,
          cx: cropRect.right,
          cy: cropRect.top,
          isHorizontalEdge: false,
          isVerticalEdge: false,
          cursor: SystemMouseCursors.resizeUpRightDownLeft,
        ),
        handleWidget(
          handle: _CropHandle.sw,
          cx: cropRect.left,
          cy: cropRect.bottom,
          isHorizontalEdge: false,
          isVerticalEdge: false,
          cursor: SystemMouseCursors.resizeUpRightDownLeft,
        ),
        handleWidget(
          handle: _CropHandle.se,
          cx: cropRect.right,
          cy: cropRect.bottom,
          isHorizontalEdge: false,
          isVerticalEdge: false,
          cursor: SystemMouseCursors.resizeUpLeftDownRight,
        ),
        handleWidget(
          handle: _CropHandle.n,
          cx: cropRect.center.dx,
          cy: cropRect.top,
          isHorizontalEdge: true,
          isVerticalEdge: false,
          cursor: SystemMouseCursors.resizeUpDown,
        ),
        handleWidget(
          handle: _CropHandle.s,
          cx: cropRect.center.dx,
          cy: cropRect.bottom,
          isHorizontalEdge: true,
          isVerticalEdge: false,
          cursor: SystemMouseCursors.resizeUpDown,
        ),
        handleWidget(
          handle: _CropHandle.w,
          cx: cropRect.left,
          cy: cropRect.center.dy,
          isHorizontalEdge: false,
          isVerticalEdge: true,
          cursor: SystemMouseCursors.resizeLeftRight,
        ),
        handleWidget(
          handle: _CropHandle.e,
          cx: cropRect.right,
          cy: cropRect.center.dy,
          isHorizontalEdge: false,
          isVerticalEdge: true,
          cursor: SystemMouseCursors.resizeLeftRight,
        ),
      ],
    );
  }
}

class _CropMaskPainter extends CustomPainter {
  const _CropMaskPainter({
    required this.imageRect,
    required this.cropRect,
  });

  final Rect imageRect;
  final Rect cropRect;

  @override
  void paint(Canvas canvas, Size size) {
    final maskPath = Path()
      ..addRect(imageRect)
      ..addRect(cropRect)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(
      maskPath,
      Paint()..color = const Color(0xA607080B),
    );
  }

  @override
  bool shouldRepaint(covariant _CropMaskPainter oldDelegate) {
    return oldDelegate.imageRect != imageRect ||
        oldDelegate.cropRect != cropRect;
  }
}

class _CropBoxGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final gridPaint = Paint()
      ..color = const Color(0x55E0F2FE)
      ..strokeWidth = 1.0;

    for (var i = 1; i <= 2; i++) {
      final x = size.width * (i / 3.0);
      final y = size.height * (i / 3.0);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    canvas.drawRect(
      rect,
      Paint()
        ..color = const Color(0xFF38BDF8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _CropBoxGridPainter oldDelegate) => false;
}

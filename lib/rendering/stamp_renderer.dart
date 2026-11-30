import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image/image.dart' as img;

import '../models/geo_stamp_state.dart';
import '../services/exif_binary_service.dart';

/// Live [CustomPainter] rendering the GeoStamp overlay directly over the photo
/// preview or camera viewfinder with full parity for `classic`, `minimal`, and
/// `field` templates and all 10 [StampConfig] visibility toggles.
class StampOverlayPainter extends CustomPainter {
  const StampOverlayPainter({
    required this.state,
    this.mapThumbImage,
    this.brandIconImage,
    this.stampIcons = const <String, ui.Image>{},
    this.targetRect,
  });

  final GeoStampProjectState state;
  final ui.Image? mapThumbImage;
  final ui.Image? brandIconImage;
  final Map<String, ui.Image> stampIcons;

  /// Optional sub-rectangle within the canvas (e.g. the active photo or crop
  /// region). When `null`, paints across `Offset.zero & size`.
  final Rect? targetRect;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = targetRect ?? (Offset.zero & size);
    if (rect.width < 24 || rect.height < 24) return;
    if (!state.stamp.enabled) return;

    canvas.save();
    canvas.clipRect(rect);
    canvas.translate(rect.left, rect.top);
    paintStampOnCanvas(
      canvas,
      rect.size,
      state: state,
      mapThumbImage: mapThumbImage,
      brandIconImage: brandIconImage,
      stampIcons: stampIcons,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant StampOverlayPainter oldDelegate) {
    return oldDelegate.state.stamp != state.stamp ||
        oldDelegate.state.telemetry != state.telemetry ||
        oldDelegate.mapThumbImage != mapThumbImage ||
        oldDelegate.brandIconImage != brandIconImage ||
        oldDelegate.targetRect != targetRect ||
        !mapEquals(oldDelegate.stampIcons, stampIcons);
  }
}

/// Offscreen full-resolution export compositor.
///
/// Applies rotation, horizontal flip, normalized crop, and the full-resolution
/// GeoStamp overlay on a [ui.PictureRecorder] GPU canvas, then offloads
/// JPEG/PNG encoding and binary EXIF injection/stripping to [Isolate.run]
/// (with main-loop fallback on Flutter Web) so 12MP exports do not stall UI.
Future<Uint8List> composeAndEncodeExport({
  required GeoStampProjectState state,
  ui.Image? decodedSource,
  ui.Image? mapThumbImage,
  ui.Image? brandIconImage,
  Map<String, ui.Image>? stampIcons,
  required ExportTarget target,
}) async {
  ui.Image? ownedSource;
  ui.Image? source = decodedSource;

  if (source == null && state.imageBytes != null) {
    final codec = await ui.instantiateImageCodec(state.imageBytes!);
    final frame = await codec.getNextFrame();
    ownedSource = frame.image;
    source = ownedSource;
    codec.dispose();
  }

  final int origW;
  final int origH;
  if (source != null) {
    origW = source.width;
    origH = source.height;
  } else {
    origW = state.imageWidth > 0 ? state.imageWidth : 1080;
    origH = state.imageHeight > 0 ? state.imageHeight : 1440;
  }

  final turns = ((state.transform.quarterTurns % 4) + 4) % 4;
  final orientedW = (turns.isOdd ? origH : origW).toDouble();
  final orientedH = (turns.isOdd ? origW : origH).toDouble();

  final crop = state.transform.crop;
  final cropLeft = (crop.x * orientedW).clamp(0.0, orientedW - 16.0);
  final cropTop = (crop.y * orientedH).clamp(0.0, orientedH - 16.0);
  final outW = math.max(16, (crop.w * orientedW).round()).clamp(16, orientedW.round());
  final outH = math.max(16, (crop.h * orientedH).round()).clamp(16, orientedH.round());

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(
    recorder,
    Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()),
  );

  canvas.save();
  canvas.translate(-cropLeft, -cropTop);
  canvas.translate(orientedW / 2.0, orientedH / 2.0);
  if (state.transform.flipH) {
    canvas.scale(-1.0, 1.0);
  }
  if (turns != 0) {
    canvas.rotate(turns * math.pi / 2.0);
  }

  if (source != null) {
    canvas.drawImage(
      source,
      Offset(-origW / 2.0, -origH / 2.0),
      Paint()..filterQuality = FilterQuality.high,
    );
  } else {
    final backdropRect = Rect.fromLTWH(
      -origW / 2.0,
      -origH / 2.0,
      origW.toDouble(),
      origH.toDouble(),
    );
    canvas.drawRect(
      backdropRect,
      Paint()
        ..shader = ui.Gradient.linear(
          backdropRect.topLeft,
          backdropRect.bottomRight,
          const [
            Color(0xFF93C5FD),
            Color(0xFFA855F7),
            Color(0xFFBE185D),
            Color(0xFF334155),
          ],
          const [0.0, 0.35, 0.7, 1.0],
        ),
    );
  }
  canvas.restore();

  if (state.stamp.enabled) {
    paintStampOnCanvas(
      canvas,
      Size(outW.toDouble(), outH.toDouble()),
      state: state,
      mapThumbImage: mapThumbImage,
      brandIconImage: brandIconImage,
      stampIcons: stampIcons ?? const <String, ui.Image>{},
    );
  }

  final picture = recorder.endRecording();
  final composited = await picture.toImage(outW, outH);
  final byteData = await composited.toByteData(format: ui.ImageByteFormat.rawRgba);
  composited.dispose();
  picture.dispose();
  ownedSource?.dispose();

  if (byteData == null) {
    throw StateError('Failed to extract RGBA pixels from composited image.');
  }

  final rgbaBytes = Uint8List.fromList(
    byteData.buffer.asUint8List(byteData.offsetInBytes, byteData.lengthInBytes),
  );

  // Strip non-primitive byte fields before crossing isolate boundary if needed.
  final isolateSafeState = state.copyWith(
    clearImage: true,
    stamp: state.stamp.copyWith(clearCustomLogo: true),
  );

  Uint8List encodeTask() => _encodeInWorker(
        rgbaBytes: rgbaBytes,
        width: outW,
        height: outH,
        target: target,
        state: isolateSafeState,
      );

  if (kIsWeb) {
    return encodeTask();
  }
  return Isolate.run(encodeTask);
}

Uint8List _encodeInWorker({
  required Uint8List rgbaBytes,
  required int width,
  required int height,
  required ExportTarget target,
  required GeoStampProjectState state,
}) {
  final image = img.Image.fromBytes(
    width: width,
    height: height,
    bytes: rgbaBytes.buffer,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );

  switch (target) {
    case ExportTarget.pngLossless:
      return img.encodePng(image);
    case ExportTarget.jpgExif:
      final rawJpg = img.encodeJpg(
        image,
        quality: 92,
        chroma: img.JpegChroma.yuv420,
      );
      return ExifBinaryService.injectExif(rawJpg, state);
    case ExportTarget.jpgPrivacy:
      final rawJpg = img.encodeJpg(
        image,
        quality: 92,
        chroma: img.JpegChroma.yuv420,
      );
      return ExifBinaryService.stripAllAppSegments(rawJpg);
  }
}

/// Shared stamp compositor called by both [StampOverlayPainter] and
/// [composeAndEncodeExport].
void paintStampOnCanvas(
  Canvas canvas,
  Size size, {
  required GeoStampProjectState state,
  ui.Image? mapThumbImage,
  ui.Image? brandIconImage,
  Map<String, ui.Image> stampIcons = const <String, ui.Image>{},
}) {
  final stamp = state.stamp;
  final telemetry = state.telemetry;
  if (!stamp.enabled || size.width < 24 || size.height < 24) return;

  final w = size.width;
  final h = size.height;
  final scaleUser = stamp.sizeScale.clamp(0.65, 1.45);
  final opacity = stamp.opacity.clamp(0.20, 0.98);
  final u = (math.min(w, h * 1.15) / 1080.0) * scaleUser;

  final padOuter = (28.0 * u).roundToDouble();
  final gap = (16.0 * u).roundToDouble();

  final titleText = _buildTitle(telemetry);
  final addrText = telemetry.addressLine2.trim();
  final coordBase =
      'Lat ${telemetry.lat.toStringAsFixed(6)}° • Lon ${telemetry.lon.toStringAsFixed(6)}°';
  final altSuffix =
      stamp.showAltitude ? ' • Alt ${telemetry.alt.round()} m' : '';
  final dtText = _formatStampDateTime(stamp.dateTimeIso);

  if (stamp.template == StampTemplate.minimal) {
    _paintMinimalTemplate(
      canvas: canvas,
      w: w,
      h: h,
      u: u,
      padOuter: padOuter,
      opacity: opacity,
      stamp: stamp,
      telemetry: telemetry,
      titleText: titleText,
      coordText: '$coordBase$altSuffix • $dtText',
      stampIcons: stampIcons,
    );
    return;
  }

  final isField = stamp.template == StampTemplate.field;
  final totalW = math.max(80.0, w - padOuter * 2);
  final showMap = stamp.showMapThumb;
  final mapSize =
      showMap ? math.min(totalW * 0.285, 295.0 * u).roundToDouble() : 0.0;
  final cardX = showMap ? padOuter + mapSize + gap : padOuter;
  final cardW = showMap ? math.max(80.0, totalW - mapSize - gap) : totalW;

  final innerPadX = (18.0 * u).roundToDouble();
  final innerPadY = (16.0 * u).roundToDouble();
  final hasRightCol = stamp.showCustomIcon || stamp.showTempCompass;
  final rightColW =
      hasRightCol ? math.min(cardW * 0.34, 162.0 * u).roundToDouble() : 0.0;
  final textMaxW = math.max(
    48.0,
    cardW - innerPadX * 2 - rightColW - (rightColW > 0 ? 10.0 * u : 0.0),
  );

  final fTitle = math.max(4.0, 34.0 * u);
  final fSmall = math.max(3.5, 19.0 * u);
  final fMetric = math.max(3.5, 20.5 * u);

  final titlePainter = _layoutText(
    titleText,
    maxWidth: textMaxW,
    maxLines: 1,
    style: TextStyle(
      color: Colors.white,
      fontSize: fTitle,
      fontWeight: FontWeight.w700,
      height: 1.15,
      letterSpacing: -0.2 * u,
    ),
  );

  final addrPainter = addrText.isNotEmpty
      ? _layoutText(
          addrText,
          maxWidth: textMaxW,
          maxLines: 2,
          style: TextStyle(
            color: const Color(0xFFF1F5F9),
            fontSize: fSmall,
            fontWeight: FontWeight.w500,
            height: 1.28,
          ),
        )
      : null;

  final coordPainter = _layoutText(
    '$coordBase$altSuffix',
    maxWidth: textMaxW,
    maxLines: 2,
    style: TextStyle(
      color: const Color(0xFFE2E8F0),
      fontSize: fSmall,
      fontWeight: FontWeight.w500,
      height: 1.26,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );

  final plusPainter =
      (stamp.showPlusCode && telemetry.plusCode.trim().isNotEmpty)
          ? _layoutText(
              'Plus Code : ${telemetry.plusCode.trim()}',
              maxWidth: textMaxW,
              maxLines: 1,
              style: TextStyle(
                color: isField
                    ? const Color(0xFF7DD3FC)
                    : const Color(0xFFDDD6FE),
                fontSize: fSmall,
                fontWeight: FontWeight.w600,
                height: 1.25,
              ),
            )
          : null;

  final dtPainter = _layoutText(
    dtText,
    maxWidth: textMaxW,
    maxLines: 1,
    style: TextStyle(
      color: const Color(0xFFE2E8F0),
      fontSize: fSmall,
      fontWeight: FontWeight.w500,
      height: 1.26,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );

  final notePainter = (stamp.showNote && stamp.noteText.trim().isNotEmpty)
      ? _layoutText(
          stamp.noteText.trim(),
          maxWidth: textMaxW,
          maxLines: 1,
          style: TextStyle(
            color: const Color(0xFFCBD5E1),
            fontSize: fSmall * 0.96,
            fontWeight: FontWeight.w500,
            height: 1.25,
          ),
        )
      : null;

  final customPainter =
      (stamp.showNote && stamp.customField.trim().isNotEmpty)
          ? _layoutText(
              stamp.customField.trim(),
              maxWidth: textMaxW,
              maxLines: 1,
              style: TextStyle(
                color: const Color(0xFFE2E8F0),
                fontSize: fSmall * 0.96,
                fontWeight: FontWeight.w600,
                height: 1.25,
              ),
            )
          : null;

  final lineGap = 4.0 * u;
  var leftContentH = titlePainter.height + 6.0 * u;
  if (addrPainter != null) leftContentH += addrPainter.height + lineGap;
  leftContentH += coordPainter.height + lineGap;
  if (plusPainter != null) leftContentH += plusPainter.height + lineGap;
  leftContentH += dtPainter.height + lineGap;
  if (notePainter != null) leftContentH += notePainter.height + lineGap;
  if (customPainter != null) leftContentH += customPainter.height + lineGap;

  var rightContentH = 0.0;
  final logoSz = (66.0 * u).roundToDouble();
  if (stamp.showCustomIcon) rightContentH += logoSz + 14.0 * u;
  if (stamp.showTempCompass) rightContentH += 72.0 * u;

  final sensorBarH = stamp.showEnvRow ? 42.0 * u : 0.0;
  final minCardH = showMap ? mapSize : 210.0 * u;
  final contentBodyH = math.max(leftContentH, rightContentH);
  final cardH = math
      .max(minCardH, innerPadY + contentBodyH + sensorBarH + innerPadY)
      .roundToDouble();

  final badgeH = stamp.showTopBadge ? (38.0 * u).roundToDouble() : 0.0;
  final cardY = math.max(
    padOuter + badgeH,
    h - padOuter - cardH,
  );

  final cardFill = isField
      ? Color.fromRGBO(8, 15, 24, opacity)
      : Color.fromRGBO(11, 10, 20, opacity);
  final cardStroke = isField
      ? const Color(0x6138BDF8)
      : const Color(0x38C4B5FD);

  // 1. Top-Right Brand Badge
  if (stamp.showTopBadge) {
    final badgeTitle =
        stamp.brandTitle.trim().isNotEmpty ? stamp.brandTitle.trim() : 'GeoStamp Studio';
    final badgeTextPainter = _layoutText(
      badgeTitle,
      maxWidth: cardW * 0.72,
      maxLines: 1,
      style: TextStyle(
        color: Colors.white,
        fontSize: math.max(3.5, 20.0 * u),
        fontWeight: FontWeight.w700,
      ),
    );
    final iconSz = 22.0 * u;
    final badgePadX = 12.0 * u;
    final badgeW =
        badgePadX + iconSz + 8.0 * u + badgeTextPainter.width + badgePadX;
    final bx = cardX + cardW - badgeW;
    final by = cardY - badgeH + 1.0;
    final badgeRRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(bx, by, badgeW, badgeH),
      topLeft: Radius.circular(9.0 * u),
      topRight: Radius.circular(9.0 * u),
    );
    canvas.drawRRect(
      badgeRRect,
      Paint()
        ..color = Color.fromRGBO(11, 10, 20, math.min(0.95, opacity + 0.14)),
    );
    canvas.drawRRect(
      badgeRRect,
      Paint()
        ..color = cardStroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.8, 1.2 * u),
    );

    _drawBadgeIconOrFallback(
      canvas: canvas,
      rect: Rect.fromLTWH(bx + badgePadX, by + (badgeH - iconSz) / 2.0, iconSz, iconSz),
      image: stampIcons['brand-badge'],
      radius: 4.5 * u,
    );
    badgeTextPainter.paint(
      canvas,
      Offset(
        bx + badgePadX + iconSz + 8.0 * u,
        by + (badgeH - badgeTextPainter.height) / 2.0,
      ),
    );
  }

  // 2. Left Map Thumbnail
  if (showMap) {
    final mapRect = Rect.fromLTWH(padOuter, cardY, mapSize, cardH);
    final mapRRect = RRect.fromRectAndRadius(mapRect, Radius.circular(10.0 * u));

    canvas.save();
    canvas.clipRRect(mapRRect);

    if (mapThumbImage != null) {
      _drawImageCover(canvas, mapThumbImage, mapRect);
    } else {
      canvas.drawRect(mapRect, Paint()..color = const Color(0xFF1F2937));
      final gridPaint = Paint()
        ..color = const Color(0x26C4B5FD)
        ..strokeWidth = math.max(0.8, 1.0 * u);
      for (var i = 1; i < 6; i++) {
        final gx = mapRect.left + (mapRect.width / 6.0) * i;
        final gy = mapRect.top + (mapRect.height / 6.0) * i;
        canvas.drawLine(
          Offset(gx, mapRect.top),
          Offset(gx, mapRect.bottom),
          gridPaint,
        );
        canvas.drawLine(
          Offset(mapRect.left, gy),
          Offset(mapRect.right, gy),
          gridPaint,
        );
      }
    }

    // Bottom vignette for corner label legibility
    canvas.drawRect(
      mapRect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(mapRect.left, mapRect.top + mapRect.height * 0.68),
          mapRect.bottomLeft,
          const [Color(0x00000000), Color(0x88000000)],
        ),
    );

    // Optional Red Pin centered on thumbnail
    if (stamp.showRedPin) {
      final pinImg = stampIcons['thumb-pin'] ?? stampIcons['map-pointer'];
      final pinCenter = mapRect.center;
      if (pinImg != null) {
        final pinSz = 42.0 * u;
        final pinRect = Rect.fromCenter(
          center: pinCenter,
          width: pinSz,
          height: pinSz,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(pinRect, Radius.circular(9.0 * u)),
          Paint()
            ..color = const Color(0x66000000)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4.0 * u),
        );
        canvas.save();
        canvas.clipRRect(
          RRect.fromRectAndRadius(pinRect, Radius.circular(9.0 * u)),
        );
        _drawImageCover(canvas, pinImg, pinRect);
        canvas.restore();
      } else {
        _drawVectorRedPin(canvas, pinCenter.dx, pinCenter.dy + 6.0 * u, 48.0 * u);
      }
    }

    // Map Corner Label
    final cornerLabel = stamp.mapCornerLabel.trim();
    if (cornerLabel.isNotEmpty) {
      final wmPainter = _layoutText(
        cornerLabel,
        maxWidth: mapSize - 20.0 * u,
        maxLines: 1,
        style: TextStyle(
          color: Colors.white,
          fontSize: math.max(3.5, 25.0 * u),
          fontWeight: FontWeight.w700,
          shadows: [
            Shadow(
              color: const Color(0xD9000000),
              blurRadius: 6.0 * u,
              offset: Offset(0, 1.5 * u),
            ),
          ],
        ),
      );
      wmPainter.paint(
        canvas,
        Offset(
          mapRect.left + 11.0 * u,
          mapRect.bottom - wmPainter.height - 8.0 * u,
        ),
      );
    }

    canvas.restore();

    canvas.drawRRect(
      mapRRect,
      Paint()
        ..color = cardStroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.9, 1.4 * u),
    );
  }

  // 3. Right Info Card Background
  final cardRRect = RRect.fromRectAndCorners(
    Rect.fromLTWH(cardX, cardY, cardW, cardH),
    topLeft: Radius.circular(12.0 * u),
    topRight: Radius.circular(stamp.showTopBadge ? 0.0 : 12.0 * u),
    bottomLeft: Radius.circular(12.0 * u),
    bottomRight: Radius.circular(12.0 * u),
  );
  canvas.drawRRect(cardRRect, Paint()..color = cardFill);
  canvas.drawRRect(
    cardRRect,
    Paint()
      ..color = cardStroke
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.9, 1.4 * u),
  );

  // 4. Left Text Block
  final tx = cardX + innerPadX;
  var ty = cardY + innerPadY;

  titlePainter.paint(canvas, Offset(tx, ty));
  ty += titlePainter.height + 6.0 * u;

  if (addrPainter != null) {
    addrPainter.paint(canvas, Offset(tx, ty));
    ty += addrPainter.height + lineGap;
  }

  coordPainter.paint(canvas, Offset(tx, ty));
  ty += coordPainter.height + lineGap;

  if (plusPainter != null) {
    plusPainter.paint(canvas, Offset(tx, ty));
    ty += plusPainter.height + lineGap;
  }

  dtPainter.paint(canvas, Offset(tx, ty));
  ty += dtPainter.height + lineGap;

  if (notePainter != null) {
    notePainter.paint(canvas, Offset(tx, ty));
    ty += notePainter.height + lineGap;
  }

  if (customPainter != null) {
    customPainter.paint(canvas, Offset(tx, ty));
  }

  // 5. Right Column (Custom/Brand Logo + Weather + Compass)
  if (hasRightCol) {
    final rxRight = cardX + cardW - innerPadX;
    var ry = cardY + innerPadY;

    if (stamp.showCustomIcon) {
      final lx = rxRight - logoSz - 6.0 * u;
      final logoRect = Rect.fromLTWH(lx, ry, logoSz, logoSz);
      final logoImg = brandIconImage ?? stampIcons['brand-badge'];
      _drawBadgeIconOrFallback(
        canvas: canvas,
        rect: logoRect,
        image: logoImg,
        radius: 12.0 * u,
      );
      ry += logoSz + 14.0 * u;
    }

    if (stamp.showTempCompass) {
      final iconSz = 26.0 * u;
      final colLeft = cardX + cardW - rightColW - innerPadX * 0.35;
      final tempStr =
          telemetry.tempC != null ? '${telemetry.tempC}° C' : '--° C';

      _drawTelemetryIcon(
        canvas: canvas,
        key: telemetry.weather.name,
        rect: Rect.fromLTWH(colLeft, ry, iconSz, iconSz),
        stampIcons: stampIcons,
        telemetry: telemetry,
      );
      final tempPainter = _layoutText(
        tempStr,
        maxWidth: math.max(24.0, rightColW - iconSz - 10.0 * u),
        maxLines: 1,
        style: TextStyle(
          color: Colors.white,
          fontSize: fMetric,
          fontWeight: FontWeight.w600,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
      tempPainter.paint(
        canvas,
        Offset(
          colLeft + iconSz + 8.0 * u,
          ry + (iconSz - tempPainter.height) / 2.0,
        ),
      );

      ry += 35.0 * u;

      final deg = telemetry.compassDeg.round();
      final compassStr = '$deg° ${_headingToCardinal(telemetry.compassDeg)}';
      _drawTelemetryIcon(
        canvas: canvas,
        key: 'compass',
        rect: Rect.fromLTWH(colLeft, ry, iconSz, iconSz),
        stampIcons: stampIcons,
        telemetry: telemetry,
      );
      final compPainter = _layoutText(
        compassStr,
        maxWidth: math.max(24.0, rightColW - iconSz - 10.0 * u),
        maxLines: 1,
        style: TextStyle(
          color: Colors.white,
          fontSize: fMetric,
          fontWeight: FontWeight.w600,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
      compPainter.paint(
        canvas,
        Offset(
          colLeft + iconSz + 8.0 * u,
          ry + (iconSz - compPainter.height) / 2.0,
        ),
      );
    }
  }

  // 6. Bottom Telemetry Row (Wind, Humidity, Pressure, Magnetic µT)
  if (stamp.showEnvRow) {
    final rowTop = cardY + cardH - sensorBarH;
    if (isField) {
      canvas.drawLine(
        Offset(cardX + innerPadX, rowTop),
        Offset(cardX + cardW - innerPadX, rowTop),
        Paint()
          ..color = const Color(0x4738BDF8)
          ..strokeWidth = math.max(0.8, 1.0 * u),
      );
    }

    final barCenterY = cardY + cardH - innerPadY - 12.0 * u;
    final iconSz = 23.0 * u;
    final items = <({String key, String label})>[
      (
        key: 'wind',
        label: '${telemetry.windKmh ?? '--'} km/h',
      ),
      (
        key: 'humidity',
        label: '${telemetry.humidityPct ?? '--'}%',
      ),
      (
        key: 'pressure',
        label: '${telemetry.pressureHpa ?? '--'} hPa',
      ),
      (
        key: 'magnetic',
        label: '${telemetry.magUt.toStringAsFixed(1)} µT',
      ),
    ];

    final segW = (cardW - innerPadX * 2) / items.length;
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      final ix = cardX + innerPadX + segW * i;
      _drawTelemetryIcon(
        canvas: canvas,
        key: item.key,
        rect: Rect.fromLTWH(ix, barCenterY - iconSz / 2.0, iconSz, iconSz),
        stampIcons: stampIcons,
        telemetry: telemetry,
      );
      final labelPainter = _layoutText(
        item.label,
        maxWidth: math.max(18.0, segW - iconSz - 10.0 * u),
        maxLines: 1,
        style: TextStyle(
          color: Colors.white,
          fontSize: math.max(3.5, 19.5 * u),
          fontWeight: FontWeight.w600,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
      labelPainter.paint(
        canvas,
        Offset(
          ix + iconSz + 6.0 * u,
          barCenterY - labelPainter.height / 2.0,
        ),
      );
    }
  }
}

void _paintMinimalTemplate({
  required Canvas canvas,
  required double w,
  required double h,
  required double u,
  required double padOuter,
  required double opacity,
  required StampConfig stamp,
  required TelemetryState telemetry,
  required String titleText,
  required String coordText,
  required Map<String, ui.Image> stampIcons,
}) {
  final barH = (112.0 * u).roundToDouble();
  final bx = padOuter;
  final bw = math.max(80.0, w - padOuter * 2);
  final by = math.max(padOuter, h - padOuter - barH);

  final barRRect = RRect.fromRectAndRadius(
    Rect.fromLTWH(bx, by, bw, barH),
    Radius.circular(12.0 * u),
  );
  canvas.drawRRect(
    barRRect,
    Paint()..color = Color.fromRGBO(11, 10, 20, opacity),
  );
  canvas.drawRRect(
    barRRect,
    Paint()
      ..color = const Color(0x38C4B5FD)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, 1.2 * u),
  );

  final rightBlockW =
      (stamp.showTempCompass || stamp.showEnvRow) ? bw * 0.28 : 0.0;
  final leftMaxW = math.max(40.0, bw - 40.0 * u - rightBlockW);

  final titlePainter = _layoutText(
    titleText.replaceAll(RegExp(r',+$'), ''),
    maxWidth: leftMaxW,
    maxLines: 1,
    style: TextStyle(
      color: Colors.white,
      fontSize: math.max(4.0, 29.0 * u),
      fontWeight: FontWeight.w700,
    ),
  );
  titlePainter.paint(canvas, Offset(bx + 20.0 * u, by + 18.0 * u));

  final subPainter = _layoutText(
    coordText,
    maxWidth: leftMaxW,
    maxLines: 1,
    style: TextStyle(
      color: const Color(0xFFCBD5E1),
      fontSize: math.max(3.5, 19.0 * u),
      fontWeight: FontWeight.w500,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
  subPainter.paint(canvas, Offset(bx + 20.0 * u, by + 62.0 * u));

  if (stamp.showTempCompass) {
    final tempStr =
        telemetry.tempC != null ? '${telemetry.tempC}° C' : '--° C';
    final tempPainter = _layoutText(
      tempStr,
      maxWidth: math.max(30.0, rightBlockW),
      maxLines: 1,
      style: TextStyle(
        color: const Color(0xFFFACC15),
        fontSize: math.max(4.0, 25.0 * u),
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    final iconSz = 24.0 * u;
    final tempRight = bx + bw - 20.0 * u;
    tempPainter.paint(
      canvas,
      Offset(tempRight - tempPainter.width, by + 20.0 * u),
    );
    _drawTelemetryIcon(
      canvas: canvas,
      key: telemetry.weather.name,
      rect: Rect.fromLTWH(
        tempRight - tempPainter.width - iconSz - 8.0 * u,
        by + 20.0 * u + (tempPainter.height - iconSz) / 2.0,
        iconSz,
        iconSz,
      ),
      stampIcons: stampIcons,
      telemetry: telemetry,
    );

    final compassLine =
        '${telemetry.compassDeg.round()}° ${_headingToCardinal(telemetry.compassDeg)}'
        '${stamp.showEnvRow && telemetry.humidityPct != null ? ' • ${telemetry.humidityPct}%' : ''}';
    final compPainter = _layoutText(
      compassLine,
      maxWidth: math.max(30.0, rightBlockW),
      maxLines: 1,
      style: TextStyle(
        color: const Color(0xFF94A3B8),
        fontSize: math.max(3.5, 18.5 * u),
        fontWeight: FontWeight.w500,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    compPainter.paint(
      canvas,
      Offset(tempRight - compPainter.width, by + 62.0 * u),
    );
  }
}

TextPainter _layoutText(
  String text, {
  required double maxWidth,
  required int maxLines,
  required TextStyle style,
}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    maxLines: maxLines,
    ellipsis: '…',
  );
  painter.layout(maxWidth: maxWidth);
  return painter;
}

String _buildTitle(TelemetryState t) {
  final line1 = t.addressLine1.trim();
  final country = t.country.trim();
  if (line1.isEmpty && country.isEmpty) return 'GeoStamp Studio';
  if (line1.isEmpty) return country;
  if (country.isEmpty) return line1.replaceAll(RegExp(r',+$'), '');
  if (line1.toLowerCase().contains(country.toLowerCase())) {
    return line1.replaceAll(RegExp(r',+$'), '');
  }
  final cleanLine1 = line1.endsWith(',') ? line1 : '$line1,';
  return '$cleanLine1 $country';
}

String _headingToCardinal(double deg) {
  const dirs = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
  final norm = ((deg % 360.0) + 360.0) % 360.0;
  return dirs[(norm / 45.0).round() % 8];
}

String _formatStampDateTime(String iso) {
  final parsed = iso.trim().isNotEmpty ? DateTime.tryParse(iso.trim()) : null;
  final d = parsed ?? DateTime.now();
  String pad2(int n) => n.toString().padLeft(2, '0');
  final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final ampm = d.hour >= 12 ? 'PM' : 'AM';
  final offset = d.timeZoneOffset;
  final sign = offset.isNegative ? '-' : '+';
  final absMin = offset.inMinutes.abs();
  final tzH = pad2(absMin ~/ 60);
  final tzM = pad2(absMin % 60);
  return '${pad2(d.day)}/${pad2(d.month)}/${d.year} '
      '${pad2(h12)}:${pad2(d.minute)} $ampm GMT $sign$tzH:$tzM';
}

void _drawImageCover(Canvas canvas, ui.Image image, Rect dst) {
  final srcW = image.width.toDouble();
  final srcH = image.height.toDouble();
  if (srcW <= 0 || srcH <= 0) return;

  final srcAspect = srcW / srcH;
  final dstAspect = dst.width / dst.height;

  Rect src;
  if (srcAspect > dstAspect) {
    final cropW = srcH * dstAspect;
    src = Rect.fromLTWH((srcW - cropW) / 2.0, 0, cropW, srcH);
  } else {
    final cropH = srcW / dstAspect;
    src = Rect.fromLTWH(0, (srcH - cropH) / 2.0, srcW, cropH);
  }

  canvas.drawImageRect(
    image,
    src,
    dst,
    Paint()..filterQuality = FilterQuality.medium,
  );
}

void _drawBadgeIconOrFallback({
  required Canvas canvas,
  required Rect rect,
  required ui.Image? image,
  required double radius,
}) {
  final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
  canvas.save();
  canvas.clipRRect(rrect);
  if (image != null) {
    _drawImageCover(canvas, image, rect);
  } else {
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topLeft,
          rect.bottomRight,
          const [Color(0xFF8B5CF6), Color(0xFFC084FC)],
        ),
    );
    _drawVectorRedPin(
      canvas,
      rect.center.dx,
      rect.center.dy + rect.height * 0.26,
      rect.height * 0.62,
      fillColor: Colors.white,
      strokeColor: const Color(0xFF4C1D95),
      holeColor: const Color(0xFF7C3AED),
    );
  }
  canvas.restore();
}

void _drawVectorRedPin(
  Canvas canvas,
  double cx,
  double tipY,
  double size, {
  Color fillColor = const Color(0xFFEA4335),
  Color strokeColor = const Color(0xFF991B1B),
  Color holeColor = const Color(0xFF7F1D1D),
}) {
  final r = size * 0.28;
  final headCy = tipY - size * 0.52;

  final pinPath = Path()
    ..moveTo(cx, tipY)
    ..cubicTo(
      cx - r * 1.15,
      tipY - size * 0.24,
      cx - r * 1.08,
      headCy + r * 0.25,
      cx - r,
      headCy,
    )
    ..arcToPoint(
      Offset(cx + r, headCy),
      radius: Radius.circular(r),
      clockwise: true,
    )
    ..cubicTo(
      cx + r * 1.08,
      headCy + r * 0.25,
      cx + r * 1.15,
      tipY - size * 0.24,
      cx,
      tipY,
    )
    ..close();

  canvas.drawPath(
    pinPath.shift(Offset(0, size * 0.05)),
    Paint()
      ..color = const Color(0x88000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, size * 0.12),
  );
  canvas.drawPath(
    pinPath,
    Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill,
  );
  canvas.drawPath(
    pinPath,
    Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, size * 0.06),
  );
  canvas.drawCircle(
    Offset(cx, headCy),
    r * 0.36,
    Paint()..color = holeColor,
  );
}

void _drawTelemetryIcon({
  required Canvas canvas,
  required String key,
  required Rect rect,
  required Map<String, ui.Image> stampIcons,
  required TelemetryState telemetry,
}) {
  final imgAsset = stampIcons[key];
  if (imgAsset != null) {
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(rect.width * 0.24),
    );
    canvas.save();
    canvas.clipRRect(rrect);
    _drawImageCover(canvas, imgAsset, rect);
    canvas.restore();
    return;
  }

  // Crisp vector fallback when PNG assets aren't preloaded (e.g. unit tests)
  final c = rect.center;
  final r = rect.width * 0.42;
  final stroke = Paint()
    ..color = const Color(0xFFC4B5FD)
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = math.max(1.0, rect.width * 0.09);

  switch (key) {
    case 'sun':
      canvas.drawCircle(
        c,
        r * 0.48,
        Paint()..color = const Color(0xFFFACC15),
      );
      for (var i = 0; i < 8; i++) {
        final a = i * math.pi / 4.0;
        canvas.drawLine(
          Offset(c.dx + math.cos(a) * r * 0.68, c.dy + math.sin(a) * r * 0.68),
          Offset(c.dx + math.cos(a) * r * 0.96, c.dy + math.sin(a) * r * 0.96),
          Paint()
            ..color = const Color(0xFFFACC15)
            ..strokeCap = StrokeCap.round
            ..strokeWidth = math.max(1.0, rect.width * 0.085),
        );
      }
    case 'partly':
      canvas.drawCircle(
        Offset(c.dx - r * 0.28, c.dy - r * 0.25),
        r * 0.36,
        Paint()..color = const Color(0xFFFACC15),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(c.dx - r * 0.55, c.dy - r * 0.05, r * 1.35, r * 0.68),
          Radius.circular(r * 0.34),
        ),
        Paint()..color = const Color(0xFFE2E8F0),
      );
    case 'cloud':
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(c.dx - r * 0.78, c.dy - r * 0.20, r * 1.56, r * 0.72),
          Radius.circular(r * 0.36),
        ),
        Paint()..color = const Color(0xFFCBD5E1),
      );
    case 'rain':
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(c.dx - r * 0.72, c.dy - r * 0.42, r * 1.44, r * 0.60),
          Radius.circular(r * 0.30),
        ),
        Paint()..color = const Color(0xFF94A3B8),
      );
      final rainPaint = Paint()
        ..color = const Color(0xFF38BDF8)
        ..strokeCap = StrokeCap.round
        ..strokeWidth = math.max(1.0, rect.width * 0.09);
      for (final dx in [-0.38, 0.0, 0.38]) {
        canvas.drawLine(
          Offset(c.dx + dx * r, c.dy + r * 0.32),
          Offset(c.dx + (dx - 0.14) * r, c.dy + r * 0.78),
          rainPaint,
        );
      }
    case 'night':
      final moon = Path.combine(
        PathOperation.difference,
        Path()..addOval(Rect.fromCircle(center: c, radius: r * 0.72)),
        Path()
          ..addOval(
            Rect.fromCircle(
              center: Offset(c.dx + r * 0.36, c.dy - r * 0.24),
              radius: r * 0.62,
            ),
          ),
      );
      canvas.drawPath(moon, Paint()..color = const Color(0xFFFDE68A));
    case 'compass':
      canvas.drawCircle(c, r * 0.85, stroke);
      final rad = (telemetry.compassDeg - 90.0) * math.pi / 180.0;
      canvas.drawLine(
        c,
        Offset(c.dx + math.cos(rad) * r * 0.58, c.dy + math.sin(rad) * r * 0.58),
        Paint()
          ..color = const Color(0xFFF87171)
          ..strokeCap = StrokeCap.round
          ..strokeWidth = math.max(1.1, rect.width * 0.11),
      );
    case 'wind':
      for (final dy in [-0.36, 0.0, 0.36]) {
        canvas.drawLine(
          Offset(c.dx - r * 0.75, c.dy + dy * r),
          Offset(c.dx + r * (dy == 0 ? 0.75 : 0.45), c.dy + dy * r),
          stroke,
        );
      }
    case 'humidity':
      final drop = Path()
        ..moveTo(c.dx, c.dy - r * 0.82)
        ..quadraticBezierTo(
          c.dx + r * 0.72,
          c.dy + r * 0.12,
          c.dx,
          c.dy + r * 0.78,
        )
        ..quadraticBezierTo(
          c.dx - r * 0.72,
          c.dy + r * 0.12,
          c.dx,
          c.dy - r * 0.82,
        )
        ..close();
      canvas.drawPath(
        drop,
        Paint()
          ..color = const Color(0xFF38BDF8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.0, rect.width * 0.095),
      );
    case 'pressure':
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r * 0.8),
        math.pi * 0.8,
        math.pi * 1.4,
        false,
        stroke,
      );
      canvas.drawLine(
        c,
        Offset(c.dx + r * 0.48, c.dy - r * 0.42),
        Paint()
          ..color = const Color(0xFFA78BFA)
          ..strokeCap = StrokeCap.round
          ..strokeWidth = math.max(1.0, rect.width * 0.10),
      );
    case 'magnetic':
    default:
      canvas.drawArc(
        Rect.fromCircle(center: Offset(c.dx, c.dy + r * 0.08), radius: r * 0.62),
        0,
        math.pi,
        false,
        stroke,
      );
      canvas.drawLine(
        Offset(c.dx - r * 0.62, c.dy - r * 0.55),
        Offset(c.dx - r * 0.62, c.dy + r * 0.08),
        stroke,
      );
      canvas.drawLine(
        Offset(c.dx + r * 0.62, c.dy - r * 0.55),
        Offset(c.dx + r * 0.62, c.dy + r * 0.08),
        stroke,
      );
  }
}

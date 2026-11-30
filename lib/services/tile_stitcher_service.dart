import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/geo_stamp_state.dart';

class TileStitcherService {
  static const int _tileSize = 256;
  static const int _maxCachedTiles = 96;

  final http.Client _client;
  final Duration timeout;
  final LinkedHashMap<String, Uint8List> _tileByteCache =
      LinkedHashMap<String, Uint8List>();

  TileStitcherService({
    http.Client? client,
    this.timeout = const Duration(seconds: 6),
  }) : _client = client ?? http.Client();

  static String tileUrl(MapLayerKind layer, int z, int x, int y) {
    switch (layer) {
      case MapLayerKind.esriSat:
        return 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/$z/$y/$x';
      case MapLayerKind.osm:
        return 'https://tile.openstreetmap.org/$z/$x/$y.png';
      case MapLayerKind.cartoDark:
        return 'https://a.basemaps.cartocdn.com/dark_all/$z/$x/$y.png';
      case MapLayerKind.googleSat:
        return 'https://mt1.google.com/vt/lyrs=y&x=$x&y=$y&z=$z';
    }
  }

  /// Fetches and stitches a 3x3 grid of Web Mercator tiles into a square [ui.Image]
  /// accurately centered on ([lat], [lon]) at [zoom].
  Future<ui.Image?> fetchMapThumbnail(
    double lat,
    double lon,
    int zoom,
    MapLayerKind layer, {
    int outputSizePx = 384,
  }) async {
    final safeLat = (lat.isFinite ? lat : 0.0).clamp(-85.051128, 85.051128);
    var safeLon = lon.isFinite ? lon : 0.0;
    while (safeLon < -180.0) {
      safeLon += 360.0;
    }
    while (safeLon >= 180.0) {
      safeLon -= 360.0;
    }
    final safeZoom = zoom.clamp(2, 19);
    final size = outputSizePx.clamp(128, 1024);

    final n = 1 << safeZoom;
    final xTileFloat = ((safeLon + 180.0) / 360.0) * n;
    final latRad = safeLat * math.pi / 180.0;
    final yTileFloat = ((1.0 -
                math.log(math.tan(latRad) + 1.0 / math.cos(latRad)) / math.pi) /
            2.0) *
        n;

    final cx = xTileFloat.floor();
    final cy = yTileFloat.floor();
    final subX = (xTileFloat - cx) * _tileSize;
    final subY = (yTileFloat - cy) * _tileSize;

    final futures = <Future<({int dx, int dy, ui.Image? image})>>[];
    for (var dx = -1; dx <= 1; dx++) {
      for (var dy = -1; dy <= 1; dy++) {
        final tx = ((cx + dx) % n + n) % n;
        final ty = cy + dy;
        if (ty < 0 || ty >= n) continue;
        final url = tileUrl(layer, safeZoom, tx, ty);
        futures.add(
          _fetchAndDecodeTile(url).then((img) => (dx: dx, dy: dy, image: img)),
        );
      }
    }

    final tiles = await Future.wait(futures);
    final hasAnyTile = tiles.any((t) => t.image != null);

    try {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(
        recorder,
        ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
      );

      // Dark slate base background
      canvas.drawRect(
        ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
        ui.Paint()..color = const ui.Color(0xFF1F2937),
      );

      if (hasAnyTile) {
        // Stitch 3x3 tiles in a 768x768 virtual space, then extract a 320px crop centered on (256+subX, 256+subY).
        const cropSpan = 320.0;
        final srcCenterX = _tileSize + subX;
        final srcCenterY = _tileSize + subY;
        final srcLeft = srcCenterX - cropSpan / 2.0;
        final srcTop = srcCenterY - cropSpan / 2.0;
        final scale = size / cropSpan;

        canvas.save();
        canvas.scale(scale, scale);
        canvas.translate(-srcLeft, -srcTop);

        final tilePaint = ui.Paint()..filterQuality = ui.FilterQuality.medium;
        for (final tile in tiles) {
          final img = tile.image;
          if (img == null) continue;
          final dstRect = ui.Rect.fromLTWH(
            (tile.dx + 1) * _tileSize.toDouble(),
            (tile.dy + 1) * _tileSize.toDouble(),
            _tileSize.toDouble(),
            _tileSize.toDouble(),
          );
          final srcRect = ui.Rect.fromLTWH(
            0,
            0,
            img.width.toDouble(),
            img.height.toDouble(),
          );
          canvas.drawImageRect(img, srcRect, dstRect, tilePaint);
        }
        canvas.restore();
      } else {
        // Offline topographic grid fallback
        final gridPaint = ui.Paint()
          ..color = const ui.Color(0x26FFFFFF)
          ..strokeWidth = math.max(1.0, size * 0.008);
        for (var i = 1; i < 6; i++) {
          final p = (size / 6.0) * i;
          canvas.drawLine(ui.Offset(p, 0), ui.Offset(p, size.toDouble()), gridPaint);
          canvas.drawLine(ui.Offset(0, p), ui.Offset(size.toDouble(), p), gridPaint);
        }
      }

      final picture = recorder.endRecording();
      final result = await picture.toImage(size, size);
      picture.dispose();
      return result;
    } finally {
      for (final tile in tiles) {
        tile.image?.dispose();
      }
    }
  }

  Future<ui.Image?> _fetchAndDecodeTile(String url) async {
    try {
      var bytes = _tileByteCache.remove(url);
      if (bytes != null) {
        // Re-insert for LRU order
        _tileByteCache[url] = bytes;
      } else {
        final headers = kIsWeb
            ? const <String, String>{}
            : const <String, String>{
                'User-Agent': 'GeoStampStudio/1.1',
              };
        final res =
            await _client.get(Uri.parse(url), headers: headers).timeout(timeout);
        if (res.statusCode != 200 || res.bodyBytes.isEmpty) return null;
        bytes = res.bodyBytes;
        _tileByteCache[url] = bytes;
        while (_tileByteCache.length > _maxCachedTiles) {
          _tileByteCache.remove(_tileByteCache.keys.first);
        }
      }
      return await _decodeImage(bytes);
    } catch (_) {
      return null;
    }
  }

  static Future<ui.Image> _decodeImage(Uint8List bytes) {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromList(bytes, (ui.Image img) {
      if (!completer.isCompleted) {
        completer.complete(img);
      }
    });
    return completer.future;
  }

  void clearCache() {
    _tileByteCache.clear();
  }

  void dispose() {
    _tileByteCache.clear();
    _client.close();
  }
}

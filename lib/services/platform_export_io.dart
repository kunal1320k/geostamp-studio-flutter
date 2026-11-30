import 'dart:typed_data';

import 'package:gal/gal.dart';

Future<bool> saveImageBytesPlatform(
  Uint8List bytes,
  String filename,
  String mimeType,
) async {
  final hasPerm = await Gal.hasPermission(toAlbum: true);
  if (!hasPerm) {
    final granted = await Gal.requestPermission(toAlbum: true);
    if (!granted) return false;
  }

  final dotIdx = filename.lastIndexOf('.');
  final baseName = dotIdx > 0 ? filename.substring(0, dotIdx) : filename;

  await Gal.putImageBytes(
    bytes,
    album: 'GeoStamp',
    name: baseName,
  );
  return true;
}

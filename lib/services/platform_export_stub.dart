import 'dart:typed_data';

Future<bool> saveImageBytesPlatform(
  Uint8List bytes,
  String filename,
  String mimeType,
) async {
  throw UnsupportedError('Image export is not supported on this platform.');
}

import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

@JS('document')
external JSObject get _document;

@JS('URL')
external JSObject get _url;

@JS('Blob')
extension type _JsBlob._(JSObject _) implements JSObject {
  external factory _JsBlob(JSArray<JSAny> parts, JSObject options);
}

Future<bool> saveImageBytesPlatform(
  Uint8List bytes,
  String filename,
  String mimeType,
) async {
  final parts = <JSAny>[bytes.toJS].toJS;
  final options = JSObject()..setProperty('type'.toJS, mimeType.toJS);
  final blob = _JsBlob(parts, options);
  final blobUrl = _url.callMethod<JSString>('createObjectURL'.toJS, blob);

  final anchor = _document.callMethod<JSObject>('createElement'.toJS, 'a'.toJS);
  anchor.setProperty('href'.toJS, blobUrl);
  anchor.setProperty('download'.toJS, filename.toJS);

  final body = _document.getProperty<JSObject?>('body'.toJS);
  body?.callMethod<JSAny?>('appendChild'.toJS, anchor);
  anchor.callMethod<JSAny?>('click'.toJS);
  anchor.callMethod<JSAny?>('remove'.toJS);

  Future<void>.delayed(const Duration(seconds: 5), () {
    _url.callMethod<JSAny?>('revokeObjectURL'.toJS, blobUrl);
  });
  return true;
}

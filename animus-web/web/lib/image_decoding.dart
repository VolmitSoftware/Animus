import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:animus_editor/host/pixels.dart';
import 'package:web/web.dart' as web;

(web.HTMLCanvasElement, web.CanvasRenderingContext2D) _canvas(int width, int height) {
  final web.HTMLCanvasElement canvas = web.HTMLCanvasElement()
    ..width = width
    ..height = height;
  final web.CanvasRenderingContext2D drawing =
      canvas.getContext('2d', web.CanvasRenderingContext2DSettings(willReadFrequently: true))! as web.CanvasRenderingContext2D;
  return (canvas, drawing);
}

/// The pixels of a PNG, JPEG or WebP; null when [bytes] are no picture.
Future<Pixels?> decodeImage(Uint8List bytes) async {
  final web.ImageBitmap bitmap;
  try {
    bitmap = await web.window
        .createImageBitmap(
          web.Blob(<JSAny>[bytes.toJS].toJS),
          // Texture colors are values, not light: no profile may change them.
          web.ImageBitmapOptions(colorSpaceConversion: 'none'),
        )
        .toDart;
  } on Object {
    return null;
  }
  final int width = bitmap.width, height = bitmap.height;
  final web.CanvasRenderingContext2D drawing = _canvas(width, height).$2;
  drawing.drawImage(bitmap, 0, 0);
  bitmap.close();
  final Uint8ClampedList pixels = drawing.getImageData(0, 0, width, height).data.toDart;
  return Pixels(width, height, Uint8List.sublistView(pixels));
}

/// [picture] on a canvas of its size, for other canvases to draw it scaled.
web.HTMLCanvasElement pictureCanvas(Pixels picture) {
  final (web.HTMLCanvasElement canvas, web.CanvasRenderingContext2D drawing) = _canvas(picture.width, picture.height);
  drawing.putImageData(web.ImageData(Uint8ClampedList.fromList(picture.rgba).toJS, picture.width, picture.height.toJS), 0, 0);
  return canvas;
}

/// [picture] as a PNG.
Future<Uint8List> encodeImage(Pixels picture) => encodeCanvas(pictureCanvas(picture));

/// What [canvas] holds as a PNG.
Future<Uint8List> encodeCanvas(web.HTMLCanvasElement canvas) async {
  final Completer<web.Blob?> encoded = Completer<web.Blob?>();
  canvas.toBlob(((web.Blob? blob) => encoded.complete(blob)).toJS, 'image/png');
  final web.Blob? blob = await encoded.future;
  if (blob == null) throw StateError('The browser did not encode the picture.');
  return (await blob.arrayBuffer().toDart).toDart.asUint8List();
}

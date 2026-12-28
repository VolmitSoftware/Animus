import 'dart:js_interop';
import 'dart:typed_data';

import 'package:animus_editor/host/pixels.dart';
import 'package:animus_editor/host/slots.dart';
import 'package:arcane_ui_jaspr/arcane_ui_jaspr.dart' show KeptNode;
import 'package:jaspr/jaspr.dart';
import 'package:web/web.dart' as web;

import '../styled.dart';

/// A picture made of pixels on a canvas of its own size, which the page
/// scales.
class PictureBox extends StatefulComponent {
  const PictureBox(this.picture, {super.key});

  final PixelPicture picture;

  @override
  State<PictureBox> createState() => _PictureBoxState();
}

class _PictureBoxState extends State<PictureBox> {
  web.HTMLCanvasElement? _canvas;

  web.Element _make() {
    final web.HTMLCanvasElement canvas = _canvas = styled('canvas', const <String, String>{'display': 'block', 'flex-shrink': '0', 'object-fit': 'contain'}) as web.HTMLCanvasElement;
    _dress(canvas);
    _paint(canvas);
    return canvas;
  }

  @override
  void didUpdateComponent(PictureBox oldComponent) {
    super.didUpdateComponent(oldComponent);
    final PixelPicture now = component.picture, before = oldComponent.picture;
    final web.HTMLCanvasElement? canvas = _canvas;
    if (canvas == null || now == before) return;
    _dress(canvas);
    if (!identical(now.image, before.image) || now.part != before.part) _paint(canvas);
  }

  void _dress(web.HTMLCanvasElement canvas) {
    final PixelPicture picture = component.picture;
    String size(double? pixels) => pixels == null ? '100%' : '${pixels}px';
    canvas.style
      ..width = size(picture.width)
      ..height = size(picture.height)
      ..setProperty('image-rendering', picture.smooth ? 'auto' : 'pixelated');
    final bool named = picture.label.isNotEmpty;
    for (final MapEntry<String, String?> each in <String, String?>{'aria-hidden': named ? null : 'true', 'role': named ? 'img' : null, 'aria-label': named ? picture.label : null}.entries) {
      if (each.value case final String value) {
        canvas.setAttribute(each.key, value);
      } else {
        canvas.removeAttribute(each.key);
      }
    }
  }

  void _paint(web.HTMLCanvasElement canvas) {
    final Pixels image = _cut(component.picture);
    canvas
      ..width = image.width
      ..height = image.height;
    final web.CanvasRenderingContext2D drawing = canvas.getContext('2d')! as web.CanvasRenderingContext2D;
    drawing.putImageData(web.ImageData(Uint8ClampedList.fromList(image.rgba).toJS, image.width, image.height.toJS), 0, 0);
  }

  /// The part of the image that shows, mirrored when it asks for that.
  static Pixels _cut(PixelPicture picture) {
    final PixelPart? part = picture.part;
    final Pixels image = picture.image;
    if (part == null) return image;
    final Uint8List out = Uint8List(part.width * part.height * 4);
    for (int y = 0; y < part.height; y++) {
      final int row = part.y + y;
      if (row < 0 || row >= image.height) continue;
      for (int x = 0; x < part.width; x++) {
        final int column = part.x + (part.flip ? part.width - 1 - x : x);
        if (column < 0 || column >= image.width) continue;
        final int from = (row * image.width + column) * 4, to = (y * part.width + x) * 4;
        out.setRange(to, to + 4, image.rgba, from);
      }
    }
    return Pixels(part.width, part.height, out);
  }

  @override
  Component build(BuildContext context) => KeptNode(_make);
}

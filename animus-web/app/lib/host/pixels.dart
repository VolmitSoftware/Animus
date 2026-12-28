import 'dart:typed_data';

/// A decoded picture: four bytes per pixel (red, green, blue, alpha), rows
/// from the top, colors not multiplied by alpha.
final class Pixels {
  const Pixels(this.width, this.height, this.rgba);

  final int width, height;
  final Uint8List rgba;
}

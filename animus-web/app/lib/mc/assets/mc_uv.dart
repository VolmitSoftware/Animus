/// The two sheets of the pack, by the names a stage knows them under.
const String mcBlockSheet = 'blocks', mcItemSheet = 'items';

/// The textures the fluids move in, one tile across.
const String mcWaterSheet = 'water', mcLavaSheet = 'lava';

/// Where a texture lies on its sheet, 0 to 1, V downward like the PNG.
final class McUvRect {
  const McUvRect(this.u0, this.v0, this.u1, this.v1);

  final double u0;
  final double v0;
  final double u1;
  final double v1;

  double u(double fraction) => u0 + (u1 - u0) * fraction;
  double v(double fraction) => v0 + (v1 - v0) * fraction;

  /// The texture places of a quad whose corners run from the top left on.
  List<double> get corners => <double>[u0, v0, u1, v0, u1, v1, u0, v1];

  /// The magenta-and-black tile every atlas reserves at its origin.
  static const McUvRect missing = McUvRect(0, 0, 0, 0);
}

typedef McUvLookup = McUvRect? Function(String textureId);

/// The colour of a side by its tint index, `0xAARRGGBB`.
typedef McTintLookup = int Function(int? tintIndex);

/// How NPC forms show long values: numbers rounded for reading (the stored
/// value stays until it is edited) and long lists a page at a time.
library;

import 'dart:math' as math;

/// [value] rounded to [digits] decimals for a field to show; whole numbers
/// and null stay as they are.
num? roundedForField(num? value, int digits) {
  if (value == null || value == value.roundToDouble()) return value;
  final num factor = math.pow(10, digits);
  return (value * factor).round() / factor;
}

/// [value] as text rounded to [digits] decimals, without trailing zeros:
/// `71.24459649525852` reads `71.24`, `68.0` reads `68`.
String shownNumber(num value, {int digits = 2}) {
  final num rounded = roundedForField(value, digits)!;
  return rounded == rounded.roundToDouble() ? '${rounded.toInt()}' : '$rounded';
}

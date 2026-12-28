import 'place.dart';

/// Where a behavior's sound or particles come from: the middle of a body
/// [tall] blocks high that stands at [feet], or [height] above its feet.
Place effectPlace(Place feet, double tall, {double? height}) => Place(feet.x, feet.y + (height ?? tall / 2), feet.z);

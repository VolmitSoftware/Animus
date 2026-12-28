/// Where the characters of a workspace stand together, and where the player
/// begins among them. Pure Dart.
library;

import 'dart:math' as math;

import '../../logic/motion/look_close.dart' show facingFrom;
import '../../logic/motion/place.dart';

/// A character by its id, as its file has it. An empty [world] is none.
typedef TownSpot = ({String id, String world, Place place, double yaw});

/// Where somebody stands, and which way.
typedef TownStand = ({Place place, double yaw});

/// How far before a character the player is put, in blocks, and how far from
/// the first one: there he sees more of the town.
const double townBefore = 4, townStart = 9;

final class TownPlan {
  /// [world] is the one to show. Without it, or when nobody stands there, it
  /// is the one with the most characters. On a [plain] nobody stands below the
  /// ground; on the land of a server everybody is where he is.
  factory TownPlan(Iterable<TownSpot> everybody, {String? world, bool plain = true}) {
    final Map<String, int> counts = <String, int>{};
    for (final TownSpot each in everybody) {
      if (each.world.isNotEmpty) counts[each.world] = (counts[each.world] ?? 0) + 1;
    }
    final List<String> worlds = counts.keys.toList()..sort((String a, String b) => counts[a] != counts[b] ? counts[b]! - counts[a]! : a.compareTo(b));
    final String first = worlds.firstOrNull ?? '', shown = worlds.contains(world) ? world! : first;
    final List<TownSpot> spots = <TownSpot>[
      for (final TownSpot each in everybody)
        if ((each.world.isEmpty ? first : each.world) == shown) each,
    ];
    return TownPlan._(worlds, shown, spots, _common(spots), plain);
  }

  TownPlan._(this.worlds, this.world, this.spots, this.ground, this._plain);

  /// Those with characters, the fullest first.
  final List<String> worlds;
  final String world;

  /// Who is in [world].
  final List<TownSpot> spots;

  /// The height that most of them stand at.
  final double ground;

  final bool _plain;

  /// More than this above the ground needs grass of its own.
  static const double _step = 0.5;

  /// Neighbours in a group stand this near to each other.
  static const double _near = 48;

  static double _common(List<TownSpot> spots) {
    final Map<double, int> heights = <double, int>{};
    for (final TownSpot each in spots) {
      heights[each.place.y] = (heights[each.place.y] ?? 0) + 1;
    }
    double best = 0;
    int most = 0;
    for (final MapEntry<double, int>(key: double height, value: int count) in heights.entries) {
      if (count > most || count == most && height < best) (best, most) = (height, count);
    }
    return best;
  }

  /// Those in the air over the plain.
  late final List<TownSpot> raised = <TownSpot>[
    for (final TownSpot each in spots)
      if (_plain && each.place.y > ground + _step) each,
  ];

  TownSpot? spotOf(String id) => spots.where((TownSpot each) => each.id == id).firstOrNull;

  /// How far the one below the plain comes up to stand on it.
  double liftOf(String id) => _plain ? math.max(0, ground - (spotOf(id)?.place.y ?? ground)) : 0;

  /// The biggest group.
  List<TownSpot> get _group {
    final List<TownSpot> left = <TownSpot>[...spots];
    List<TownSpot> best = const <TownSpot>[];
    while (left.length > best.length) {
      final List<TownSpot> group = <TownSpot>[left.removeLast()];
      for (int at = 0; at < group.length; at++) {
        left.removeWhere((TownSpot each) {
          final bool near = each.place.flatDistance(group[at].place) <= _near;
          if (near) group.add(each);
          return near;
        });
      }
      if (group.length > best.length) best = group;
    }
    return best;
  }

  /// Who the player meets first: the one nearest to the middle of the biggest
  /// group.
  late final String? first = () {
    final List<TownSpot> group = _group;
    if (group.isEmpty) return null;
    final Place middle = group.fold(Place.zero, (Place all, TownSpot each) => all + each.place) * (1 / group.length);
    return group.reduce((TownSpot a, TownSpot b) => b.place.flatDistance(middle) < a.place.flatDistance(middle) ? b : a).id;
  }();

  TownStand? get start => first == null ? null : before(first!, away: townStart);

  /// Before [id], at the height of its feet and turned to it; a little to the
  /// side where somebody else stands.
  TownStand? before(String id, {double away = townBefore}) {
    final TownSpot? spot = spotOf(id);
    if (spot == null) return null;
    final Place feet = spot.place + Place(0, liftOf(id), 0);
    Place at(double turn) {
      final Place way = lookAlong(spot.yaw + turn, 0);
      return feet + Place(way.x, 0, way.z) * away;
    }

    bool free(Place place) => spots.every((TownSpot each) => each.id == id || each.place.flatDistance(place) >= 1);
    final Place place = at(const <double>[0, 25, -25, 50, -50, 75, -75].firstWhere((double turn) => free(at(turn)), orElse: () => 0));
    return (place: place, yaw: facingFrom(place, feet)!.yaw);
  }
}

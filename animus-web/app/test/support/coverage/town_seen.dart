/// What a person sees of an NPC in the town and on its way: where it goes and
/// when, whom it lets see it, and what it looks like there.
library;

import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/logic/motion/route_run.dart';
import 'package:animus_editor/logic/motion/voxel.dart';
import 'package:animus_editor/model/animus_document.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/screens/town/town_person.dart';
import 'package:animus_editor/screens/town/town_player.dart';
import 'package:animus_editor/screens/town/town_run.dart';
import 'package:animus_editor/state/workspace_repository.dart';

import 'way_kinds.dart' show WayLand, runSeen;

/// A plain at height 64 with a wall at x 5. It has a door at z 2, a gap one
/// block high at z -2, and a fence instead of it at z 0.
final class WalledLand implements VoxelWorld {
  const WalledLand();

  static final Voxel _door = Voxel.of(
    'oak_door',
    const <VoxelBox>[(minX: 0, minY: 0, minZ: 0, maxX: .1875, maxY: 1, maxZ: 1)],
    openBoxes: const <VoxelBox>[(minX: 0, minY: 0, minZ: 0, maxX: 1, maxY: 1, maxZ: .1875)],
  );

  static final Voxel _fence = Voxel.of('oak_fence', const <VoxelBox>[(minX: 0, minY: 0, minZ: 0, maxX: 1, maxY: 1.5, maxZ: 1)]);

  @override
  Voxel? at(int x, int y, int z) {
    if (y < 64) return Voxel.solid;
    if (x != 5 || y > 67) return Voxel.air;
    if (z == 0) return y == 64 ? _fence : Voxel.air;
    if (z == 2 && y < 66) return _door;
    return z == -2 && y == 64 ? Voxel.air : Voxel.solid;
  }

  @override
  bool loaded(int fromX, int fromZ, int toX, int toZ) => true;
}

JsonMap _way(List<List<num>> points) => <String, Object?>{
  'waitTicks': 5,
  'points': <Object?>[
    for (final List<num> each in points) <String, Object?>{'x': each[0], 'y': each[1], 'z': each[2]},
  ],
};

/// It on a way over a step, through water and down again, before a wall, and
/// from the water onto the land.
Iterable<String> movementSeen(JsonMap npc) sync* {
  final JsonMap over = _way(const <List<num>>[
    <num>[11.5, 64, .5],
    <num>[16.5, 62, .5],
    <num>[.5, 64, .5],
  ]);
  const Place start = Place(.5, 64, .5);
  yield* runSeen(RouteRun(over, npc: npc, from: start, land: const WayLand(), reusable: false));
  yield* runSeen(
    RouteRun(
      _way(const <List<num>>[
        <num>[9.5, 64, .5],
      ]),
      npc: npc,
      from: start,
      land: const WalledLand(),
      reusable: false,
    ),
  );
  yield* runSeen(
    RouteRun(
      _way(const <List<num>>[
        <num>[8.5, 62, 4.5],
        <num>[11.5, 64, 4.5],
      ])..['mode'] = 'swim',
      npc: npc,
      from: const Place(8.5, 62, -4.5),
      land: const WayLand(),
      reusable: false,
    ),
  );
}

String _of(double value) => value.toStringAsFixed(2);

String _worn(JsonMap npc) => <String>[
  for (final MapEntry<String, Object?> each in asMap(npc['equipment']).entries) '${each.key} ${asMap(each.value)['id']} ${asMap(each.value)['components']}',
].join(' ');

/// A day of it in the town, with a player who comes, goes and comes back.
Iterable<String> townSeen(JsonMap npc, WorkspaceSnapshot files) sync* {
  final WorkspaceSnapshot all = WorkspaceSnapshot(
    id: 'town',
    name: 'Town',
    generation: 1,
    documents: <AnimusDocument>[
      for (final AnimusDocument each in files.documents)
        if (each.kind != DocumentKind.npc) each,
      AnimusDocument(kind: DocumentKind.npc, id: 'town/guard', path: '', source: '', json: npc, diagnostics: const <Never>[]),
    ],
  );
  for (final (double time, bool storm) in const <(double, bool)>[(0, false), (12000, false), (12000, true)]) {
    final TownRun town = TownRun(all, nameOf: (DocumentKind kind, String id) => id, time: time)..storm = storm;
    final TownPerson person = town.people.single;
    final Place home = person.place;
    void stands(double away) => town.feet = home + Place(0, 0, away);
    yield '${town.mindsWeather} ${town.player.nodes}';
    for (int tick = 0; tick <= 900; tick++) {
      if (tick == 0) stands(4);
      if (tick == 300) stands(30);
      if (tick == 400) stands(4);
      if (tick == 60) town.press(person);
      if (tick % 10 == 0) {
        final Place at = person.seen(0);
        yield '$tick ${_of(at.x)} ${_of(at.y)} ${_of(at.z)} ${_of(person.stand().body)} ${_of(person.stand().head)} ${_of(person.stand().pitch)} '
            '${person.shows} ${person.file['pose']} ${_worn(person.file)} ${person.file['skin']}';
      }
      town.step();
    }
    yield* town.lines.map((TownLine each) => '${each.tick} ${each.label} ${each.words}');
    // The same player with all permissions, and with none.
    for (final bool has in const <bool>[true, false]) {
      for (final double away in const <double>[4, 30]) {
        stands(away);
        town.player.nodes.updateAll((String _, bool _) => has);
        yield '$has $away ${person.shows}';
      }
    }
    if (npc['viewers'] != null) return;
  }
}

/// The player of the town, for lists that name players.
const String townPlayer = TownPlayer.uuid;

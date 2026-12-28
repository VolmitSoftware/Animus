import '../../frame/editor_scope.dart' hide Place;
import '../../logic/change_sets.dart' show DraftState;
import '../../logic/motion/place.dart';
import '../../model/document_kind.dart';
import '../../state/editor_store.dart' show StoreLibrary;
import '../../state/library.dart';
import 'town_place.dart';

/// The spawned NPCs of the open workspace by its list, which knows where they
/// stand before their files are read.
List<TownSpot> townSpots(Editor editor) => <TownSpot>[
  for (final LibraryEntry each in editor.store.library(DocumentKind.npc))
    if (each.summary.spawned != false && each.draft != DraftState.deleted)
      if ((each.summary.x, each.summary.y, each.summary.z) case (final double x, final double y, final double z))
        (id: each.id, world: each.summary.world ?? '', place: Place(x, y, z), yaw: 0),
];

final Expando<TownPlan> _plans = Expando<TownPlan>('town plans');

/// The plan of [townSpots], worked out once for a list.
TownPlan townPlan(Editor editor) => _plans[editor.store.library(DocumentKind.npc)] ??= TownPlan(townSpots(editor));

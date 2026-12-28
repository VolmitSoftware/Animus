/// The other NPCs on an NPC's stage: the spawned ones of the same world within
/// the stage's radius. Place, body and skin come from the catalog, the rest
/// from the file when it is read already; none is read for this. The nearest
/// [npcNeighbourFullBudget] wear their skin and breathe, the others stand
/// still in a default one.
library;

import 'package:block_stage/block_stage.dart';

import '../../logic/motion/place.dart';
import '../../logic/npc/default_skins.dart';
import '../../mc/npc/npc_look.dart';
import '../../mc/npc/npc_neighbours.dart';
import '../../mc/npc/npc_picture.dart';
import '../../mc/npc/npc_skin.dart';
import '../../mc/scene/figure_models.dart';
import '../../mc/scene/in_the_way.dart';
import '../../model/document_kind.dart';
import '../../model/document_summary.dart';
import '../../services/skin_images.dart';
import '../../state/library.dart';

/// [entries] (a server's NPCs) as places, skipping those without one.
List<NpcPlace> npcPlaces(List<LibraryEntry> entries) => <NpcPlace>[
      for (final LibraryEntry entry in entries)
        if (entry.kind == DocumentKind.npc && entry.summary.world != null && entry.summary.x != null && entry.summary.z != null)
          NpcPlace(
            id: entry.id,
            name: entry.name,
            world: entry.summary.world!,
            x: entry.summary.x!,
            y: entry.summary.y ?? 0,
            z: entry.summary.z!,
            type: entry.summary.type,
            skin: entry.summary.skin,
            uuid: entry.summary.uuid,
            spawned: entry.summary.spawned ?? true,
          ),
    ];

final class _Neighbour {
  _Neighbour(this.place, this.look, this.skin, {required this.breathes});

  final NpcPlace place;
  final NpcLook look;
  final NpcSkinChoice skin;
  final bool breathes;

  /// As it stands still, with what it was made of.
  (Vector3, FigureModels?, NpcPicture)? _still;

  String get key => 'near/${place.id}';

  NpcPicture at(Vector3 origin, FigureModels? models, double time) {
    final (Vector3, FigureModels?, NpcPicture)? kept = _still;
    if (!breathes && kept != null && kept.$1 == origin && identical(kept.$2, models)) return kept.$3;
    final NpcPicture now = npcPicture(
      look,
      motionOf(look).copyWith(place: Place(place.x - origin.x, place.y - origin.y, place.z - origin.z)),
      key: key,
      models: models,
      skin: skin,
      time: breathes ? time : 0,
    );
    if (!breathes) _still = (origin, models, now);
    return now;
  }
}

final class StageNeighbours {
  StageNeighbours(this._skins);

  final SkinImages _skins;
  List<LibraryEntry>? _entries;
  List<NpcPlace> _places = const <NpcPlace>[];
  String? _key;
  List<_Neighbour> _bodies = const <_Neighbour>[];
  NpcNeighbourhood near = NpcNeighbourhood.none;

  /// Counts who else than [without] stands within [radius] blocks of [home] in
  /// [world]. [skin] is what the catalog says of a skin, [look] what
  /// the file of an NPC says when it is here. True when others stand there now
  /// or one looks different.
  bool update({
    required List<LibraryEntry>? entries,
    required Set<String> without,
    required String? world,
    required (double, double, double) home,
    required int radius,
    DocumentSummary? Function(String skinId)? skin,
    NpcLook? Function(String npcId)? look,
    required void Function() onSkin,
  }) {
    if (!identical(entries, _entries)) {
      _entries = entries;
      _places = entries == null ? const <NpcPlace>[] : npcPlaces(entries);
    }
    final NpcNeighbourhood next = entries == null || world == null ? NpcNeighbourhood.none : npcNeighbours(_places, without: without, world: world, x: home.$1, z: home.$3, radius: radius);
    final List<_Neighbour> bodies = <_Neighbour>[
      for (final (int index, NpcNeighbour each) in next.shown.indexed) _body(each.place, look?.call(each.place.id), skin, onSkin, full: index < npcNeighbourFullBudget),
    ];
    final String key = '${next.signature}|${<String>[for (final _Neighbour each in bodies) '${each.skin.textureId}:${identityHashCode(each.look)}'].join(',')}';
    if (key == _key) return false;
    _key = key;
    near = next;
    _bodies = bodies;
    return true;
  }

  final Map<String, NpcLook> _plain = <String, NpcLook>{};

  _Neighbour _body(NpcPlace place, NpcLook? read, DocumentSummary? Function(String)? skin, void Function() onSkin, {required bool full}) {
    final NpcLook look = read ??
        _plain.putIfAbsent('${place.id}|${place.type}|${place.name}', () => NpcLook.fromDefinition(<String, Object?>{'type': place.type ?? NpcLook.player, 'name': place.name}));
    final String? hash = full ? place.skin : null;
    LoadedSkin? loaded;
    if (hash != null) {
      loaded = _skins.forKey(hash);
      if (loaded == null && skin != null && _skins.textures.stateOf(hash) == null) {
        _skins.textures.load(hash, skin(hash)?.texture).then((void _) => onSkin());
      }
    }
    return _Neighbour(place, look, loaded == null ? npcDefaultSkinChoice(place.uuid) : NpcSkinChoice(textureId: loaded.textureId, slim: skin?.call(hash!)?.slim ?? false), breathes: full);
  }

  /// The neighbours at [time] ticks on a stage with its zero at [origin],
  /// without those that hide the [subject] or its [texts] in [view].
  List<StageThing> things({required Vector3 origin, FigureModels? models, double time = 0, StageFrame? view, Bounds3? subject, Bounds3? texts}) {
    if (_bodies.isEmpty) return const <StageThing>[];
    final Map<String, NpcPicture> all = <String, NpcPicture>{for (final _Neighbour each in _bodies) each.key: each.at(origin, models, time)};
    final Set<String> hidden = view == null || subject == null
        ? const <String>{}
        : inTheWay(view, subject: subject, texts: texts, bodies: <String, Bounds3>{for (final _Neighbour each in _bodies) each.key: _box(each.place, all[each.key]!, origin)});
    return <StageThing>[
      for (final MapEntry<String, NpcPicture> each in all.entries)
        if (!hidden.contains(each.key))
          for (final StageThing thing in each.value.things)
            if (thing is! WorldText || view == null || texts == null || !overTexts(view, thing, texts)) thing,
    ];
  }

  static Bounds3 _box(NpcPlace place, NpcPicture body, Vector3 origin) {
    final Vector3 feet = Vector3(place.x, place.y, place.z) - origin;
    final double half = body.width / 2;
    return Bounds3(feet - Vector3(half, 0, half), feet + Vector3(half, body.height, half));
  }

  /// Whose thing [key] is; null for one of nobody here.
  NpcPlace? placeOf(String key) {
    for (final _Neighbour each in _bodies) {
      if (key == each.key || key.startsWith('${each.key}/')) return each.place;
    }
    return null;
  }
}

/// Lays out a hologram as `HologramRender` of the plugin does: every text row
/// in one text whose bottom stands on the anchor, object rows in blank rows of
/// their own height, and the boxes that take clicks around the middle.
library;

import 'dart:math' as math;

import '../minecraft_ids.dart';
import '../motion/place.dart';
import '../motion/reach.dart';
import 'gui_json.dart';
import 'gui_text.dart';
import 'gui_values.dart';
import 'holo_piece.dart';
import 'hologram_lines.dart';
import 'window_item.dart';

/// A row of text at scale 1, in blocks.
const double holoRow = 0.25;

/// How far a player clicks a hologram, and by how much they may miss its box.
const double hologramReach = 8;
const double hologramSlack = 0.35;

/// What one viewer sees of a hologram: their page, its rows and the style.
typedef HologramShown = ({String? page, JsonList lines, HoloStyle style});

List<JsonMap> _readable(JsonMap document, GuiValues values) => <JsonMap>[
  for (final Object? page in asList(document['pages']))
    if (page is JsonMap && values.holds(page['show'])) page,
];

/// The [page] asked for, or the first one the viewer may read, with the first
/// variant that applies laid over it.
HologramShown hologramShown(JsonMap document, GuiValues values, {String? page}) {
  JsonList lines = asList(document['lines']);
  HoloStyle style = HoloStyle.of(document['style'], HoloStyle.hologram);
  String? shown = page;
  if (asList(document['pages']).isNotEmpty) {
    final List<JsonMap> readable = _readable(document, values);
    final JsonMap? chosen = readable.where((JsonMap candidate) => candidate['id'] == page).firstOrNull ?? readable.firstOrNull;
    lines = asList(chosen?['lines']);
    shown = asString(chosen?['id']) ?? page;
  }
  final JsonMap? variant = hologramVariants(document).where((JsonMap candidate) => values.holds(candidate['when'] ?? false)).firstOrNull;
  final JsonMap presentation = asMap(variant?['presentation']);
  if (presentation.containsKey('lines')) lines = asList(presentation['lines']);
  if (presentation.containsKey('style')) style = HoloStyle.of(presentation['style'], style);
  return (page: shown, lines: lines, style: style);
}

/// The variants in the order they are tried: the highest priority first, then
/// by id.
List<JsonMap> hologramVariants(JsonMap document) =>
    <JsonMap>[for (final Object? variant in asList(document['variants'])) asMap(variant)]..sort((JsonMap a, JsonMap b) {
      final int priority = (asInt(b['priority']) ?? 0).compareTo(asInt(a['priority']) ?? 0);
      return priority != 0 ? priority : (asString(a['id']) ?? '').compareTo(asString(b['id']) ?? '');
    });

/// The page a click turns to: `next`, `prev` or an id. Null when the viewer
/// may read none.
String? hologramTurned(JsonMap document, GuiValues values, {String? page, required String target}) {
  final List<String> readable = <String>[for (final JsonMap page in _readable(document, values)) asString(page['id']) ?? ''];
  if (readable.isEmpty) return null;
  final int at = math.max(0, page == null ? 0 : readable.indexOf(page));
  return readable[switch (target.toLowerCase()) {
    'next' => (at + 1) % readable.length,
    'prev' || 'previous' => (at - 1) % readable.length,
    _ => readable.contains(target) ? readable.indexOf(target) : at,
  }];
}

/// The rows of the one text, the line of the document that each is of, and the
/// object lines with the blank rows they stand in.
typedef _Rows = ({List<String> rows, List<int> lines, List<({JsonMap line, int first, int count})> objects});

_Rows _rowsOf(HologramShown shown, GuiValues values) {
  final double rowHeight = holoRow * shown.style.scaleY;
  final bool objects = shown.lines.any((Object? line) => hologramLineKind(line) != 'text');
  final List<String> rows = <String>[];
  final List<int> lines = <int>[];
  final List<({JsonMap line, int first, int count})> placed = <({JsonMap line, int first, int count})>[];
  for (final (int index, Object? line) in shown.lines.indexed) {
    while (lines.length < rows.length) {
      lines.add(index - 1);
    }
    final bool visible = line is! JsonMap || values.holds(line['show']);
    if (hologramLineKind(line) == 'text') {
      final String raw = line is JsonMap ? asString(line['text']) ?? '' : asString(line) ?? '';
      final List<String> parts = guiColorize(values.text(raw)).split('\n');
      if (visible) {
        rows.addAll(parts);
      } else if (objects) {
        rows.addAll(List<String>.filled(parts.length, ''));
      }
      continue;
    }
    final JsonMap object = line! as JsonMap;
    final int count = math.max(1, (_scale(object) / rowHeight - 1e-9).ceil());
    if (visible) placed.add((line: object, first: rows.length, count: count));
    rows.addAll(List<String>.filled(count, ' '));
  }
  while (lines.length < rows.length) {
    lines.add(shown.lines.length - 1);
  }
  return (rows: rows, lines: lines, objects: placed);
}

/// Which line of [shown] is drawn at [row] of its text, or as the piece in
/// [slot].
int? hologramLineAt(HologramShown shown, GuiValues values, {int? row, String slot = 'text'}) {
  final _Rows laid = _rowsOf(shown, values);
  final int? object = slot.startsWith(_objectSlot) ? int.tryParse(slot.substring(_objectSlot.length)) : null;
  final int? at = object == null ? row : laid.objects.elementAtOrNull(object)?.first;
  return at == null ? null : laid.lines.elementAtOrNull(at);
}

const String _objectSlot = 'line:';

/// The pieces of [shown] by slot, standing on [at], and the number of rows.
({Map<String, HoloPiece> pieces, int rows}) hologramPieces(JsonMap document, HologramShown shown, GuiValues values, {Place at = Place.zero}) {
  final HoloStyle style = shown.style;
  final double rowHeight = holoRow * style.scaleY;
  final _Rows(:List<String> rows, objects: List<({JsonMap line, int first, int count})> placed) = _rowsOf(shown, values);
  if (rows.isEmpty) return (pieces: const <String, HoloPiece>{}, rows: 0);

  final double total = rows.length * rowHeight;
  final double yaw = asDouble(document['yaw']) ?? 0, pitch = asDouble(document['pitch']) ?? 0;
  final Map<String, HoloPiece> pieces = <String, HoloPiece>{
    'text': HoloText(at, rows.join('\n'), yaw: yaw, pitch: pitch, style: style, scale: Place(style.scaleX, style.scaleY, style.scaleZ)),
    for (final (int index, ({JsonMap line, int first, int count}) object) in placed.indexed)
      '$_objectSlot$index': _object(object.line, at + Place(0, total - (object.first + object.count / 2) * rowHeight, 0), yaw, pitch, style, values),
    if (asList(document['actions']).isNotEmpty) ..._boxes(asMap(document['hitbox']), at + Place(0, total / 2, 0), total, rows.length),
  };
  return (pieces: pieces, rows: rows.length);
}

double _scale(JsonMap line) => asDouble(line['scale']) ?? 1;

HoloPiece _object(JsonMap line, Place middle, double yaw, double pitch, HoloStyle style, GuiValues values) {
  final double scale = _scale(line);
  final Place size = Place(scale, scale, scale);
  if (line['entity'] case final String entity) return HoloEntity(middle - Place(0, scale / 2, 0), normalizeMinecraftId(entity), yaw: yaw);
  if (line['block'] case final String block) {
    final HoloStyle look = style.objects(billboard: HoloBillboard.fixed);
    return HoloBlock(middle, normalizeMinecraftId(block), yaw: yaw, pitch: pitch, style: look, scale: size, move: size * -0.5);
  }
  final String? player = asString(line['head']);
  return HoloItem(
    middle,
    player == null ? WindowItem.of(asMap(line['item']), values) : WindowItem('minecraft:player_head', head: values.text(player).trim()),
    pose: player == null ? HoloItemPose.none : HoloItemPose.head,
    yaw: yaw,
    pitch: pitch,
    style: style.objects(),
    scale: size,
    // Off the text's plane by half the item and a little.
    move: Place(0, 0, scale / 2 + 0.02),
  );
}

Map<String, HoloBox> _boxes(JsonMap hitbox, Place middle, double total, int rows) {
  final double width = asDouble(hitbox['width']) ?? 1.2, height = asDouble(hitbox['height']) ?? 0.35;
  if (hitbox['perLine'] != true) {
    final double tall = math.min(64, math.max(height, total));
    return <String, HoloBox>{'hitbox': HoloBox(middle - Place(0, tall / 2, 0), width, tall)};
  }
  return <String, HoloBox>{
    for (int row = 0; row < rows; row++) 'hitbox:$row': HoloBox(middle + Place(0, height * ((rows - 1) / 2 - row) - height / 2, 0), width, height),
  };
}

/// Whether a click along [look] from [eye] counts for [box].
bool hologramHit(HoloBox box, Place eye, Place look) {
  final double half = box.width / 2 + hologramSlack;
  return rayDistance(eye, look, box.at - Place(half, hologramSlack, half), box.at + Place(half, box.height + hologramSlack, half), hologramReach) != null;
}

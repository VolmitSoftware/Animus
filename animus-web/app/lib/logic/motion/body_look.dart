/// The text over a body and how the client shows the body, as `BodyLook` on
/// the server.
library;

import '../../mc/npc/npc_look.dart';
import '../gui/gui_json.dart';
import '../gui/gui_text.dart';

/// One text display over a body: its section-coded text and how far its bottom
/// is above that of the lowest row.
typedef TextRow = ({String text, double offset});

/// How every row of a body is drawn. [viewRange] is in blocks.
typedef TextStyle = ({String billboard, bool shadowed, bool seeThrough, double viewRange, int delay, int duration});

/// How high a row is unless the hologram says otherwise.
const double _lineHeight = 0.25;

final class BodyText {
  const BodyText._(this.rows, this.style, {required this.hidesName, required this.aboveName});

  /// The text over [look]. [hologram] is the definition's own, for its line
  /// heights and style. [bubble] is what it says, empty while silent and null
  /// for an NPC without a behavior.
  factory BodyText.of(NpcLook look, {Object? hologram, String? bubble}) {
    final List<String> lines = look.textLines;
    final List<TextRow> rows = lines.isEmpty
        ? <TextRow>[]
        : look.separateRows
        ? _stacked(lines, asMap(hologram), nameRow: lines.length > look.hologram.length)
        : <TextRow>[(text: lines.join('\n'), offset: 0)];
    if (bubble != null) {
      final String said = guiColorize(bubble);
      if (rows.isEmpty) {
        rows.add((text: said, offset: 0));
      } else if (said.isNotEmpty) {
        rows[0] = (text: '$said\n${said.contains('§') ? '§r' : ''}${rows.first.text}', offset: rows.first.offset);
      }
    }
    return BodyText._(rows, _styleOf(asMap(hologram)), hidesName: look.isPlayer && !look.nativeName, aboveName: look.nativeName && rows.isNotEmpty);
  }

  /// Rows from the bottom up: a line sits its bottom margin and the line height
  /// above the one below and adds its top margin.
  static List<TextRow> _stacked(List<String> lines, JsonMap hologram, {required bool nameRow}) {
    final double height = asDouble(hologram['lineHeight']) ?? _lineHeight;
    final List<JsonMap> margins = <JsonMap>[for (final Object? line in asList(hologram['lines'])) asMap(line)];
    final List<TextRow> rows = <TextRow>[if (nameRow) (text: lines.last, offset: 0)];
    double base = nameRow ? 0 : -height;
    for (int index = lines.length - rows.length - 1; index >= 0; index--) {
      base += (asDouble(margins[index]['marginBottom']) ?? 0) + height;
      rows.add((text: lines[index], offset: base));
      base += asDouble(margins[index]['marginTop']) ?? 0;
    }
    return rows.reversed.toList();
  }

  static TextStyle _styleOf(JsonMap hologram) => (
    billboard: asString(hologram['billboard']) ?? 'center',
    shadowed: hologram['shadowed'] == true,
    seeThrough: hologram['seeThrough'] == true,
    viewRange: asDouble(hologram['viewRange']) ?? 64,
    delay: asInt(hologram['interpolationDelay']) ?? 0,
    duration: asInt(hologram['interpolationDuration']) ?? 0,
  );

  /// From the top row down; an empty one has no background.
  final List<TextRow> rows;
  final TextStyle style;

  /// Whether the client's own name plate is off, and whether the rows leave
  /// room for it.
  final bool hidesName, aboveName;

  /// How far the bottom of the lowest row is above the point at which a body
  /// [height] high carries passengers, [seat] above its feet.
  double lift(String type, {required double height, required double seat, double scale = 1}) =>
      textLift(type, height: height, seat: seat, aboveName: aboveName, scale: scale);
}

/// A llama holds its head above its box, so its text is higher.
double textLift(String type, {required double height, required double seat, required bool aboveName, double scale = 1}) {
  final double neck = type == 'minecraft:llama' || type == 'minecraft:trader_llama' ? 0.45 : 0;
  return scale * (height - seat + neck) + (aboveName ? 0.55 : 0.3);
}

/// What a client shows on a body beside its model.
enum BodySign { burning, sneaking, sprinting, swimming, invisible, glowing, gliding }

Set<BodySign> bodySigns(
  NpcPose pose, {
  bool invisible = false,
  bool glowing = false,
  bool burning = false,
  bool sneaking = false,
  bool sprinting = false,
  bool gliding = false,
}) => <BodySign>{
  if (burning) BodySign.burning,
  if (sneaking || pose == NpcPose.sneaking) BodySign.sneaking,
  if (sprinting) BodySign.sprinting,
  // A crawling body and a bellyflop only share the pose of a swimmer.
  if (pose == NpcPose.swimming) BodySign.swimming,
  if (invisible) BodySign.invisible,
  if (glowing) BodySign.glowing,
  if (gliding) BodySign.gliding,
};

/// The poses the client knows.
enum ClientPose { standing, crouching, sleeping, swimming, spinAttack, fallFlying }

ClientPose clientPose(NpcPose pose, {bool gliding = false}) => gliding
    ? ClientPose.fallFlying
    : switch (pose) {
        NpcPose.sneaking => ClientPose.crouching,
        NpcPose.sleeping => ClientPose.sleeping,
        NpcPose.swimming || NpcPose.crawling || NpcPose.bellyflop => ClientPose.swimming,
        NpcPose.spinning => ClientPose.spinAttack,
        NpcPose.standing || NpcPose.sitting => ClientPose.standing,
      };

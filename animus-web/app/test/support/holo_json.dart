import 'package:animus_editor/logic/gui/gui_expression.dart';
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/gui_layout.dart';
import 'package:animus_editor/logic/gui/gui_values.dart';
import 'package:animus_editor/logic/gui/holo_piece.dart';
import 'package:animus_editor/logic/gui/window_item.dart';

import 'preview.dart';

/// The viewer of a case: the values its file names and nothing else is met.
/// `animation.<id>` names hold the frame of an animation.
GuiValues caseValues(PreviewCase entry) {
  final JsonMap names = asMap(entry.input['names']);
  return GuiValues(
    GuiSampleScope(extra: names),
    animated: (String raw) => raw.replaceAllMapped(RegExp(r'\|(animation\.[a-z0-9_:/-]+)\|'), (Match token) => asString(names[token[1]]) ?? ''),
  );
}

JsonMap itemJson(WindowItem item) => <String, Object?>{
  'id': item.id,
  'count': item.count,
  'components': item.model == null ? item.components : '[custom_model_data={floats:[${item.model}f]}]',
  'name': item.name,
  'lore': item.lore.isEmpty ? null : item.lore,
  'head': item.head,
};

JsonMap piecesJson(Map<String, HoloPiece> pieces) => <String, Object?>{
  for (final MapEntry<String, HoloPiece> piece in pieces.entries) piece.key: _pieceJson(piece.value),
};

JsonMap _pieceJson(HoloPiece piece) => <String, Object?>{
  ...switch (piece) {
    HoloText(:final String text, :final HoloStyle style) => <String, Object?>{
      'kind': 'text',
      'text': text,
      'background': style.background,
      'lineWidth': style.lineWidth,
      'opacity': style.opacity,
      'shadow': style.shadow,
      'seeThrough': style.seeThrough,
      'alignment': style.alignment.name,
    },
    HoloItem(:final WindowItem item, :final HoloItemPose pose) => <String, Object?>{
      'kind': 'item',
      'item': itemJson(item),
      'context': switch (pose) {
        HoloItemPose.none => 0,
        HoloItemPose.gui => 6,
        HoloItemPose.head => 8,
      },
    },
    HoloBlock(:final String block) => <String, Object?>{'kind': 'block', 'block': block},
    HoloEntity(:final String entity) => <String, Object?>{'kind': 'entity', 'entity': entity},
    HoloBox(:final double width, :final double height) => <String, Object?>{'kind': 'box', 'width': width, 'height': height},
  },
  'at': placeJson(piece.at),
  'yaw': piece.yaw,
  'pitch': piece.pitch,
  if (piece is HoloDisplay) ...<String, Object?>{
    'billboard': piece.style.billboard.name,
    'scale': placeJson(piece.scale),
    'move': placeJson(piece.move),
    'light': piece.style.light == null ? null : <int>[piece.style.light!.block, piece.style.light!.sky],
    'viewRange': piece.style.viewRange,
    'shadowRadius': piece.style.shadowRadius,
    'shadowStrength': piece.style.shadowStrength,
    'glow': piece.style.glow,
    'ticks': piece.ticks,
  },
};

/// A window with the item of each slot the viewer sees filled.
JsonMap frameJson(ChestLayout layout) => <String, Object?>{
  'title': layout.shownTitle,
  'width': layout.width,
  'rows': layout.rows,
  'items': <String, Object?>{
    for (final ChestCell cell in layout.cells)
      if (cell.item case final WindowItem item when !cell.hidden) '${cell.slot}': itemJson(item),
  },
};

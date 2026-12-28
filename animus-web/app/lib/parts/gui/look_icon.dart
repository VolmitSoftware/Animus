import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart' show WorkColors;

import '../../logic/gui/gui_json.dart';
import '../face.dart';
import '../items/item_icon.dart';

/// The small picture of a part on its row: the item or the block that [icon]
/// shows, or a sign for its kind.
class LookIcon extends StatelessWidget {
  const LookIcon(this.icon, {this.type = '', super.key});

  final JsonMap icon;

  /// The kind of the component that has the icon.
  final String type;

  static const double _size = 20;
  static const BoxStyle _box = BoxStyle(display: BoxDisplay.inlineFlex, align: BoxAlign.center, justify: BoxAlign.center, width: Length.px(_size), height: Length.px(_size), shrink: 0);

  static String? _item(Object? id) => id is! String || id.trim().isEmpty || id.contains('{{') ? null : (id.contains(':') ? id.trim() : 'minecraft:${id.trim()}');

  @override
  Widget build(BuildContext context) {
    final String? item = switch (asString(icon['type']) ?? 'item') {
      'item' => _item(icon['item']),
      'block' => _item(icon['block']),
      _ => null,
    };
    if (item != null) return ItemIcon(item, size: _size);
    // Whose head it is shows in game, so this is the face of any player.
    if (icon['type'] == 'playerHead') return const Face(size: _size);
    return StyledBox(semantics: BoxSemantics.decoration, styles: <BoxStyle>[
      _box,
      BoxStyle(color: WorkColors.of(context).muted)
    ], children: <Widget>[
      switch ((type, icon['type'])) {
        ('slider', _) => ArcaneIcon.slidersHorizontal(size: IconSize.sm),
        ('tabs', _) => ArcaneIcon.panelTop(size: IconSize.sm),
        (_, 'text') => ArcaneIcon.typeIcon(size: IconSize.sm),
        (_, 'entity') => ArcaneIcon.pawPrint(size: IconSize.sm),
        _ => ArcaneIcon.box(size: IconSize.sm),
      },
    ]);
  }
}

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../host/slots.dart';
import '../../logic/inspect/named_ids.dart' show idName;

/// One item as the game draws it in a slot, or the first letters of its name
/// where no picture can be drawn.
class ItemIcon extends StatelessWidget {
  const ItemIcon(this.item, {this.glint = false, this.dye, this.or = const <String>[], this.size = 16, this.label = '', super.key});

  /// With its namespace.
  final String item;

  /// Whether it shimmers as an enchanted one does.
  final bool glint;

  /// The color it is dyed in, `0xRRGGBB`.
  final int? dye;

  /// Drawn when the pack has no model for [item], the first that it has.
  final List<String> or;
  final double size;

  /// Names the picture. Empty beside a name.
  final String label;

  static const BoxStyle _box = BoxStyle(display: BoxDisplay.inlineFlex, align: BoxAlign.center, justify: BoxAlign.center, shrink: 0, fontSize: Length.px(9), leading: 1, corners: BoxCorners.all(Length.px(3)));

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    final String name = idName(item);
    // Only the pack is read here, so an edit does not draw the icons again.
    final Editor? editor = context.dependOnInheritedWidgetOfExactType<EditorScope>()?.editor;
    return PlatformSlot<ItemIconView>(
      itemIconSlot,
      ItemIconView(item, glint: glint, dye: dye, size: size, or: or, label: label, models: editor?.models),
      fallback: StyledBox.text(
        name.length > 2 ? name.substring(0, 2) : name,
        semantics: label.isEmpty ? BoxSemantics.decoration : BoxSemantics(role: BoxRole.img, label: label),
        styles: <BoxStyle>[_box, BoxStyle(width: Length.px(size), height: Length.px(size), background: c.inset, color: c.muted)],
      ),
    );
  }
}

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../editor_scope.dart';
import '../editor_view.dart';
import 'file_list.dart';
import 'library_kinds.dart';
import 'library_specs.dart';

/// The tab of every file that is no NPC: the kinds, or the list of one.
class LibraryPanel extends StatelessWidget {
  const LibraryPanel({super.key});

  @override
  Widget build(BuildContext context) => Watch<(LibraryList?,)>(
        read: (Editor editor) => (editor.view.list,),
        builder: (BuildContext context, Editor editor, (LibraryList?,) now) {
          final LibraryList? list = now.$1;
          return StyledBox(
            key: ValueKey<Object?>(list),
            styles: <BoxStyle>[if (list == null) _back else _into],
            children: <Widget>[if (list != null && specOf(list) != null) FileList(specOf(list)!) else const LibraryKinds()],
          );
        },
      );

  static const BoxStyle _into = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minHeight: Length.zero, minWidth: Length.zero, animation: _fromRight, on: _still);
  static const BoxStyle _back = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minHeight: Length.zero, minWidth: Length.zero, animation: _fromLeft, on: _still);
  static const BoxAnimation _fromRight = BoxAnimation(
    <BoxFrame>[
      BoxFrame(0, BoxStyle(opacity: 0, shift: Shift(x: Length.px(16)))),
      BoxFrame(1, BoxStyle(opacity: 1, shift: Shift())),
    ],
    duration: WorkMotion.calm,
    curve: WorkMotion.curve,
  );
  static const BoxAnimation _fromLeft = BoxAnimation(
    <BoxFrame>[
      BoxFrame(0, BoxStyle(opacity: 0, shift: Shift(x: Length.px(-16)))),
      BoxFrame(1, BoxStyle(opacity: 1, shift: Shift())),
    ],
    duration: WorkMotion.calm,
    curve: WorkMotion.curve,
  );
  static const List<BoxOn> _still = <BoxOn>[BoxOn(BoxWhen.reducedMotion, BoxStyle(animation: BoxAnimation.none))];
}

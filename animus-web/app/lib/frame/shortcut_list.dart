import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../config/docs_links.dart';
import '../logic/page/shortcuts.dart';
import 'editor_scope.dart';

/// Every key of the editor, by where it works.
class ShortcutList extends StatelessWidget {
  const ShortcutList({super.key});

  @override
  Widget build(BuildContext context) => Watch<(bool,)>(
        read: (Editor editor) => (editor.view.shortcuts,),
        builder: (BuildContext context, Editor editor, (bool,) now) => ArcaneDialog(
          id: 'shortcuts',
          isOpen: now.$1,
          title: 'Keyboard shortcuts',
          closeLabel: 'Close',
          maxWidth: 680,
          onClose: () => editor.view.change(() => editor.view.shortcuts = false),
          child: now.$1 ? const StyledBox(children: <Widget>[
                  // First, as the dialog gives the focus to the first link in it and shows that.
                  _Documentation(),
                  _Groups(),
                ]) : const StyledBox(),
        ),
      );
}

class _Groups extends StatelessWidget {
  const _Groups();

  static const BoxStyle _columns = BoxStyle(newspaperColumns: 2, columnGap: Length.px(28), on: <BoxOn>[BoxOn(BoxWhen.atMost(560), BoxStyle(newspaperColumns: 1))]);
  static const BoxStyle _group = BoxStyle(keepWhole: true, padding: Insets.only(bottom: Length.px(14)));
  static const BoxStyle _title = BoxStyle(weight: 600, fontSize: Length.px(12.5), padding: Insets.only(bottom: Length.px(4)));
  static const BoxStyle _row = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, justify: BoxAlign.spaceBetween, columnGap: Length.px(10), minHeight: Length.px(24), padding: Insets.symmetric(vertical: Length.px(1)), fontSize: Length.px(12.5));
  static const BoxStyle _keys = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, justify: BoxAlign.end, columnGap: Length.px(8), rowGap: Length.px(4), minWidth: Length.zero);
  static const BoxStyle _name = BoxStyle(shrink: 0, maxWidth: Length.percent(60));

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[
        _columns
      ], children: <Widget>[
        _part(context, 'Everywhere', <PartKey>[for (final PageKey each in PageKey.values) (<String>[each.keys, ...each.also], each.label)]),
        for (final MapEntry<String, List<PartKey>> each in partKeys.entries) _part(context, each.key, each.value),
      ]);

  Widget _part(BuildContext context, String title, List<PartKey> keys) => StyledBox(styles: const <BoxStyle>[
        _group
      ], children: <Widget>[
        StyledBox.text(title, tag: BoxTag.h3, styles: const <BoxStyle>[_title]),
        for (final (List<String> each, String label) in keys)
          StyledBox(styles: const <BoxStyle>[
            _row
          ], children: <Widget>[
            StyledBox.text(label, tag: BoxTag.span, styles: <BoxStyle>[_name, BoxStyle(color: WorkColors.of(context).muted)]),
            StyledBox(tag: BoxTag.span, styles: const <BoxStyle>[_keys], children: <Widget>[for (final String keys in each) WorkKeys(keys == 'Shift' ? const <String>['Shift'] : WorkShortcut(keys, label).words(context))]),
          ]),
      ]);
}

class _Documentation extends StatelessWidget {
  const _Documentation();

  static const BoxStyle _link = BoxStyle(display: BoxDisplay.inlineFlex, align: BoxAlign.center, columnGap: Length.px(6), minHeight: Length.px(28), margin: Insets.only(bottom: Length.px(10)), padding: Insets.symmetric(horizontal: Length.px(4)), fontSize: Length.px(12.5), corners: BoxCorners.all(Length.px(4)));

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    return StyledBox(
      tag: BoxTag.a,
      href: Docs.editor.url,
      newTab: true,
      styles: <BoxStyle>[
        _link,
        BoxStyle(color: c.muted, on: <BoxOn>[BoxOn(BoxWhen.hovered, BoxStyle(color: c.ink)), BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(2, c.ring)))]),
      ],
      children: const <Widget>[Icon.catalogue(ArcaneIcon.squareArrowOutUpRight, size: IconSize.xs), TextRun('Documentation')],
    );
  }
}

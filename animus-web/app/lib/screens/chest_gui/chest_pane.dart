import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/play/window_visit.dart';
import '../../logic/offline/document_fixes.dart' show parseJsonPath;
import '../../parts/form/choice_field.dart';
import '../../parts/gui/chest_window.dart';
import '../../parts/gui/gui_rows.dart';
import '../../parts/gui/preset_notice.dart';
import '../../parts/gui/tried_window.dart';
import '../../parts/mono.dart';
import '../../parts/pick/pick_field.dart';
import 'chest_work.dart';

/// Draws again when the slot, the variant or the letter changes, and leads to
/// the tab of the dock that has a place somebody asked to see.
class ChestWatch extends StatelessWidget {
  const ChestWatch(this.file, this.builder, {super.key});

  final FileContext file;
  final Widget Function(ChestView view) builder;

  @override
  Widget build(BuildContext context) => Watch<(int, int?, String?, bool)>(
        read: (Editor editor) {
          _follow(editor);
          return ChestView(file).now;
        },
        also: file,
        builder: (BuildContext context, Editor editor, (int, int?, String?, bool) _) => builder(ChestView(file)),
      );

  void _follow(Editor editor) {
    final String? wanted = file.wanted;
    if (wanted == null) return;
    final List<JsonStep>? steps = parseJsonPath(wanted);
    // An edit that adds the place has not arrived yet.
    if (steps == null || editor.reveal.expected && file.at(wanted) == null) return;
    if (!ChestWork.of(file).asked(editor.reveal.asked)) return;
    final ChestView view = ChestView(file);
    int? variant = view.variant;
    List<JsonStep> inside = steps;
    if (steps case <JsonStep>['variants', final int at, 'presentation', final String _, ...]) {
      variant = at;
      inside = steps.sublist(3);
    } else if (variant != null && steps.isNotEmpty && !view.takes('${steps.first}') && const <String>{'title', 'mask', 'keys', 'slots'}.contains(steps.first)) {
      variant = null;
    }
    int? slot;
    if (inside case <JsonStep>['slots', final String number, ...]) slot = int.tryParse(number);
    if (slot != null && slot >= view.layout.cells.length) slot = null;
    view.turnTo(slot: slot, variant: variant);
    // The frame turns to the tab of the form first, which closes the drawer.
    editor.window.afterBuild(() => editor.window.afterBuild(() => editor.actions.showDock(slot == null ? 'preview' : 'slot')));
  }
}

/// What the window shows and what a press on it paints.
class ChestTools extends StatelessWidget {
  const ChestTools(this.file, {super.key});

  final FileContext file;

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(6), minWidth: Length.zero);
  static const BoxStyle _select = BoxStyle(width: Length.px(124), minWidth: Length.zero, shrink: 1);

  static Widget _named(BuildContext context, String name, Widget select) => StyledBox(styles: const <BoxStyle>[
        _line
      ], children: <Widget>[
        StyledBox.text(name, tag: BoxTag.span, semantics: BoxSemantics.decoration, styles: <BoxStyle>[BoxStyle(color: WorkColors.of(context).muted, whiteSpace: WhiteSpace.nowrap)]),
        StyledBox(styles: const <BoxStyle>[_select], children: <Widget>[select]),
      ]);

  static const String _pick = '';

  @override
  Widget build(BuildContext context) => ChestWatch(file, (ChestView view) {
        final int variants = asList(view.json['variants']).length;
        return StyledBox(styles: const <BoxStyle>[
          _line,
          BoxStyle(columnGap: Length.px(WorkSize.gap * 2)),
        ], children: <Widget>[
          PlaySwitch(id: 'chest-play', on: view.plays, words: !file.phone, onChanged: view.play),
          if (variants > 0)
            _named(
              context,
              'Shown',
              ChoiceField<int>(
                label: 'Shown',
                beside: false,
                value: view.variant ?? -1,
                options: <Pick<int>>[const Pick<int>(-1, 'Base'), for (int at = 0; at < variants; at++) Pick<int>(at, view.nameOf(at))],
                onChanged: (int at) => view.show(at < 0 ? null : at),
              ),
            ),
          if (!view.plays)
            _named(
              context,
              'Paint',
              ChoiceField<String>(
                label: 'Paint',
                beside: false,
                value: view.brush ?? _pick,
                options: <Pick<String>>[const Pick<String>(_pick, 'Pick slots'), for (final String letter in view.letters) Pick<String>(letter, 'Paint $letter'), const Pick<String>(' ', 'Paint empty')],
                onChanged: (String letter) => view.paintWith(letter == _pick ? null : letter),
              ),
            ),
        ]);
      });
}

/// The window with its slots to press or to paint, and the letters under it.
class ChestPane extends StatelessWidget {
  const ChestPane(this.file, {super.key});

  final FileContext file;

  static const BoxStyle _fill = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minWidth: Length.zero, minHeight: Length.zero);
  static const BoxStyle _page = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, align: BoxAlign.center, rowGap: Length.px(20), padding: Insets.symmetric(horizontal: Length.px(16), vertical: Length.px(24)), on: <BoxOn>[
    // A slot is large enough for a finger only across the whole of a phone.
    BoxOn(BoxWhen.atMost(WorkSize.narrow), BoxStyle(padding: Insets.symmetric(horizontal: Length.zero, vertical: Length.px(12)))),
  ]);

  /// Two selects side by side need the whole of a phone, and more than the
  /// header of the file has beside a tablet's list.
  static const BoxStyle _bar = BoxStyle(minWidth: Length.zero, padding: Insets.symmetric(horizontal: Length.px(8)));

  /// Escape puts the letter away that a press paints.
  bool _onKey(KeyPress press) {
    final ChestView view = ChestView(file);
    if (press.key != BoxKey.escape || view.brush == null) return false;
    view.paintWith(null);
    return true;
  }

  @override
  Widget build(BuildContext context) => StyledBox(onKey: _onKey, styles: const <BoxStyle>[
        _fill
      ], children: <Widget>[
        WorkBar.header(label: 'Window shown', middle: StyledBox(styles: const <BoxStyle>[_bar], children: <Widget>[ChestTools(file)])),
        WorkScroll(
          id: 'chest-window-pane',
          child: StyledBox(children: <Widget>[
            PresetNotice(file),
            ChestWatch(file, (ChestView view) {
              final String? brush = view.brush;
              if (view.plays) {
                return StyledBox(styles: const <BoxStyle>[
                  _page
                ], children: <Widget>[
                  TriedWindow(
                    id: 'chest-window',
                    of: (JsonPart(view.json), view.variant),
                    share: .68,
                    open: () => WindowVisit.gui(file.id, view.json, variant: view.variant, find: windowsOf(file.editor)),
                  ),
                ]);
              }
              return StyledBox(styles: const <BoxStyle>[
                _page
              ], children: <Widget>[
                ChestWindow(
                  id: 'chest-window',
                  layout: view.layout,
                  label: view.variant == null ? 'Chest window' : 'Chest window, ${view.nameOf(view.variant!)}',
                  selected: view.slot,
                  showsMask: true,
                  share: .68,
                  fills: true,
                  onSlot: (int slot) {
                    view.pick(slot);
                    if (!file.phone) file.editor.actions.showDock('slot');
                  },
                  brush: brush == null ? null : SlotBrush(onPaint: (int slot) => view.paint(slot, brush), onEnd: view.endStroke),
                  onDelete: view.empty,
                ),
                _Letters(view),
              ]);
            }),
          ]),
        ),
      ]);
}

/// The letters of the mask with what each draws. A press takes one to paint
/// with, a second one puts it away.
class _Letters extends StatelessWidget {
  const _Letters(this.view);

  final ChestView view;

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, wrap: true, justify: BoxAlign.center, align: BoxAlign.center, columnGap: Length.px(6), rowGap: Length.px(6), maxWidth: Length.px(640), minWidth: Length.zero, on: <BoxOn>[BoxOn(BoxWhen.atMost(WorkSize.narrow), BoxStyle(padding: Insets.symmetric(horizontal: Length.px(12))))]);

  @override
  Widget build(BuildContext context) {
    final String? free = view.freeLetter;
    return StyledBox(semantics: const BoxSemantics(role: BoxRole.group, label: 'Letters to paint'), styles: const <BoxStyle>[
      _line
    ], children: <Widget>[
      for (final String letter in view.letters) _Letter(letter, view.letterName(letter), pressed: view.brush == letter, onPressed: () => view.paintWith(view.brush == letter ? null : letter)),
      _Letter(' ', 'Empty', pressed: view.brush == ' ', onPressed: () => view.paintWith(view.brush == ' ' ? null : ' ')),
      for (final String letter in view.unknown) _Letter(letter, 'No key', pressed: false, wrong: true, onPressed: () => view.addKey(letter)),
      GuiAct('Add key', () => view.addKey(free!), adds: true, because: free == null ? 'no letter is left' : null),
    ]);
  }
}

class _Letter extends StatelessWidget {
  const _Letter(this.letter, this.name, {required this.pressed, required this.onPressed, this.wrong = false});

  final String letter, name;
  final bool pressed, wrong;
  final VoidCallback onPressed;

  static const BoxStyle _box = BoxStyle(
    display: BoxDisplay.inlineFlex,
    align: BoxAlign.center,
    columnGap: Length.px(7),
    minHeight: Length.px(28),
    maxWidth: Length.px(220),
    padding: Insets.only(left: Length.px(5), right: Length.px(9)),
    corners: BoxCorners.all(Length.px(5)),
    cursor: BoxCursor.pointer,
    outline: BoxLine.none,
    on: <BoxOn>[BoxOn(BoxWhen.coarsePointer, BoxStyle(minHeight: Length.px(44), minWidth: Length.px(44)))],
  );
  static const BoxStyle _key = BoxStyle(display: BoxDisplay.inlineFlex, align: BoxAlign.center, justify: BoxAlign.center, minWidth: Length.px(18), height: Length.px(18), corners: BoxCorners.all(Length.px(3)), shrink: 0, weight: 600);
  static const BoxStyle _name = BoxStyle(minWidth: Length.zero, whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true, fontSize: Length.px(12.5));

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    final bool empty = letter == ' ';
    return StyledBox(
      tag: BoxTag.button,
      semantics: BoxSemantics(label: wrong ? 'Add a key for $letter' : (empty ? 'Paint empty slots' : 'Paint $letter, $name'), pressed: wrong ? null : pressed),
      title: wrong ? 'Add a key for $letter' : null,
      onTap: onPressed,
      styles: <BoxStyle>[
        _box,
        BoxStyle(color: wrong ? c.inkOf(WorkTone.warning) : c.ink, background: pressed ? c.toggle : null, on: <BoxOn>[
          if (!pressed) BoxOn(BoxWhen.hovered, BoxStyle(background: c.hover)),
          BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(2, c.ring), outlineGap: 0)),
        ]),
      ],
      children: <Widget>[
        StyledBox.text(empty ? '' : letter, tag: BoxTag.span, styles: <BoxStyle>[_key, monoOf(c), BoxStyle(border: BoxLines.all(BoxLine(1, pressed ? c.accent : c.border)))]),
        StyledBox.text(name, tag: BoxTag.span, styles: const <BoxStyle>[_name]),
      ],
    );
  }
}

import 'package:arcane_ui/arcane_ui.dart' hide contrastRatio;
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_text.dart';
import '../../logic/gui/text_animation.dart';
import '../../logic/gui/text_contrast.dart' show contrastRatio;
import '../../logic/suggest/field_profile.dart';
import '../../mc/npc/mc_text.dart' show mcDefaultTextColor;
import '../../parts/form/ordered_rows.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/form/value_rows.dart' show MutedLine;
import '../../parts/game_colors.dart';
import '../../parts/game_text.dart';
import '../../parts/gui/gui_rows.dart';
import '../../parts/text/guide_field.dart';

const String framesPath = r'$.frames';

/// The most frames that the editor adds. The server reads up to 1024.
const int maxFrames = 256;

String _textOf(Object? frame) => frame is String ? frame : '';

/// The texts that show in turn: a list, or a grid of swatches when each of
/// them is only a color.
class FrameRows extends StatefulWidget implements SettingPlace {
  const FrameRows(this.file, {super.key});

  final FileContext file;

  @override
  Iterable<String> get places => const <String>[framesPath];

  @override
  State<FrameRows> createState() => _FrameRowsState();
}

class _FrameRowsState extends State<FrameRows> {
  Object? _shape;
  bool _swatches = false;

  @override
  Widget build(BuildContext context) {
    final FileContext file = widget.file;
    final List<Object?> frames = asList(file.at(framesPath));
    // The field that somebody types in stays where it is, so the look changes
    // only with the number of frames.
    final Object shape = (file.key, frames.length);
    if (shape != _shape) {
      _shape = shape;
      _swatches = colourFramesOnly(<String>[for (final Object? each in frames) _textOf(each)]);
    }
    if (!_swatches || file.finding) return _list(file);
    return StyledBox(children: <Widget>[...ownFaults(file, file.full(framesPath), file.problemsAt(framesPath)), FrameSwatches(file)]);
  }

  Widget _list(FileContext file) => OrderedRows(
        file,
        framesPath,
        label: 'Frames',
        noun: 'frame',
        max: maxFrames,
        keeps: true,
        also: file.phone,
        nothing: 'No frames yet',
        blank: () => '',
        item: (int index, Object? value) {
          final String text = _textOf(value), path = indexPath(framesPath, index);
          return OrderedItem(
            'Frame ${index + 1}',
            leading: StyledBox.text('${index + 1}', styles: <BoxStyle>[_number, BoxStyle(color: WorkColors.of(context).muted)]),
            field: _FrameField(file, path, index, text, id: _fieldOf(file, index)),
            // A phone has room for the field alone.
            marks: <Widget>[
              if (!file.phone) StyledBox(styles: const <BoxStyle>[_sample], children: <Widget>[text.isEmpty ? const MutedLine('Empty') : GameText(textAnimationPreviewText(text), oneLine: true)]),
            ],
          );
        },
      );

  /// The field in the row of the frame, which takes the focus for it.
  static String _fieldOf(FileContext file, int index) => '${file.state.lists.nameAt(file.full(framesPath), index)}-text';

  /// Enter goes on to the next frame, and after the last one to a new one.
  static void next(BuildContext context, FileContext file, int index) {
    final List<Object?> now = asList(file.latest.at(framesPath));
    final String list = file.full(framesPath);
    final int next = index + 1;
    if (next < now.length) {
      if (file.state.pages[list] != next ~/ rowsPerPage) file.editor.view.change(() => file.state.pages[list] = next ~/ rowsPerPage);
      final PageWindow window = PageWindow.of(context);
      window.afterBuild(() => window.focus(_fieldOf(file, next)));
    } else if (now.length < maxFrames && _textOf(now.lastOrNull).isNotEmpty) {
      // The page may not have drawn the last key, and the text would pass for
      // a new frame beside the one that is added.
      file.state.lists.of(list, now);
      file.expect(indexPath(framesPath, now.length));
      file.state.pages[list] = now.length ~/ rowsPerPage;
      file.latest.edit(framesPath, <Object?>[...now, ''], step: 'add frame');
    }
  }

  static const BoxStyle _number = BoxStyle(minWidth: Length.px(20), textAlign: TextAlign.end);
  static const BoxStyle _sample = BoxStyle(width: Length.percent(50), minWidth: Length.zero, overflowX: BoxOverflow.hidden);
}

/// The text of one frame.
class _FrameField extends StatelessWidget {
  _FrameField(this.file, this.path, this.index, this.text, {required this.id}) : super(key: ValueKey<String>(path));

  final FileContext file;
  final String path, id;
  final int index;
  final String text;

  @override
  Widget build(BuildContext context) => GuideField(
        id: id,
        label: 'Text of frame ${index + 1}',
        value: text,
        profile: FieldProfile.guiText,
        lines: text.contains('\n') ? 3 : 1,
        onSubmitted: (String _) => _FrameRowsState.next(context, file, index),
        onChanged: (String next) => file.latest.edit(path, next, step: 'change frame ${index + 1}', coalesce: path),
      );
}

/// One square for every frame, and the settings of the one that is picked.
class FrameSwatches extends StatefulWidget {
  const FrameSwatches(this.file, {super.key});

  final FileContext file;

  @override
  State<FrameSwatches> createState() => _FrameSwatchesState();
}

class _FrameSwatchesState extends State<FrameSwatches> {
  int _picked = 0;

  List<Object?> get _now => asList(widget.file.latest.at(framesPath));
  String _idOf(int index) => '${fieldIdOf(widget.file, framesPath)}-swatch-$index';

  void _write(List<Object?> next, String step, {required int pick}) {
    setState(() => _picked = pick);
    widget.file.latest.edit(framesPath, next, step: step);
  }

  void _move(int from, int to) => _write(moveItem(_now, from, to), 'move frame', pick: to);

  void _remove(int at) => _write(<Object?>[..._now]..removeAt(at), 'remove frame', pick: at == 0 ? 0 : at - 1);

  void _insert(int at, Object? value, String step) {
    if (_now.length < maxFrames) _write(<Object?>[..._now]..insert(at, value), step, pick: at);
  }

  bool _key(KeyPress press, int index, int count) {
    if (press.alt && (press.key == BoxKey.arrowLeft || press.key == BoxKey.arrowRight)) {
      final int to = index + (press.key == BoxKey.arrowLeft ? -1 : 1);
      if (to < 0 || to >= count) return true;
      _move(index, to);
      _focus(to);
      return true;
    }
    if (press.key == BoxKey.delete || press.key == BoxKey.backspace) {
      _remove(index);
      _focus(index == 0 ? 0 : index - 1);
      return true;
    }
    final int? to = switch (press.key) {
      BoxKey.arrowLeft || BoxKey.arrowUp => index - 1,
      BoxKey.arrowRight || BoxKey.arrowDown => index + 1,
      BoxKey.home => 0,
      BoxKey.end => count - 1,
      _ => null,
    };
    if (to == null || press.alt || press.control || press.meta) return false;
    final int next = to.clamp(0, count - 1);
    setState(() => _picked = next);
    _focus(next);
    return true;
  }

  void _focus(int index) {
    final PageWindow window = PageWindow.of(context);
    window.afterBuild(() => window.focus(_idOf(index)));
  }

  /// The frame that somebody asked to see, or -1.
  int _wanted(FileContext file) {
    final String? wanted = file.wanted;
    return wanted == null ? -1 : List<int>.generate(asList(file.at(framesPath)).length, (int at) => at).indexWhere((int at) => wanted == file.full(indexPath(framesPath, at)));
  }

  @override
  Widget build(BuildContext context) => Watch<int>(
        read: (Editor editor) => _wanted(widget.file),
        also: (widget.file, _picked),
        builder: (BuildContext context, Editor editor, int wanted) {
          if (wanted >= 0) _picked = wanted;
          return _grid();
        },
      );

  Widget _grid() {
    final FileContext file = widget.file;
    final List<Object?> frames = asList(file.at(framesPath));
    final int picked = _picked.clamp(0, frames.length - 1);
    final String path = indexPath(framesPath, picked);
    final bool full = frames.length >= maxFrames;
    return WorkProperties(children: <Widget>[
      StyledBox(
        semantics: const BoxSemantics(role: BoxRole.group, label: 'Frames'),
        styles: const <BoxStyle>[_squares],
        children: <Widget>[
          for (final (int index, Object? each) in frames.indexed)
            _Swatch(
              key: ValueKey<int>(index),
              id: _idOf(index),
              index: index,
              color: textAnimationFrameColour(_textOf(each)) ?? guiTextRuns(_textOf(each)).firstOrNull?.color ?? mcDefaultTextColor,
              picked: index == picked,
              onTap: () => setState(() => _picked = index),
              onKey: (KeyPress press) => _key(press, index, frames.length),
            ),
        ],
      ),
      SettingRow(
        file,
        path,
        label: 'Frame ${picked + 1}',
        tools: <Widget>[
          ArcaneDropdownMenu(
            trigger: IconButton(icon: ArcaneIcon.ellipsis(size: IconSize.sm), tooltip: 'More for frame ${picked + 1}', size: ButtonSize.iconSm),
            items: <ArcaneMenuItem>[
              MenuItemAction(label: 'Move earlier', shortcut: 'Alt+Left', disabled: picked == 0, onSelect: () => _move(picked, picked - 1)),
              MenuItemAction(label: 'Move later', shortcut: 'Alt+Right', disabled: picked == frames.length - 1, onSelect: () => _move(picked, picked + 1)),
              MenuItemAction(label: 'Duplicate', disabled: full, onSelect: () => _insert(picked + 1, frames[picked], 'duplicate frame')),
              MenuItemAction(label: 'Remove', shortcut: 'Del', destructive: true, onSelect: () => _remove(picked)),
            ],
          ),
        ],
        control: (String id) => StyledBox(styles: const <BoxStyle>[_pair], children: <Widget>[
          _FrameField(file, path, picked, _textOf(frames[picked]), id: id),
          StyledBox(children: <Widget>[GameText(textAnimationPreviewText(_textOf(frames[picked])))]),
        ]),
      ),
      StyledBox(styles: const <BoxStyle>[_add], children: <Widget>[
        GuiAct('Add frame', () => _insert(_now.length, _now.lastOrNull ?? '', 'add frame'), adds: true, because: full ? 'At most $maxFrames frames' : null),
      ]),
    ]);
  }

  static const BoxStyle _squares = BoxStyle(display: BoxDisplay.flex, wrap: true, columnGap: Length.px(6), rowGap: Length.px(6), padding: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(8)));
  static const BoxStyle _pair = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(WorkSize.gap), minWidth: Length.zero);
  static const BoxStyle _add = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(4)));
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.id, required this.index, required this.color, required this.picked, required this.onTap, required this.onKey, super.key});

  final String id;
  final int index;

  /// As 0xRRGGBB.
  final int color;
  final bool picked;
  final VoidCallback onTap;
  final KeyHandler onKey;

  static const BoxStyle _square = BoxStyle(width: Length.px(32), height: Length.px(32), shrink: 0, padding: Insets.zero, display: BoxDisplay.flex, align: BoxAlign.center, justify: BoxAlign.center, cursor: BoxCursor.pointer, corners: BoxCorners.all(Length.px(4)));

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    final String name = 'Frame ${index + 1}, #${color.toRadixString(16).padLeft(6, '0').toUpperCase()}';
    return StyledBox(
      id: id,
      tag: BoxTag.button,
      title: name,
      tabIndex: picked ? 0 : -1,
      semantics: BoxSemantics(label: name, pressed: picked),
      onTap: onTap,
      onKey: onKey,
      styles: <BoxStyle>[
        _square,
        BoxStyle(
          background: GameColors.ofRun(color),
          // A color as dark or as bright as the page needs an edge.
          border: BoxLines.all(BoxLine(1, c.border)),
          outline: picked ? BoxLine(3, c.accent) : null,
          outlineGap: picked ? 1 : null,
          on: <BoxOn>[BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(3, c.ring), outlineGap: 1))],
        ),
      ],
      children: <Widget>[
        if (picked) Icon.catalogue(ArcaneIcon.check, size: IconSize.sm, tint: contrastRatio(color, 0) >= contrastRatio(color, GameColors.rgbOf(GameColors.bright)) ? GameColors.black : GameColors.bright),
      ],
    );
  }
}

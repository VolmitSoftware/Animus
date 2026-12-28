import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart';
import '../../frame/file/file_editor.dart';
import '../../frame/reveal.dart';
import '../../logic/diagnostic_text.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/typed_values.dart' show maxExactInteger;
import '../../logic/page/setting_index.dart';
import '../../logic/words.dart' show inSentence;
import '../../model/animus_document.dart';
import 'number_field.dart';
import 'on_off.dart';

/// A part of a form that stands for places of the file. While Find a setting
/// is used, a group draws only the parts that hold what was found.
abstract interface class SettingPlace {
  /// Paths as the [FileContext] of the part has them.
  Iterable<String> get places;
}

/// The [rows] that Find a setting leaves in the form.
List<Widget> shownRows(FileContext file, List<Widget> rows) => !file.finding
    ? rows
    : <Widget>[
        for (final Widget row in rows)
          if (row case final SettingPlace place when place.places.any(file.shows)) row,
      ];

/// Anything that is no [SettingRow], such as a map or a list, with the
/// [places] it edits.
class SettingPart extends StatelessWidget implements SettingPlace {
  const SettingPart({required this.places, required this.child, this.inset = false, super.key});

  @override
  final Iterable<String> places;
  final Widget child;

  /// Starts and ends where the rows around it do.
  final bool inset;

  static const BoxStyle _inset = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset), vertical: Length.px(WorkSize.gap)));

  @override
  Widget build(BuildContext context) => inset ? StyledBox(styles: const <BoxStyle>[_inset], children: <Widget>[child]) : child;
}

/// Buttons below the rows of a group, in line with their names.
class GroupActs extends StatelessWidget {
  const GroupActs(this.children, {super.key});

  final List<Widget> children;

  static const BoxStyle _line = BoxStyle(
    display: BoxDisplay.flex,
    wrap: true,
    align: BoxAlign.center,
    columnGap: Length.px(WorkSize.gap),
    rowGap: Length.px(WorkSize.gap),
    padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset), vertical: Length.px(WorkSize.gap)),
  );

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[_line], children: children);
}

/// What Undo says for an edit of the setting [label].
String changeStep(String label) => 'change ${inSentence(label)}';

/// The id of the place [path] on the page, that problems and searches jump to.
String fieldIdOf(FileContext file, String path) => fieldId(file.full(path));

/// What a problem says to a person.
String problemWords(FileContext file, Diagnostic problem) => problemSentence(problem, file.kind, advanced: file.advanced, field: problem.path.endsWith(']') ? null : file.whole.entry(problem.path)?.label);

/// What a problem says in the row of [path], whose label is the name of the
/// field already. The parts of a place have one row, so they keep their names.
String rowProblemWords(FileContext file, String path, Diagnostic problem) =>
    problem.path == file.full(path) && diagnosticField(problem.path)?.length != 1 ? rowSentence(problem, advanced: file.advanced, missing: file.at(path) == null) : problemWords(file, problem);

/// Somebody is done with a control: the step of Undo ends, and problems of a
/// value that was just added show.
void leaveField(FileContext file) {
  file.store.endStep();
  file.editor.reports.pending.release();
}

/// One setting: its name, its control, and what is wrong with it.
///
/// Label, tip and docs come from the [SettingEntry] of the path when they are
/// not given. The row has the id that problems and searches jump to, and the
/// control gets one of its own, so a press on the name goes there.
class SettingRow extends StatefulWidget implements SettingPlace {
  const SettingRow(
    this.file,
    this.path, {
    required this.control,
    this.label,
    this.tip,
    this.docs,
    this.tools = const <Widget>[],
    this.note,
    this.warning,
    this.fault,
    this.from,
    this.onSetHere,
    this.onReset,
    this.changed = false,
    this.own = false,
    this.wide = false,
    this.named = true,
    this.beside = const <String>[],
    super.key,
  });

  final FileContext file;
  final String path;

  /// More places that the control writes. Their problems show here as well.
  final List<String> beside;

  /// Builds the control, which takes the id it is given.
  final Widget Function(String id) control;
  final String? label, tip;
  final DocLink? docs;
  final List<Widget> tools;
  final String? note;

  /// Shown when the file has no problem at this place.
  final String? warning;

  /// What is wrong with the text in the control, which is no value yet.
  final String? fault;

  /// The trait group whose value shows here, with the way to set an own one.
  final String? from;
  final VoidCallback? onSetHere, onReset;

  /// The value was set here although a trait group has one.
  final bool changed;

  /// Shows only problems of the value itself, for a row whose parts have rows
  /// of their own.
  final bool own;
  final bool wide;

  /// Whether the name is the label of one control. A list or a map has many.
  final bool named;

  @override
  Iterable<String> get places => <String>[path, ...beside];

  @override
  State<SettingRow> createState() => _SettingRowState();
}

/// A problem that comes up while somebody types waits this long after the
/// last key: a half written id is no mistake yet.
const Duration typingPause = Duration(milliseconds: 800);

class _SettingRowState extends State<SettingRow> with HearsFields<SettingRow> {
  bool _focused = false;
  Diagnostic? _shown;
  Timer? _wait;

  Diagnostic? get _now {
    final List<Diagnostic> found = <Diagnostic>[for (final String path in widget.places) ...widget.file.problemsAt(path, own: widget.own)];
    return found.where((Diagnostic each) => each.severity == DiagnosticSeverity.error).firstOrNull ?? found.firstOrNull;
  }

  @override
  void initState() => _shown = _now;

  @override
  void didUpdateWidget(SettingRow oldWidget) {
    final Diagnostic? now = _now;
    if (!_focused || now == null || now.path == _shown?.path && now.message == _shown?.message) {
      _wait?.cancel();
      _shown = now;
      return;
    }
    // Another problem than the one that shows is as new as the first.
    _shown = null;
    _wait?.cancel();
    _wait = Timer(typingPause, _show);
  }

  void _show() {
    if (mounted) setState(() => _shown = _now);
  }

  void _focus(bool inside) {
    if (inside == _focused) return;
    _focused = inside;
    if (inside) return widget.file.editor.view.change(() => widget.file.state.focused = widget.file.full(widget.path));
    widget.file.editor.view.change(_unfocus);
    leaveField(widget.file);
    if (_wait?.isActive ?? false) {
      _wait!.cancel();
      _show();
    }
  }

  /// The row that has the focus now may be another.
  void _unfocus() {
    if (widget.file.state.focused == widget.file.full(widget.path)) widget.file.state.focused = null;
  }

  @override
  void dispose() {
    _wait?.cancel();
    if (_focused) _unfocus();
  }

  /// Lifts a tool into the line of the name over a list or a map, which may be
  /// many rows high. For a finger the tool is higher than that line.
  static const BoxStyle _byName = BoxStyle(
    alignSelf: BoxAlign.start,
    margin: Insets.only(top: Length.px(-27)),
    shrink: 0,
    on: <BoxOn>[BoxOn(BoxWhen.coarsePointer, BoxStyle(margin: Insets.only(top: Length.px(-35))))],
  );

  @override
  Widget build(BuildContext context) {
    final FileContext file = widget.file;
    final SettingEntry? entry = file.entry(widget.path);
    final String label = widget.label ?? entry?.label ?? diagnosticField(widget.path) ?? widget.path;
    final DocLink docs = widget.docs ?? entry?.docs ?? Docs.forKind(file.kind);
    final String place = file.full(widget.path);
    final String id = fieldId(place);
    final Diagnostic? shown = _shown;
    final String? sentence = shown == null ? null : rowProblemWords(file, widget.path, shown);
    final bool error = shown?.severity == DiagnosticSeverity.error;
    final String? fault = fieldFault ?? widget.fault;
    return StyledBox(
      onFocus: _focus,
      children: <Widget>[
        WorkProperty(
          id: id,
          controlId: widget.named ? '$id-field' : null,
          label: label,
          control: hearing(widget.control('$id-field')),
          tip: widget.tip ?? entry?.tip,
          tipHref: docs.url,
          tools: <Widget>[
            for (final Widget tool in <Widget>[
              ...widget.tools,
              if (widget.onSetHere case final VoidCallback set when widget.from != null)
                Button.ghost(label: 'Set here', semanticLabel: 'Set $label here', size: ButtonSize.sm, onPressed: set),
            ])
              widget.wide && !widget.named ? StyledBox(styles: const <BoxStyle>[_byName], children: <Widget>[tool]) : tool,
          ],
          problem: fault ?? (error ? sentence : null),
          warning: fault != null || error ? null : fieldLeft ?? sentence ?? widget.warning,
          note: widget.from == null ? widget.note : 'Taken from ${widget.from}',
          onReset: widget.onReset,
          changed: widget.changed,
          lit: file.editor.reveal.lit(file.kind, file.id, place),
          wide: widget.wide,
        ),
      ],
    );
  }
}

/// The rows below are [SettingRow]s bound to one value. Each writes on every
/// key and is one step of Undo until it is left.
class TextRow extends StatelessWidget implements SettingPlace {
  const TextRow(
    this.file,
    this.path, {
    this.label,
    this.tip,
    this.docs,
    this.placeholder,
    this.lines = 1,
    this.code = false,
    this.required = false,
    this.disabled = false,
    this.tools = const <Widget>[],
    this.note,
    this.warning,
    this.from,
    this.inherited,
    this.changed = false,
    this.step,
    super.key,
  });

  final FileContext file;
  final String path;
  final String? label, tip;
  final DocLink? docs;
  final String? placeholder;

  /// With more than one the text can have line breaks.
  final int lines;
  final bool code;

  /// Keeps an empty text in the file. Otherwise clearing the field removes it.
  final bool required;
  final bool disabled;
  final List<Widget> tools;
  final String? note, warning;

  /// The trait group and the value that count while the file has none.
  final String? from;
  final Object? inherited;
  final bool changed;
  final String? step;

  @override
  Iterable<String> get places => <String>[path];

  @override
  Widget build(BuildContext context) {
    final Object? value = file.at(path);
    final String name = label ?? file.entry(path)?.label ?? diagnosticField(path) ?? path;
    return SettingRow(
      file,
      path,
      label: name,
      tip: tip,
      docs: docs,
      tools: tools,
      note: note,
      warning: warning,
      changed: changed,
      from: value == null ? from : null,
      onSetHere: () => file.edit(path, inherited ?? '', step: step ?? changeStep(name)),
      wide: lines > 1,
      control: (String id) => WorkText(
        id: id,
        value: asString(value) ?? (value == null ? asString(inherited) ?? '' : '$value'),
        placeholder: placeholder,
        maxLines: lines,
        code: code,
        disabled: disabled,
        readOnly: value == null && from != null,
        onChanged: (String next) => file.edit(path, next.isEmpty && !required ? null : next, step: step ?? changeStep(name), coalesce: path),
      ),
    );
  }
}

class NumberRow extends StatelessWidget implements SettingPlace {
  const NumberRow(
    this.file,
    this.path, {
    this.label,
    this.tip,
    this.docs,
    this.min,
    this.max,
    this.step = 1,
    this.whole = false,
    this.required = false,
    this.unit,
    this.standard,
    this.placeholder,
    this.disabled = false,
    this.tools = const <Widget>[],
    this.note,
    this.warning,
    this.from,
    this.inherited,
    this.changed = false,
    this.write,
    this.read,
    this.says,
    super.key,
  });

  final FileContext file;
  final String path;
  final String? label, tip;
  final DocLink? docs;
  final double? min, max;
  final double step;
  final bool whole, required;
  final String? unit;

  /// The value that counts while the file has none. It shows in the empty
  /// field, and the row offers to go back to it.
  final double? standard;
  final String? placeholder;
  final bool disabled;
  final List<Widget> tools;
  final String? note, warning;
  final String? from;
  final Object? inherited;
  final bool changed;

  /// Turn the number on screen into the one in the file and back, such as
  /// seconds into ticks.
  final num Function(double shown)? write;
  final double Function(double stored)? read;

  /// What Undo says.
  final String? says;

  @override
  Iterable<String> get places => <String>[path];

  double? _shown(Object? value) => switch (value) {
        final num number => read?.call(number.toDouble()) ?? number.toDouble(),
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final Object? value = file.at(path);
    final String name = label ?? file.entry(path)?.label ?? diagnosticField(path) ?? path;
    final String said = says ?? changeStep(name);
    final double? standard = this.standard;
    return SettingRow(
      file,
      path,
      label: name,
      tip: tip,
      docs: docs,
      tools: tools,
      note: note,
      warning: warning,
      changed: changed,
      from: value == null ? from : null,
      onSetHere: () => file.edit(path, inherited ?? 0, step: said),
      onReset: value == null || standard == null || required ? null : () => file.edit(path, null, step: said),
      control: (String id) {
        final double? shown = _shown(value) ?? (from == null ? null : _shown(inherited));
        final bool readOnly = value == null && from != null;
        void put(double? next) => file.edit(path, next == null ? null : jsonNumber((write?.call(next) ?? next).toDouble()), step: said, coalesce: path);
        double settled(double typed) => _shown(write?.call(typed) ?? typed)!;
        return NumberField(
          id: id,
          value: shown,
          // A browser rounds whole numbers past these.
          min: min ?? (whole ? -maxExactInteger.toDouble() : null),
          max: max ?? (whole ? maxExactInteger.toDouble() : null),
          step: step,
          whole: whole,
          required: required,
          unit: unit,
          placeholder: placeholder ?? (standard == null ? null : WorkNumber.write(standard)),
          disabled: disabled,
          readOnly: readOnly,
          settles: settled,
          onChanged: put,
        );
      },
    );
  }
}

class SwitchRow extends StatelessWidget implements SettingPlace {
  const SwitchRow(
    this.file,
    this.path, {
    this.label,
    this.tip,
    this.docs,
    this.standard = false,
    this.keepsStandard = false,
    this.disabled = false,
    this.tools = const <Widget>[],
    this.note,
    this.warning,
    this.from,
    this.inherited,
    this.changed = false,
    this.step,
    super.key,
  });

  final FileContext file;
  final String path;
  final String? label, tip;
  final DocLink? docs;

  /// What counts while the file has nothing.
  final bool standard;

  /// Writes the standard as well. Otherwise it is removed from the file.
  final bool keepsStandard;
  final bool disabled;
  final List<Widget> tools;
  final String? note, warning;
  final String? from;
  final Object? inherited;
  final bool changed;
  final String? step;

  @override
  Iterable<String> get places => <String>[path];

  @override
  Widget build(BuildContext context) {
    final Object? value = file.at(path);
    final String name = label ?? file.entry(path)?.label ?? diagnosticField(path) ?? path;
    final bool on = (value ?? inherited ?? standard) == true;
    void write(bool next) => file.edit(path, next == standard && !keepsStandard && from == null ? null : next, step: step ?? 'turn ${inSentence(name)} ${next ? 'on' : 'off'}');
    return SettingRow(
      file,
      path,
      label: name,
      tip: tip,
      docs: docs,
      tools: tools,
      note: note,
      warning: warning,
      changed: changed,
      from: value == null ? from : null,
      onSetHere: () => file.edit(path, on, step: step ?? changeStep(name)),
      control: (String id) => OnOff(
        id: id,
        value: on,
        label: name,
        onChanged: disabled || (value == null && from != null) ? null : write,
      ),
    );
  }
}

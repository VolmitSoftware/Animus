import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart' show DocLink;
import '../../frame/file/file_editor.dart';
import '../../logic/diagnostic_text.dart';
import '../../logic/gui/gui_expression.dart';
import '../../logic/gui/gui_json.dart';
import '../../model/animus_document.dart';
import '../form/json_field.dart' show FaultLine, refusedText;
import '../form/setting_group.dart';
import '../form/setting_row.dart';
import 'gui_lines.dart';
import 'gui_text_field.dart';

/// The place of `a.b` inside of [path].
String below(String path, String keys) => keys.split('.').fold(path, childPath);

/// What a field for a condition shows. True is the same as no condition.
String conditionText(Object? value) => value is String ? value : (value == false ? 'false' : '');

/// What such a field writes.
Object? conditionValue(String text) => switch (text.trim()) {
      '' => null,
      'false' => false,
      'true' => true,
      _ => text,
    };

/// A number, or an expression that gives one.
Object? numberOrExpression(String text) => text.trim().isEmpty ? null : (num.tryParse(text.trim()) ?? text);

/// A setting whose value is a text of a GUI or an expression.
class GuiTextRow extends StatelessWidget implements SettingPlace {
  const GuiTextRow(
    this.file,
    this.path, {
    this.label,
    this.tip,
    this.docs,
    this.mode = GuiTextMode.template,
    this.names = ExpressionNames.standard,
    this.placeholder,
    this.lines = 1,
    this.item = false,
    this.required = false,
    this.tools = const <Widget>[],
    this.note,
    this.warning,
    this.read,
    this.write,
    super.key,
  });

  /// Who sees a part, or when something runs. Empty is always.
  const GuiTextRow.condition(this.file, this.path, {this.label, this.tip, this.docs, this.names = ExpressionNames.standard, this.placeholder = 'Not set', this.tools = const <Widget>[], this.note, this.warning, super.key})
      : mode = GuiTextMode.expression,
        lines = 1,
        item = false,
        required = false,
        read = conditionText,
        write = conditionValue;

  final FileContext file;
  final String path;
  final String? label, tip;
  final DocLink? docs;
  final GuiTextMode mode;
  final ExpressionNames names;
  final String? placeholder;
  final int lines;

  /// Reads as the name of an item.
  final bool item;

  /// Keeps an empty text in the file.
  final bool required;
  final List<Widget> tools;
  final String? note, warning;

  /// Turn the value of the file into the text of the field and back.
  final String Function(Object? value)? read;
  final Object? Function(String text)? write;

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
      wide: lines > 1,
      control: (String id) => GuiTextField(
        id: id,
        value: read?.call(value) ?? (value is String ? value : (value == null ? '' : '$value')),
        mode: mode,
        names: names,
        placeholder: placeholder ?? (item ? 'Default' : null),
        lines: lines,
        item: item,
        onChanged: (String next) => file.edit(path, write == null ? (next.isEmpty && !required ? null : next) : write!(next), step: changeStep(name), coalesce: path),
      ),
    );
  }
}

/// A setting whose value is a list of texts, such as the lore of an item.
class GuiLinesRow extends StatelessWidget implements SettingPlace {
  const GuiLinesRow(this.file, this.path, {required this.label, this.tip, this.names = ExpressionNames.standard, this.max, this.note, super.key});

  final FileContext file;
  final String path, label;
  final String? tip;
  final ExpressionNames names;

  final int? max;
  final String? note;

  @override
  Iterable<String> get places => <String>[path];

  @override
  Widget build(BuildContext context) {
    final List<String> lines = <String>[for (final Object? line in asList(file.at(path))) line is String ? line : '$line'];
    // A problem names the line that it is in.
    final Map<int, String> faults = <int, String>{};
    for (final Diagnostic each in file.problemsAt(path)) {
      final String rest = each.path.substring(file.full(path).length);
      final int? at = int.tryParse(RegExp(r'^\[(\d+)\]$').firstMatch(rest)?.group(1) ?? '');
      if (at != null) faults.putIfAbsent(at, () => rowSentence(each, advanced: file.advanced));
    }
    return SettingRow(
      file,
      path,
      label: label,
      tip: tip,
      note: note,
      wide: true,
      named: false,
      own: true,
      control: (String id) => GuiLines(
        id: id,
        lines: lines,
        label: label,
        names: names,
        placeholder: 'None',
        max: max,
        faults: faults,
        onChanged: (List<String> next) => file.edit(path, next.isEmpty ? null : next, step: changeStep(label), coalesce: path),
      ),
    );
  }
}

/// A name that other places of the file point to, such as the letter of a
/// key. It is written with Enter or when the field is left; Escape takes the
/// old one back, and a refused one stays with its reason.
class NameField extends StatefulWidget {
  const NameField({required this.name, required this.label, required this.refuses, required this.onRename, this.id, this.placeholder, this.code = true, super.key});

  final String name, label;
  final String? id, placeholder;

  /// Why the name cannot be this, or null.
  final String? Function(String to) refuses;
  final ValueChanged<String> onRename;
  final bool code;

  @override
  State<NameField> createState() => _NameFieldState();
}

class _NameFieldState extends State<NameField> {
  String? _typed, _fault;

  void _commit() {
    final String? typed = _typed;
    if (typed == null) return;
    final String to = typed.trim();
    final String? fault = to == widget.name ? null : widget.refuses(to);
    setState(() {
      _fault = fault;
      if (fault == null) _typed = null;
    });
    if (fault == null && to != widget.name) widget.onRename(to);
  }

  bool _key(KeyPress press) {
    if (press.key != BoxKey.escape || _typed == null) return false;
    setState(() => _typed = _fault = null);
    return true;
  }

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(4), minWidth: Length.zero);

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[
        _column
      ], children: <Widget>[
        WorkText(
          id: widget.id,
          value: _typed ?? widget.name,
          label: widget.label,
          placeholder: widget.placeholder,
          code: widget.code,
          semantics: refusedText(_fault != null),
          onChanged: (String text) => setState(() {
            _typed = text;
            _fault = null;
          }),
          onSubmitted: (String _) => _commit(),
          onFocus: (bool inside) {
            if (!inside) _commit();
          },
          onKey: _key,
        ),
        if (_fault case final String fault) FaultLine(fault),
      ]);
}

/// A group of a form, or of the settings of a part of it. Inside of another
/// one it says how many of its places are set while it is closed. [of] names
/// the part that it belongs to, else its first place does.
SettingGroup partGroup(FileContext file, String label, List<String> paths, List<Widget> Function() rows, {Object? also, int depth = 1, bool startsOpen = false, String? Function()? summary, List<Widget> Function()? tools, String? of}) => SettingGroup(
      file,
      label: label,
      id: depth == 0 && of == null ? null : '$label ${of ?? file.full(paths.first)}',
      paths: paths,
      also: also,
      depth: depth,
      startsOpen: startsOpen,
      tools: tools,
      counts: depth == 0 && summary == null,
      summary: summary ??
          (depth == 0
              ? null
              : () {
                  final int set = paths.where((String path) => !_isEmpty(file.at(path))).length;
                  return set == 0 ? 'Not set' : 'Set $set';
                }),
      rows: rows,
    );

bool _isEmpty(Object? value) => value == null || value is Map<String, Object?> && value.isEmpty || value is List<Object?> && value.isEmpty;

/// The settings that stand on a tab without a group around them. Find a
/// setting lists them under the name of the tab.
Widget openGroup(FileContext file, String label, List<String> paths, List<Widget> Function() rows, {Object? also}) =>
    file.finding ? SettingGroup(file, label: label, paths: paths, rows: rows, also: also) : WorkProperties(children: rows());

/// A few words on what is wrong and the ways to put it right, above a form.
class GuiNotice extends StatelessWidget {
  const GuiNotice(this.text, {this.acts = const <Widget>[], this.tone = WorkTone.problem, super.key});

  final String text;
  final List<Widget> acts;
  final WorkTone tone;

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, columnGap: Length.px(WorkSize.gap), rowGap: Length.px(WorkSize.gap), padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset), vertical: Length.px(8)));

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[_line], children: <Widget>[FaultLine(text, tone: tone), ...acts]);
}

/// A button for one of the [GuiNotice.acts] or below a list.
class GuiAct extends StatelessWidget {
  const GuiAct(this.label, this.onPressed, {this.adds = false, this.because, super.key});

  final String label;
  final VoidCallback onPressed;
  final bool adds;

  /// Why it cannot be pressed now.
  final String? because;

  @override
  Widget build(BuildContext context) => Button(
        label: label,
        icon: adds ? ArcaneIcon.plus(size: IconSize.sm) : null,
        variant: ButtonVariant.outline,
        size: ButtonSize.sm,
        disabled: because != null,
        tooltip: because,
        onPressed: onPressed,
      );
}

/// The name of a part on its row, and what it does in a lighter ink.
class NamedWords extends StatelessWidget {
  const NamedWords(this.name, this.words, {super.key});

  final String name, words;

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.baseline, columnGap: Length.px(8), minWidth: Length.zero, grow: 1);
  static const BoxStyle _name = BoxStyle(shrink: 0, maxWidth: Length.percent(70), whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true);
  static const BoxStyle _words = BoxStyle(minWidth: Length.zero, shrink: 1, whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true);

  @override
  Widget build(BuildContext context) => StyledBox(tag: BoxTag.span, styles: const <BoxStyle>[
        _line
      ], children: <Widget>[
        StyledBox.text(name, tag: BoxTag.span, styles: const <BoxStyle>[_name]),
        if (words.isNotEmpty) StyledBox.text(words, tag: BoxTag.span, title: words, styles: <BoxStyle>[_words, BoxStyle(color: WorkColors.of(context).muted)]),
      ]);
}


import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../logic/gui/gui_expression.dart';
import '../../logic/gui/gui_text.dart' show guiTextRuns;
import '../../logic/inspect/schema_fields.dart' show FieldOption;
import '../../logic/plural.dart';
import '../../logic/suggest/completion_item.dart';
import '../../logic/suggest/completion_sources.dart';
import '../../logic/suggest/field_profile.dart';
import '../../logic/suggest/text_completion.dart';
import '../../logic/suggest/text_hints.dart';
import '../../mc/npc/mc_text.dart' show McTextRun;
import '../form/json_field.dart' show FaultLine;
import '../game_colors.dart';
import 'guide_names.dart';

/// A text that can hold more than its letters: names from a list, tags for
/// color, placeholders. [profile] says what is suggested at the caret, and
/// which words are marked because nothing knows them.
class GuideField extends StatefulWidget {
  const GuideField({
    required this.value,
    required this.onChanged,
    this.profile = FieldProfile.none,
    this.suggestions = const <FieldOption>[],
    this.behavior,
    this.gui,
    this.control,
    this.label,
    this.id,
    this.placeholder,
    this.lines = 1,
    this.code = false,
    this.disabled = false,
    this.readOnly = false,
    this.autofocus = false,
    this.quiet = false,
    this.onSubmitted,
    this.onFocus,
    this.onKey,
    super.key,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final FieldProfile profile;

  /// Whole values to offer besides those of the [profile].
  final List<FieldOption> suggestions;

  /// The names of its expressions, else those of the [GuideNames] around it.
  final BehaviorNames? behavior;
  final ExpressionNames? gui;

  /// For a button that writes at the caret.
  final CaretControl? control;

  /// The name of the setting for a field in a `SettingRow`.
  final String? label;
  final String? id, placeholder;

  /// With more than one the text can have line breaks.
  final int lines;
  final bool code, disabled, readOnly, autofocus;

  /// Is a line of the page until it is used. It breaks at the edge, and says
  /// under it what is marked.
  final bool quiet;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<bool>? onFocus;

  /// Hears the keys that the list of suggestions has no use for.
  final KeyHandler? onKey;

  @override
  State<GuideField> createState() => _GuideFieldState();
}

class _GuideFieldState extends State<GuideField> {
  final CaretControl _own = CaretControl();
  CaretControl get _control => widget.control ?? _own;

  Editor? _editor;
  CompletionSources _sources = CompletionSources.empty;
  bool _simple = false, _failed = false;

  CaretText? _now;
  bool _typed = false, _typing = false, _writing = false, _focused = false;

  /// Whether the list may show: it opens by itself where a name begins, and
  /// elsewhere on request.
  bool _wanted = false;

  /// The places in what was put in that Tab goes to next.
  List<TabStop> _stops = const <TabStop>[];

  Object? _for;
  CompletionResult _result = CompletionResult.none;
  List<WorkMatch<CompletionItem>> _matches = const <WorkMatch<CompletionItem>>[];
  Object? _hintsFor;
  List<TextHint> _hints = const <TextHint>[];

  /// The whole text is one id or name, so the list hangs under the field.
  bool get _whole => widget.suggestions.isNotEmpty || widget.profile.values.isNotEmpty || widget.profile.options.isNotEmpty;

  static const CompletionItem _retry = CompletionItem(label: 'Names did not load', insert: '', kind: CompletionKind.value, detail: 'Retry');

  @override
  void didChangeDependencies() {
    final Editor? editor = context.dependOnInheritedWidgetOfExactType<EditorScope>()?.editor;
    if (identical(editor, _editor)) return;
    _editor?.removeListener(_look);
    _editor = editor?..addListener(_look);
    _read();
  }

  @override
  void dispose() => _editor?.removeListener(_look);

  bool _read() {
    final Editor? editor = _editor;
    if (editor == null || widget.profile.isNone) return false;
    final CompletionSources sources = editor.names.sources;
    final bool simple = !editor.advanced, failed = editor.names.failed;
    if (identical(sources, _sources) && simple == _simple && failed == _failed) return false;
    _sources = sources;
    _simple = simple;
    _failed = failed;
    return true;
  }

  void _look() {
    if (_read()) setState(() {});
  }

  @override
  void didUpdateWidget(GuideField oldWidget) => _read();

  CompletionEnv _env(BuildContext context) {
    final GuideNames? around = GuideNames.of(context);
    return CompletionEnv(sources: _sources, behavior: widget.behavior ?? around?.behavior, gui: widget.gui ?? around?.gui ?? ExpressionNames.standard);
  }

  void _find(CompletionEnv env) {
    final CaretText? now = _now;
    if (now == null || !_focused || widget.disabled || widget.readOnly) {
      _for = null;
      _result = CompletionResult.none;
      _matches = const <WorkMatch<CompletionItem>>[];
      return;
    }
    final Object inputs = (now.text, now.caret, widget.profile, env.sources, env.behavior, env.gui, widget.suggestions.length, _failed);
    if (inputs == _for) return;
    _for = inputs;
    final CompletionResult found = now.hasSelection ? CompletionResult.none : completeText(now.text, now.caret, widget.profile, env);
    final String word = now.text.trim().toLowerCase();
    _result = widget.suggestions.isEmpty
        ? found
        : CompletionResult(<CompletionItem>[
            for (final FieldOption each in widget.suggestions)
              if (each.label.toLowerCase().contains(word)) CompletionItem(label: each.label, insert: each.label, kind: CompletionKind.value, detail: each.description ?? ''),
            ...found.items,
          ], 0, now.text.length, title: 'Values', auto: word.isNotEmpty);
    final List<WorkMatch<CompletionItem>> matches = <WorkMatch<CompletionItem>>[
      // What stands there already is no suggestion.
      for (final CompletionItem each in _result.items)
        if (!_whole || each.label != now.text.trim()) _matchOf(each),
    ];
    if (_failed && widget.profile.values.any((ValueRef each) => each.source == ValueSource.registry)) matches.add(const WorkMatch<CompletionItem>(_retry, 'Names did not load', detail: 'Retry'));
    _matches = matches;
  }

  static WorkMatch<CompletionItem> _matchOf(CompletionItem each) => WorkMatch<CompletionItem>(
        each,
        each.label,
        note: each.detail.isEmpty ? null : each.detail,
        detail: each.type.isEmpty ? null : each.type,
        leading: switch (each.swatch) {
          final String hex => _Swatch(hex),
          null => null,
        },
        keepsOpen: each.reopen,
      );

  List<CaretMark> _marks(BuildContext context, CompletionEnv env, String text) {
    if (widget.profile.isNone || text.isEmpty) return const <CaretMark>[];
    final Object inputs = (text, widget.profile, env.sources, env.behavior, env.gui);
    if (inputs != _hintsFor) {
      _hintsFor = inputs;
      _hints = textHints(text, widget.profile, env);
    }
    if (_hints.isEmpty) return const <CaretMark>[];
    final WorkColors c = WorkColors.of(context);
    // A half written name is no mistake yet.
    final int? caret = _typing && _focused ? _now?.caret : null;
    return <CaretMark>[
      for (final TextHint each in _hints)
        if (caret == null || caret < each.start || caret > each.end) CaretMark(each.start, each.end, each.message, tone: widget.profile.expression == ExpressionSyntax.none ? c.warning : c.problem),
    ];
  }

  void _changed(String text) {
    _typed = true;
    widget.onChanged(text);
  }

  void _moved(CaretText now, BoxArea? _) {
    final CaretText? before = _now;
    final bool typed = _typed;
    _typed = false;
    if (now == before && !typed) return;
    _now = now;
    if (_writing || widget.profile.isNone && widget.suggestions.isEmpty) return;
    setState(() {
      _typing = typed;
      if (!typed) {
        // The caret went elsewhere: neither the list nor the places to fill
        // in belong to where it is now.
        if (!_whole) _wanted = false;
        _stops = const <TabStop>[];
        return;
      }
      if (_stops.isNotEmpty && before != null) {
        final CaretEdit edit = CaretEdit.between(before.text, now.text, caret: now.caret);
        _stops = shiftStops(_stops, edit.start, edit.growth);
      }
      _find(_env(context));
      _wanted = _result.auto || _wanted && !_result.isEmpty;
    });
  }

  void _choose(CompletionItem item) {
    final CaretText? now = _now;
    if (identical(item, _retry)) {
      _editor?.names.retry();
      return;
    }
    if (now == null) return;
    final AppliedCompletion done;
    if (item.kind == CompletionKind.value) {
      done = AppliedCompletion(item.insert, item.insert.length, item.insert.length, const <TabStop>[]);
    } else {
      done = _result.apply(now.text, item);
    }
    _write(CaretText(done.text, anchor: done.selectionStart, caret: done.selectionEnd));
    setState(() {
      _wanted = item.reopen;
      _stops = done.stops;
    });
  }

  void _write(CaretText next) {
    _writing = true;
    _control.edit(next);
    _writing = false;
    _now = next;
    _typing = false;
  }

  bool _key(KeyPress press) {
    if (_stops.isNotEmpty && press.key == BoxKey.tab && !press.shift) {
      final TabStop next = _stops.first;
      final List<TabStop> rest = _stops.sublist(1);
      _writing = true;
      _control.select(next.start, caret: next.end);
      _writing = false;
      setState(() {
        _stops = rest;
        _now = _control.value ?? _now;
      });
      return true;
    }
    if (_stops.isNotEmpty && press.key == BoxKey.escape) {
      setState(() => _stops = const <TabStop>[]);
      return true;
    }
    return widget.onKey?.call(press) ?? false;
  }

  void _focus(bool on) {
    setState(() {
      _focused = on;
      _typing = false;
      _wanted = on && _whole;
      if (!on) {
        _stops = const <TabStop>[];
        _now = null;
      } else {
        final CaretText? there = _control.value;
        // In Simple the field showed the text without its tags.
        _now = there?.text == widget.value ? there : CaretText.atEnd(widget.value);
      }
    });
    widget.onFocus?.call(on);
  }

  Widget _field(KeyHandler? keys, BoxSemantics semantics, List<CaretMark> marks, String shown) {
    final Widget field = WorkText(
      id: widget.id,
      value: shown,
      onChanged: _changed,
      control: _control,
      label: widget.label,
      placeholder: widget.placeholder,
      maxLines: widget.quiet ? _anyLines : widget.lines,
      flat: widget.quiet,
      marks: marks,
      code: widget.code,
      disabled: widget.disabled,
      readOnly: widget.readOnly,
      autofocus: widget.autofocus,
      onCaret: _moved,
      onSubmitted: widget.onSubmitted,
      onFocus: _focus,
      onKey: (KeyPress press) => (keys?.call(press) ?? false) || _key(press),
      semantics: semantics,
    );
    if (!widget.quiet || marks.isEmpty) return field;
    final Color problem = WorkColors.of(context).problem;
    return StyledBox(styles: const <BoxStyle>[
      _column
    ], children: <Widget>[
      field,
      for (final String reason in <String>{for (final CaretMark mark in marks) mark.reason}.take(2))
        StyledBox(styles: const <BoxStyle>[_reason], children: <Widget>[FaultLine(reason, tone: marks.any((CaretMark each) => each.reason == reason && each.tone == problem) ? WorkTone.problem : WorkTone.warning)]),
    ]);
  }

  /// More than a line of a script ever has.
  static const int _anyLines = 200;
  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, minWidth: Length.zero);
  static const BoxStyle _reason = BoxStyle(padding: Insets.only(left: Length.px(7), bottom: Length.px(4)));

  @override
  Widget build(BuildContext context) {
    if (widget.profile.isNone && widget.suggestions.isEmpty) return _field(null, const BoxSemantics(), const <CaretMark>[], widget.value);
    final CompletionEnv env = _env(context);
    _find(env);
    final String text = widget.value;
    final bool plain = _simple && widget.profile.miniMessage && !_focused && (text.contains('<') || text.contains('&') || text.contains('§'));
    final CaretText? now = _now;
    return WorkSuggest<CompletionItem>(
      label: _result.title.isEmpty ? widget.label ?? 'Values' : _result.title,
      matches: _wanted ? _matches : const <WorkMatch<CompletionItem>>[],
      word: now == null || _result.from > now.caret ? '' : now.text.substring(_result.from, now.caret),
      takesFirst: !_whole,
      countLabel: (int count) => countOf(count, 'suggestion'),
      emptyLabel: 'Nothing to complete here',
      at: _whole ? null : () => _control.area,
      onAsked: () => setState(() => _wanted = true),
      onChosen: _choose,
      builder: (KeyHandler keys, BoxSemantics semantics) => _field(keys, semantics, plain ? const <CaretMark>[] : _marks(context, env, text), plain ? guiTextRuns(text, sample: false).map((McTextRun run) => run.text).join() : text),
    );
  }
}

/// A color beside its name.
class _Swatch extends StatelessWidget {
  const _Swatch(this.hex);

  final String hex;

  static const BoxStyle _box = BoxStyle(width: Length.px(14), height: Length.px(14), shrink: 0, corners: BoxCorners.all(Length.px(3)));

  @override
  Widget build(BuildContext context) => StyledBox(semantics: BoxSemantics.decoration, styles: <BoxStyle>[
        _box,
        BoxStyle(background: GameColors.parse(hex), outline: BoxLine(1, WorkColors.of(context).border)),
      ]);
}

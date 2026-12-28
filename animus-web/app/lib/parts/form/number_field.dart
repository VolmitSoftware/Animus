import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import 'json_field.dart' show FaultLine;

/// Why the text in a control is no value: [now] while it stands there, and
/// [left] after the field was left and went back to what it had before.
typedef FieldFault = ({String? now, String? left});

class _Faults extends InheritedWidget {
  const _Faults(this.report, {required super.child});

  /// Takes the fault of the field [from], or null once it has none.
  final void Function(Object from, FieldFault? fault) report;

  @override
  bool updateShouldNotify(_Faults oldWidget) => false;
}

/// Keeps the faults of the [NumberField]s in [hearing], for a row that says
/// them itself.
mixin HearsFields<W extends StatefulWidget> on State<W> {
  final Map<Object, FieldFault> _faults = <Object, FieldFault>{};

  /// Why a text is no value now, and why the last one was given up.
  String? get fieldFault => _faults.values.map((FieldFault each) => each.now).nonNulls.firstOrNull;
  String? get fieldLeft => _faults.values.map((FieldFault each) => each.left).nonNulls.firstOrNull;

  Widget hearing(Widget child) => _Faults(_hear, child: child);

  void _hear(Object from, FieldFault? fault) {
    if (_faults[from] == fault) return;
    fault == null ? _faults.remove(from) : _faults[from] = fault;
    if (mounted) setState(() {});
  }
}

/// Says the faults of the fields in [child] below all of it.
class FaultsBelow extends StatefulWidget {
  const FaultsBelow({required this.child, super.key});

  final Widget child;

  @override
  State<FaultsBelow> createState() => _FaultsBelowState();
}

class _FaultsBelowState extends State<FaultsBelow> with HearsFields<FaultsBelow> {
  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(4), minWidth: Length.zero);

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[
        _column
      ], children: <Widget>[
        hearing(widget.child),
        if (fieldFault ?? fieldLeft case final String fault) FaultLine(fault, tone: fieldFault == null ? WorkTone.warning : WorkTone.problem),
      ]);
}

/// A number of a form. Alt with the arrow keys takes a tenth of a step.
///
/// Each value counts while it is typed. A text that turns out to be none
/// takes back what its beginning wrote, stays until the field is left, and
/// then gives way to the value from before with the reason beside it.
class NumberField extends StatefulWidget {
  const NumberField({
    required this.value,
    required this.onChanged,
    this.label,
    this.id,
    this.min,
    this.max,
    this.step = 1,
    this.whole = false,
    this.required = false,
    this.letter,
    this.unit,
    this.placeholder,
    this.settles,
    this.onPaste,
    this.live = true,
    this.disabled = false,
    this.readOnly = false,
    this.width = 150,
    super.key,
  });

  final double? value;
  final ValueChanged<double?> onChanged;
  final String? label, id, letter, unit, placeholder;
  final double? min, max;
  final double step, width;
  final bool whole, required, disabled, readOnly;

  /// Without it a value counts once the field is left.
  final bool live;

  /// What [value] becomes for a number that was typed, where the caller
  /// rounds or converts it. The text stays as typed until the field is left.
  final double Function(double typed)? settles;
  final PasteHandler? onPaste;

  @override
  State<NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<NumberField> {
  bool _focused = false;

  /// The value to go back to: the one when the field got the focus, or a
  /// later one that stood there for a while.
  double? _before;

  /// The last number that was typed, what [NumberField.value] becomes for it,
  /// and whether the field still shows it.
  double? _sent, _expected;
  bool _typing = false;
  Timer? _stands;
  String? _fault, _left;
  _Faults? _row;

  double? _settled(double? typed) => typed == null ? null : widget.settles?.call(typed) ?? typed;

  @override
  void didUpdateWidget(NumberField oldWidget) {
    if (widget.value == oldWidget.value) return;
    // A value from elsewhere, such as from Undo, ends what is being typed.
    if (widget.value != _expected) _typing = false;
    if (_left != null && widget.value != _before) scheduleMicrotask(() => _say(_fault, null));
  }

  @override
  void dispose() {
    _stands?.cancel();
    final _Faults? row = _row;
    if (_fault != null || _left != null) scheduleMicrotask(() => row?.report(this, null));
  }

  void _say(String? now, String? left) {
    if (!mounted || now == _fault && left == _left) return;
    _fault = now;
    _left = left;
    _row?.report(this, now == null && left == null ? null : (now: now, left: left));
    setState(() {});
  }

  void _put(double? next) {
    _say(null, null);
    if (!widget.live) return widget.onChanged(next);
    _sent = next;
    _expected = _settled(next);
    _typing = true;
    _stands?.cancel();
    _stands = Timer(const Duration(seconds: 1), () => _before = _expected);
    widget.onChanged(next);
  }

  bool _paste(String text) {
    if (!widget.onPaste!(text)) return false;
    _typing = false;
    return true;
  }

  void _hear(String? fault) {
    if (!_focused) return;
    if (fault != null) {
      _stands?.cancel();
      _say(fault, null);
      // A number from before the visit is there, unless the file had none.
      if (_typing && _expected != _before && (_before != null || !widget.required)) {
        _expected = _before;
        widget.onChanged(_before);
      }
      return;
    }
    final String? was = _fault;
    if (was == null) return;
    // Leaving the field and typing on both end the fault. Which one it was
    // shows once the key or the press is through.
    PageWindow.of(context).afterBuild(() {
      if (!mounted) return;
      if (!_focused) {
        _say(null, was);
      } else if (_fault == was) {
        _say(null, null);
        if (_typing && _expected != _settled(_sent)) _put(_sent);
      }
    });
    setState(() {});
  }

  void _focus(bool inside) {
    if (inside == _focused) return;
    _focused = inside;
    if (inside) {
      _before = widget.value;
      _expected = widget.value;
      _say(null, null);
    } else {
      setState(() => _typing = false);
    }
  }

  bool _onKey(KeyPress press) {
    final int way = switch (press.key) {
      BoxKey.arrowUp => 1,
      BoxKey.arrowDown => -1,
      _ => 0,
    };
    if (way == 0 || widget.whole || widget.readOnly || !press.alt || press.control || press.meta || press.shift) return false;
    final double from = (_typing ? _sent : widget.value) ?? WorkNumber.read(widget.placeholder ?? '') ?? 0;
    // Adding tenths leaves a tail of digits behind.
    final double to = (((from + way * widget.step / 10) * 1e6).roundToDouble() / 1e6).clamp(widget.min ?? double.negativeInfinity, widget.max ?? double.infinity);
    _put(to);
    return true;
  }

  static const BoxStyle _box = BoxStyle(width: Length.full, minWidth: Length.zero);

  @override
  Widget build(BuildContext context) {
    _row = context.dependOnInheritedWidgetOfExactType<_Faults>();
    return StyledBox(
      onKey: _onKey,
      onFocus: _focus,
      styles: <BoxStyle>[_box, BoxStyle(maxWidth: Length.px(widget.width))],
      children: <Widget>[
        WorkNumber(
          id: widget.id,
          label: widget.label,
          value: _typing ? _sent : widget.value,
          min: widget.min,
          max: widget.max,
          step: widget.step,
          whole: widget.whole,
          required: widget.required,
          letter: widget.letter,
          unit: widget.unit,
          placeholder: widget.placeholder,
          disabled: widget.disabled,
          readOnly: widget.readOnly,
          width: widget.width,
          onPaste: widget.onPaste == null ? null : _paste,
          live: widget.live,
          onProblem: _hear,
          onChanged: _put,
        ),
        if (_row == null)
          if (_fault ?? _left case final String fault) FaultLine(fault, tone: _fault == null ? WorkTone.warning : WorkTone.problem),
      ],
    );
  }
}

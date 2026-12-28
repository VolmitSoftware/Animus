import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/inspect/behavior_steps.dart';
import 'setting_row.dart';

/// A time that the file has in ticks or, with [seconds], in seconds. The field
/// also takes "2 minutes".
class TimeRow extends StatefulWidget implements SettingPlace {
  const TimeRow(this.file, this.path, {required this.value, required this.onChanged, this.label, this.tip, this.tools = const <Widget>[], this.seconds = false, this.min = 1, this.max = 72000, this.placeholder, super.key});

  final FileContext file;
  final String path;
  final String? label;
  final Object? value;

  /// Null for an empty field, where [placeholder] says what counts then.
  final ValueChanged<int?> onChanged;
  final String? tip, placeholder;
  final List<Widget> tools;
  final bool seconds;
  final int min, max;

  @override
  Iterable<String> get places => <String>[path];

  @override
  State<TimeRow> createState() => _TimeRowState();
}

class _TimeRowState extends State<TimeRow> {
  String? _typed, _fault, _note;

  @override
  void didUpdateWidget(TimeRow oldWidget) {
    if (oldWidget.value != widget.value && _typed == null) _note = null;
  }

  int? _read(String text) => widget.seconds ? parseSeconds(text) : parseTicks(text);

  String _words(num time) => widget.seconds ? durationWords(time.round() * 20) : ticksWords(time);

  void _type(String text) {
    final int? time = _read(text);
    final bool empty = text.trim().isEmpty;
    final int? held = time?.clamp(widget.min, widget.max);
    setState(() {
      _typed = text;
      _fault = empty || time != null ? null : (widget.seconds ? 'Type seconds or a time, such as 90 or 2 hours' : 'Type ticks or a time, such as 40 or 2 seconds');
      _note = time == null || held == time ? null : 'Set to ${_words(held!)}, the ${time > held ? 'most' : 'least'} it takes';
    });
    if (held != null) {
      widget.onChanged(held);
    } else if (empty && widget.placeholder != null) {
      widget.onChanged(null);
    }
  }

  static const BoxStyle _box = BoxStyle(width: Length.full, minWidth: Length.zero, maxWidth: Length.px(150));

  @override
  Widget build(BuildContext context) {
    final num? value = widget.value is num ? widget.value! as num : null;
    final String label = widget.label ?? widget.file.entry(widget.path)?.label ?? widget.path;
    final String shown = value == null ? '' : _words(value);
    final String text = _typed ?? shown;
    // The field has one of the two ways to say it, and the note the other.
    final String other = value == null ? text : (text == shown || int.tryParse(text.trim()) != null ? durationWords(value.round() * (widget.seconds ? 20 : 1)) : shown);
    return SettingRow(
      widget.file,
      widget.path,
      label: label,
      tip: widget.tip,
      tools: widget.tools,
      fault: _fault,
      note: _note ?? (other == text ? null : other),
      control: (String id) => StyledBox(styles: const <BoxStyle>[_box], children: <Widget>[
        WorkText(
          id: id,
          label: label,
          value: text,
          placeholder: widget.placeholder,
          onChanged: _type,
          onFocus: (bool inside) {
            if (!inside && mounted) setState(() => _typed = _fault = null);
          },
        ),
      ]),
    );
  }
}

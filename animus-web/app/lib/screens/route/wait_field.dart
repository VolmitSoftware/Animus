import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/npc/route_fields.dart';
import '../../logic/npc/route_model.dart' show routeMaxWait;
import '../../parts/form/number_field.dart';
import '../../parts/form/setting_row.dart';

/// How long the walk rests: one time, or one drawn between two. The file
/// keeps ticks, and the fields show seconds.
class WaitRow extends StatefulWidget implements SettingPlace {
  const WaitRow(this.file, this.path, {required this.placeholder, this.label = 'Wait', this.tip, super.key});

  final FileContext file;
  final String path, label;
  final String? tip;

  /// The wait that counts while the file has none.
  final String placeholder;

  @override
  Iterable<String> get places => <String>[path];

  @override
  State<WaitRow> createState() => _WaitRowState();
}

class _WaitRowState extends State<WaitRow> {
  /// Range was chosen before both ends are there.
  bool? _range;
  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, columnGap: Length.px(WorkSize.gap), rowGap: Length.px(4), minWidth: Length.zero);
  static const BoxStyle _field = BoxStyle(grow: 1, basis: Length.px(80), minWidth: Length.zero, maxWidth: Length.px(150));

  Object? get _value => widget.file.latest.at(widget.path);
  bool get _ranged => _value == null ? _range ?? false : _value is List<Object?>;

  (double?, double?) get _ends {
    double? seconds(Object? ticks) => switch (asInt(ticks)) {
          final int count => ticksToSeconds(count).toDouble(),
          null => null,
        };
    return switch (_value) {
      final List<Object?> ends => (seconds(ends.elementAtOrNull(0)), seconds(ends.elementAtOrNull(1))),
      final Object? one => (seconds(one), seconds(one)),
    };
  }

  void _write(Object? ticks) => widget.file.latest.edit(widget.path, ticks, step: changeStep(widget.label), coalesce: widget.path);

  void _turn(bool range) {
    final (double? low, double? high) = _ends;
    setState(() => _range = range);
    _write(waitFromSeconds(low, range ? high : null, range: range));
  }

  Widget _seconds(String? id, String label, double? value, void Function(double? next) onChanged, {String? placeholder}) => StyledBox(styles: const <BoxStyle>[
        _field
      ], children: <Widget>[
        NumberField(
          id: id,
          label: label,
          value: value,
          min: 0,
          max: ticksToSeconds(routeMaxWait).toDouble(),
          step: .5,
          unit: 's',
          placeholder: placeholder,
          onChanged: onChanged,
        ),
      ]);

  @override
  Widget build(BuildContext context) {
    final bool ranged = _ranged;
    final (double? low, double? high) = _ends;
    return SettingRow(
      widget.file,
      widget.path,
      label: widget.label,
      tip: widget.tip,
      control: (String id) => StyledBox(styles: const <BoxStyle>[
        _line
      ], children: <Widget>[
        if (ranged) ...<Widget>[
          _seconds(id, 'Shortest wait', low, (double? next) => _write(waitFromSeconds(next, _ends.$2, range: true)), placeholder: '0'),
          _seconds(null, 'Longest wait', high, (double? next) => _write(waitFromSeconds(_ends.$1, next, range: true))),
        ] else
          _seconds(id, widget.label, low, (double? next) => _write(waitFromSeconds(next, null, range: false)), placeholder: widget.placeholder),
        WorkChoice<bool>(label: '${widget.label}, kind', value: ranged, options: const <WorkOption<bool>>[WorkOption<bool>(false, 'Fixed'), WorkOption<bool>(true, 'Range')], onChanged: _turn),
      ]),
    );
  }
}

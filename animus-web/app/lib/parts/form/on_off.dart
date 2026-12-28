import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

/// Every setting that is on or off, beside the choices of the same look.
class OnOff extends StatelessWidget {
  const OnOff({required this.label, required this.value, required this.onChanged, this.id, super.key});

  final String label;
  final String? id;

  /// Null while it is on for some of many and off for the others.
  final bool? value;

  /// Null switches it off.
  final ValueChanged<bool>? onChanged;

  static const List<WorkOption<bool>> _states = <WorkOption<bool>>[WorkOption<bool>(true, 'On'), WorkOption<bool>(false, 'Off')];

  @override
  Widget build(BuildContext context) => WorkChoice<bool>(id: id, label: label, value: value, options: _states, disabled: onChanged == null, onChanged: (bool next) => onChanged?.call(next));
}

/// A setting that can also be left to what counts without it.
class OnOffOrLeft extends StatelessWidget {
  const OnOffOrLeft({required this.label, required this.value, required this.onChanged, this.left = 'Default', this.standard, this.id, super.key});

  final String label;
  final String? id;
  final bool? value;
  final ValueChanged<bool?> onChanged;

  /// Names the choice without a value, with the [standard] where one is known.
  final String left;
  final bool? standard;

  @override
  Widget build(BuildContext context) => WorkChoice<_State>(
        id: id,
        label: label,
        value: switch (value) { null => _State.left, true => _State.on, false => _State.off },
        options: <WorkOption<_State>>[
          WorkOption<_State>(_State.left, switch (standard) { null => left, true => '$left (on)', false => '$left (off)' }),
          const WorkOption<_State>(_State.on, 'On'),
          const WorkOption<_State>(_State.off, 'Off'),
        ],
        onChanged: (_State next) => onChanged(switch (next) { _State.left => null, _State.on => true, _State.off => false }),
      );
}

enum _State { left, on, off }

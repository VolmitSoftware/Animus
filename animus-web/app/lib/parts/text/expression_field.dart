import 'package:arcane_ui/arcane_ui.dart';

import '../../logic/suggest/field_profile.dart';
import 'guide_field.dart';

/// One expression of the behavior language, such as `flag('met') && time < 100`.
class ExpressionField extends StatelessWidget {
  const ExpressionField({required this.value, required this.onChanged, this.label, this.id, this.placeholder, this.lines = 1, this.disabled = false, this.autofocus = false, super.key});

  final String value;
  final ValueChanged<String> onChanged;
  final String? label, id, placeholder;
  final int lines;
  final bool disabled, autofocus;

  @override
  Widget build(BuildContext context) => GuideField(
        value: value,
        onChanged: onChanged,
        profile: FieldProfile.behaviorExpression,
        label: label,
        id: id,
        placeholder: placeholder,
        lines: lines,
        code: true,
        disabled: disabled,
        autofocus: autofocus,
      );
}

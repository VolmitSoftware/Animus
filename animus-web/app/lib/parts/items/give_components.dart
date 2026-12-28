import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

/// The components of an item as NPCs have them: the text after the id in a
/// give command, `[enchantment_glint_override=true]`.
class GiveComponents extends StatelessWidget {
  const GiveComponents({required this.value, required this.onChanged, required this.label, this.id, super.key});

  static const String tip = 'The text after the id in a give command.';

  /// What the file has. Anything but a text shows as an empty field.
  final Object? value;

  /// Null takes them out.
  final ValueChanged<String?> onChanged;
  final String label;
  final String? id;

  @override
  Widget build(BuildContext context) => WorkText(
        id: id,
        label: label,
        code: true,
        value: value is String ? value! as String : '',
        placeholder: '[enchantment_glint_override=true]',
        onChanged: (String next) => onChanged(next.trim().isEmpty ? null : next.trim()),
      );
}

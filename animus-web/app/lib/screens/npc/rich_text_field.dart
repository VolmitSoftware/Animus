import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../logic/gui/gui_text.dart' show guiFormatted;
import '../../logic/suggest/field_profile.dart';
import '../../parts/game_text.dart';
import '../../parts/text/guide_field.dart';

/// A name or a line above a body: color codes and tags, but no placeholders.
/// Once it has colors it shows as players read it.
class RichTextField extends StatelessWidget {
  const RichTextField({required this.value, required this.onChanged, required this.label, this.id, this.placeholder, this.sample = true, this.disabled = false, this.autofocus = false, super.key});

  final String value;
  final ValueChanged<String> onChanged;
  final String label;
  final String? id, placeholder;
  final bool sample, disabled, autofocus;

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(WorkSize.gap), minWidth: Length.zero, grow: 1);

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[
        _column
      ], children: <Widget>[
        GuideField(id: id, label: label, value: value, placeholder: placeholder, profile: FieldProfile.richText, disabled: disabled, autofocus: autofocus, onChanged: onChanged),
        if (sample && guiFormatted(value)) StyledBox(children: <Widget>[GameText(value, sample: false)]),
      ]);
}

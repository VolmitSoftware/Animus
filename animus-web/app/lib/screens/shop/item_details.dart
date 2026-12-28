import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart';
import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/item_components.dart';
import '../../logic/inspect/named_ids.dart' show idName;
import '../../logic/minecraft_ids.dart';
import '../../logic/suggest/completion_sources.dart';
import '../../parts/form/number_field.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/gui/gui_rows.dart';
import '../../parts/pick/pick_field.dart';
import '../../parts/text/guide_field.dart';

/// The enchantments, the model number and the other components of an item of a
/// shop. The file keeps them as the text of a give command.
List<Widget> itemDetailRows(FileContext file, String item, String name) {
  final String path = below(item, 'components');
  final String text = asString(file.at(path)) ?? '';
  final List<(String, String)>? parts = readComponents(text);
  final Map<String, int>? enchantments = parts == null ? null : readEnchantments(componentValue(parts, 'enchantments'));
  final String? model = parts == null ? null : componentValue(parts, 'custom_model_data');
  final num? number = readModelNumber(model);

  void put(String? next, {String? step}) => file.latest.edit(path, next, step: step ?? 'change the details of $name', coalesce: step == null ? path : null);
  void enchant(Map<String, int> next, {String? step}) => put(writeComponents(withComponent(readComponents(asString(file.latest.at(path))) ?? parts!, 'enchantments', writeEnchantments(next))), step: step);

  // While somebody types the text it is no list for most of the time, so the
  // two rows rest then instead of leaving.
  return <Widget>[
    SettingPart(
      places: <String>[path],
      child: WorkProperty(
        label: 'Enchantments',
        wide: true,
        control: _Enchantments(name: name, levels: enchantments ?? const <String, int>{}, disabled: enchantments == null, onChanged: enchant),
      ),
    ),
    SettingPart(
      places: <String>[path],
      child: WorkProperty(
        label: 'Model number',
        tip: 'For a model of a resource pack. The file has it as custom_model_data.',
        control: NumberField(
          label: '$name, model number',
          value: number?.toDouble(),
          placeholder: model != null && number == null ? 'In another form' : 'None',
          disabled: parts == null || model != null && number == null,
          onChanged: (double? next) => put(writeComponents(withComponent(parts!, 'custom_model_data', next == null ? null : writeModelNumber(next)))),
        ),
      ),
    ),
    SettingRow(
      file,
      path,
      label: 'Components',
      docs: Docs.shopEntries,
      warning: parts == null ? 'This is no [key=value] list, so only its text can be changed' : (enchantments == null ? 'The enchantments are written in a form that has no fields here' : null),
      wide: true,
      control: (String id) => GuideField(id: id, label: '$name, components', code: true, value: text, placeholder: '[custom_name="Fresh"]', onChanged: (String next) => put(next.trim().isEmpty ? null : next.trim())),
    ),
  ];
}

class _Enchantments extends StatelessWidget {
  const _Enchantments({required this.name, required this.levels, required this.disabled, required this.onChanged});

  final String name;
  final Map<String, int> levels;
  final bool disabled;
  final void Function(Map<String, int> next, {String? step}) onChanged;

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, align: BoxAlign.start, rowGap: Length.px(4), minWidth: Length.zero);
  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(6), minWidth: Length.zero, maxWidth: Length.percent(100));
  static const BoxStyle _name = BoxStyle(width: Length.px(160), shrink: 1, minWidth: Length.zero, whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true);

  static final RegExp _id = RegExp(r'^[a-z0-9_.-]+(:[a-z0-9_./-]+)?$');

  @override
  Widget build(BuildContext context) => Watch<List<String>>(
        read: (Editor editor) => editor.names.sources.registry(RegistryKind.enchantment),
        also: (name, disabled, levels.entries.map((MapEntry<String, int> each) => '${each.key} ${each.value}').join('\n')),
        builder: (BuildContext context, Editor editor, List<String> known) => StyledBox(styles: const <BoxStyle>[
          _column
        ], children: <Widget>[
          for (final MapEntry<String, int> each in levels.entries)
            FaultsBelow(
              key: ValueKey<String>(each.key),
              child: StyledBox(styles: const <BoxStyle>[
                _line
              ], children: <Widget>[
                StyledBox.text(idName(each.key), tag: BoxTag.span, title: each.key, styles: const <BoxStyle>[_name]),
                NumberField(
                  label: '$name, level of ${idName(each.key)}',
                  value: each.value.toDouble(),
                  min: 1,
                  max: 255,
                  whole: true,
                  required: true,
                  width: 92,
                  onChanged: (double? level) {
                    if (level != null) onChanged(<String, int>{...levels, each.key: level.toInt()});
                  },
                ),
                IconButton(icon: ArcaneIcon.x(size: IconSize.sm), tooltip: 'Remove ${idName(each.key)}', size: ButtonSize.iconSm, onPressed: () => onChanged(<String, int>{...levels}..remove(each.key), step: 'remove an enchantment')),
              ]),
            ),
          PickField<String>(
            label: 'Add enchantment',
            adds: true,
            disabled: disabled,
            nothing: 'Type the id of an enchantment',
            picks: () => <Pick<String>>[
              for (final String id in known)
                if (!levels.containsKey(withNamespace(id))) Pick<String>(withNamespace(id), idName(id), words: <String>[id]),
            ],
            typed: (String text) => _id.hasMatch(text.trim()) && !levels.containsKey(withNamespace(text.trim())) ? withNamespace(text.trim()) : null,
            onPicked: (String id) => onChanged(<String, int>{...levels, id: 1}, step: 'add an enchantment'),
          ),
        ]),
      );
}

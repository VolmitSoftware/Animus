import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/npc/item_slots.dart';
import '../../logic/words.dart' show inSentence;
import '../../model/document_kind.dart';
import '../form/json_field.dart';
import '../form/number_field.dart';
import '../form/setting_row.dart';
import 'give_components.dart';
import 'item_picker.dart';

/// One item of the file: which one, how many, and its components in Advanced.
/// The file has it as an id, or as an object with `id`, `count` and
/// `components`. An id stays one until there is more to say.
class ItemRow extends StatelessWidget implements SettingPlace {
  const ItemRow(this.file, this.path, {this.label, this.counted = true, this.required = false, this.given = false, this.first = const <String>[], this.tools = const <Widget>[], super.key});

  final FileContext file;
  final String path;
  final String? label;

  /// Whether a number of them can be set.
  final bool counted;
  final bool required;

  /// The file has the components as the text of a give command,
  /// `[enchantment_glint_override=true]`. GUIs have them as an object.
  final bool given;

  /// Ids that fit here best, listed before the others.
  final List<String> first;
  final List<Widget> tools;

  @override
  Iterable<String> get places => <String>[path];

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, columnGap: Length.px(WorkSize.gap), rowGap: Length.px(4), minWidth: Length.zero);
  static const BoxStyle _pick = BoxStyle(grow: 1, shrink: 1, basis: Length.px(160), minWidth: Length.zero);

  JsonMap get _map {
    final Object? now = file.latest.at(path);
    return now is String ? <String, Object?>{'id': now} : asMap(now);
  }

  JsonMap get _bare => <String, Object?>{..._map}..remove('components');

  void _write(JsonMap next, String step, {String? coalesce}) {
    final bool plain = file.latest.at(path) is String && next.length == 1;
    file.latest.edit(path, plain ? next['id'] : next, step: step, coalesce: coalesce);
  }

  @override
  Widget build(BuildContext context) {
    final Object? value = file.at(path);
    final JsonMap item = value is String ? <String, Object?>{'id': value} : asMap(value);
    final String id = asString(item['id']) ?? '';
    final String name = label ?? file.entry(path)?.label ?? 'Item';
    final Object? components = item['components'];
    return StyledBox(children: <Widget>[
      SettingRow(
        file,
        path,
        label: label,
        tools: tools,
        control: (String control) => StyledBox(styles: const <BoxStyle>[
          _line
        ], children: <Widget>[
          StyledBox(styles: const <BoxStyle>[
            _pick
          ], children: <Widget>[
            ItemPicker(
              id: control,
              value: id,
              label: name,
              first: first,
              required: required,
              checked: file.kind != DocumentKind.shop,
              onChanged: (String next) => next.isEmpty ? file.edit(path, null, step: 'empty ${inSentence(name)}') : _write(<String, Object?>{..._map, 'id': next}, changeStep(name)),
            ),
          ]),
          if (counted && id.isNotEmpty)
            NumberField(
              label: '$name, amount',
              value: itemCount(item).toDouble(),
              min: 1,
              max: maxStack.toDouble(),
              whole: true,
              required: true,
              width: 92,
              onChanged: (double? count) {
                if (count != null) _write(withCount(_map, count.toInt()), 'change the amount of ${inSentence(name)}', coalesce: '$path.count');
              },
            ),
        ]),
      ),
      if (file.advanced && id.isNotEmpty && given)
        SettingRow(
          file,
          childPath(path, 'components'),
          label: 'Components',
          tip: GiveComponents.tip,
          control: (String control) => GiveComponents(
            id: control,
            label: '$name, components',
            value: components,
            onChanged: (String? next) => _write(<String, Object?>{..._bare, 'components': ?next}, 'change the components of ${inSentence(name)}', coalesce: '$path.components'),
          ),
        )
      else if (file.advanced && id.isNotEmpty)
        SettingRow(
          file,
          childPath(path, 'components'),
          label: 'Components',
          wide: true,
          control: (String control) => JsonField(
            id: control,
            label: '$name, components',
            value: components ?? const <String, Object?>{},
            lines: 6,
            accepts: (Object? next) => next is JsonMap ? null : 'Needs an object',
            onChanged: (Object? next) {
              final JsonMap map = asMap(next);
              _write(<String, Object?>{..._bare, if (map.isNotEmpty) 'components': map}, 'change the components of ${inSentence(name)}', coalesce: '$path.components');
            },
          ),
        ),
    ]);
  }
}

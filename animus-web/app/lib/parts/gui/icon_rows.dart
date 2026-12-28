import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_catalog.dart';
import '../../logic/gui/gui_expression.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_text.dart' show guiPlainText;
import '../../logic/gui/gui_validation.dart' show refusedIconMessage;
import '../../logic/inspect/named_ids.dart' show idName;
import '../../logic/minecraft_ids.dart';
import '../../logic/npc/npc_appearance.dart' show bodyLabel;
import '../../logic/suggest/completion_sources.dart' show RegistryKind;
import '../../logic/words.dart';
import '../form/choice_field.dart';
import '../form/setting_row.dart';
import '../items/item_picker.dart';
import '../pick/pick_field.dart';
import 'gui_rows.dart';
import 'gui_scope.dart';
import 'gui_text_field.dart';
import 'style_rows.dart';

/// The kinds of icons by their names.
const Map<String, String> iconTypeLabels = <String, String>{'item': 'Item', 'playerHead': 'Player head', 'text': 'Text', 'block': 'Block', 'entity': 'Entity'};

/// What an icon shows, in a few words for its row.
String iconWords(JsonMap icon) => switch (asString(icon['type']) ?? 'item') {
      'item' => _idWords(asString(icon['item'])) ?? 'No item',
      'playerHead' => switch (asString(icon['player'])?.trim()) { null || '' => 'Head of nobody', final String player => _viewer.hasMatch(player) ? 'Head of the viewer' : 'Head of $player' },
      'text' => _plain(asString(icon['text'])) ?? 'Text',
      'block' => _idWords(asString(icon['block'])) ?? 'Block',
      'entity' => _idWords(asString(icon['entity'])) ?? 'Entity',
      final String other => other,
    };

final RegExp _viewer = RegExp(r'^\{\{\s*viewer\.name\s*\}\}$');

/// The first line of a text without its colors.
String? _plain(String? text) {
  final String line = guiPlainText((text ?? '').split('\n').first).trim();
  return line.isEmpty ? null : line;
}

String? _idWords(String? id) => id == null || id.isEmpty ? null : (id.contains('{{') ? id : idName(id));

/// The settings of the icon at [path].
List<Widget> iconRows(FileContext file, String path, GuiScope scope, {int depth = 1}) {
  final JsonMap icon = asMap(file.at(path));
  final String type = asString(icon['type']) ?? 'item';
  final List<String> types = scope.chest ? chestIconTypes : menuIconTypes;
  final bool refused = !types.contains(type);
  String at(String key) => childPath(path, key);
  Widget text(String key, String label, {GuiTextMode mode = GuiTextMode.template, int lines = 1, String? tip, String? placeholder, bool item = false, String? note}) =>
      GuiTextRow(file, at(key), label: label, mode: mode, names: scope.names, lines: lines, tip: tip, placeholder: placeholder, item: item, note: note);
  // What the server reads and does nothing with shows only where a file has it.
  final String unused = scope.chest ? 'Not used in a chest window' : 'Not used in a menu';
  bool has(String key) => file.at(at(key)) != null;
  return <Widget>[
    ChoiceRow<String>(
      file,
      at('type'),
      label: 'Kind',
      standard: 'item',
      keepsStandard: true,
      beside: false,
      options: <Pick<String>>[for (final String each in types) Pick<String>(each, iconTypeLabels[each] ?? each), if (refused) Pick<String>(type, '${iconTypeLabels[type] ?? type} (not available here)')],
      onChanged: (String next) => next == type ? null : file.latest.edit(path, _asKind(asMap(file.latest.at(path)), next), step: 'change the icon to ${inSentence(iconTypeLabels[next] ?? next)}'),
    ),
    if (refused)
      SettingPart(places: <String>[at('type')], child: GuiNotice(capital(refusedIconMessage(type, chest: scope.chest))))
    else ...<Widget>[
      if (type == 'item') ...<Widget>[
        GuiItemRow(file, at('item'), names: scope.names),
        NumberRow(file, at('count'), label: 'Count', whole: true, min: 1, max: 99, standard: 1),
        NumberRow(file, at('customModelValue'), label: 'Custom model', whole: true, placeholder: 'None'),
      ],
      if (type == 'playerHead') ...<Widget>[
        text('player', 'Player', tip: 'The player whose skin it shows.'),
        if (has('refreshTicks')) NumberRow(file, at('refreshTicks'), label: 'Skin refresh', unit: 'ticks', whole: true, min: 0, note: unused),
      ],
      if (type == 'text') ...<Widget>[
        text('text', 'Text', lines: 6),
        if (has('refreshTicks')) NumberRow(file, at('refreshTicks'), label: 'Refresh', unit: 'ticks', whole: true, min: 0, max: 1200, note: unused),
      ],
      if (type == 'block') GuiBlockRow(file, at('block'), label: 'Block', placeholder: 'Barrier'),
      if (type == 'entity') ...<Widget>[
        GuiEntityRow(file, at('entity')),
        NumberRow(file, at('width'), label: 'Click box width', unit: 'blocks', min: 0.01, max: 64, step: 0.1, placeholder: 'Default'),
        NumberRow(file, at('height'), label: 'Click box height', unit: 'blocks', min: 0.01, max: 64, step: 0.1, standard: 1),
      ],
      if (type != 'text' && type != 'entity') ...<Widget>[
        if (scope.chest || has('name')) text('name', 'Name', item: true, note: scope.chest ? null : unused),
        if (scope.chest || has('lore')) GuiLinesRow(file, at('lore'), label: 'Lore', names: scope.names, note: scope.chest ? null : unused),
      ],
      if ((type == 'item' || type == 'playerHead') && (!scope.chest || has('countFormat')))
        GuiTextRow(file, at('countFormat'), label: 'Count format', names: scope.names, placeholder: '{{ count }}', note: scope.chest ? unused : null),
      if (type == 'text' && asMap(icon['box']).isNotEmpty)
        SettingPart(
          places: <String>[at('box')],
          child: GuiNotice(
            asMap(icon['box'])['enabled'] == true ? 'A box panel is not supported. Use a background color.' : 'The box is off and does nothing.',
            tone: asMap(icon['box'])['enabled'] == true ? WorkTone.problem : WorkTone.warning,
            acts: <Widget>[GuiAct('Remove box', () => file.latest.edit(at('box'), null, step: 'remove box'))],
          ),
        ),
      if (!scope.chest && type != 'entity') styleGroup(file, at('style'), depth: depth + 1),
    ],
  ];
}

/// The icon as another kind, with what both have.
JsonMap _asKind(JsonMap icon, String next) => <String, Object?>{
      'type': next,
      if (next == 'item') 'item': asString(icon['item']) ?? 'minecraft:stone',
      if (next == 'playerHead') 'player': '{{ viewer.name }}',
      if (next == 'text') 'text': asString(icon['name']) ?? 'Text',
      if (next == 'block') 'block': 'minecraft:stone',
      if (next == 'entity') 'entity': 'minecraft:pig',
      if (icon['name'] != null && next != 'text' && next != 'entity') 'name': icon['name'],
      if (icon['lore'] != null && next != 'text' && next != 'entity') 'lore': icon['lore'],
      if (icon['style'] != null && next != 'entity') 'style': icon['style'],
    };

/// An item by its picture, or an expression that gives one.
class GuiItemRow extends StatefulWidget implements SettingPlace {
  const GuiItemRow(this.file, this.path, {this.label = 'Item', this.names = ExpressionNames.standard, super.key});

  final FileContext file;
  final String path, label;
  final ExpressionNames names;

  @override
  Iterable<String> get places => <String>[path];

  @override
  State<GuiItemRow> createState() => _GuiItemRowState();
}

class _GuiItemRowState extends State<GuiItemRow> {
  bool? _writes;

  @override
  void didUpdateWidget(GuiItemRow oldWidget) {
    if (oldWidget.file.full(oldWidget.path) != widget.file.full(widget.path)) _writes = null;
  }

  @override
  Widget build(BuildContext context) {
    final FileContext file = widget.file;
    final String item = asString(file.at(widget.path)) ?? '';
    final bool writes = _writes ?? item.contains('{{');
    final String step = changeStep(widget.label);
    return SettingRow(
      file,
      widget.path,
      label: widget.label,
      tools: <Widget>[
        IconButton(
          icon: writes ? ArcaneIcon.box(size: IconSize.sm) : ArcaneIcon.braces(size: IconSize.sm),
          tooltip: writes ? 'Pick an item' : 'Use an expression',
          size: ButtonSize.iconSm,
          onPressed: () => setState(() => _writes = !writes),
        ),
      ],
      control: (String id) => writes
          ? GuiTextField(id: id, value: item, names: widget.names, label: widget.label, placeholder: '{{ viewer.level }}', sample: false, onChanged: (String next) => file.edit(widget.path, next.isEmpty ? null : next, step: step, coalesce: widget.path))
          : ItemPicker(id: id, value: item.contains('{{') ? null : item, label: widget.label, required: true, onChanged: (String next) => file.edit(widget.path, next.isEmpty ? null : next, step: step)),
    );
  }
}

/// A block by its picture.
class GuiBlockRow extends StatelessWidget implements SettingPlace {
  const GuiBlockRow(this.file, this.path, {required this.label, this.placeholder, super.key});

  final FileContext file;
  final String path, label;
  final String? placeholder;

  @override
  Iterable<String> get places => <String>[path];

  @override
  Widget build(BuildContext context) => SettingRow(
        file,
        path,
        label: label,
        note: file.at(path) == null && placeholder != null ? '$placeholder while none is set' : null,
        control: (String id) => ItemPicker(id: id, value: asString(file.at(path)), label: label, blocks: true, onChanged: (String next) => file.edit(path, next.isEmpty ? null : next, step: changeStep(label))),
      );
}

/// A kind of mob, or the id of one that nobody here knows.
class GuiEntityRow extends StatelessWidget implements SettingPlace {
  const GuiEntityRow(this.file, this.path, {this.label = 'Entity', super.key});

  final FileContext file;
  final String path, label;

  static final RegExp _id = RegExp(r'^([a-z0-9_.-]+:)?[a-z0-9_./-]+$');

  @override
  Iterable<String> get places => <String>[path];

  @override
  Widget build(BuildContext context) {
    final String entity = asString(file.at(path)) ?? '';
    return SettingRow(
      file,
      path,
      label: label,
      control: (String id) => PickField<String>(
        id: id,
        label: label,
        value: entity.isEmpty ? null : entity,
        shown: entity.isEmpty ? null : bodyLabel(entity),
        picks: () => <Pick<String>>[for (final String each in file.editor.names.sources.registry(RegistryKind.entity)) Pick<String>(each, bodyLabel(each), detail: file.advanced ? each : null, words: <String>[each])],
        typed: (String text) => switch (text.trim()) { final String id when _id.hasMatch(id) => withNamespace(id), _ => null },
        onPicked: (String next) => file.edit(path, next, step: changeStep(label)),
      ),
    );
  }
}

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart' show DocLink;
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/npc/npc_attributes.dart';
import '../../logic/page/setting_index.dart';
import '../../logic/words.dart' show inSentence;
import '../../model/animus_document.dart';
import '../pick/pick_field.dart';
import 'number_field.dart';
import 'setting_row.dart';

const String _path = r'$.attributes';

/// One entry for each attribute of [place], so that a search finds it by its
/// name, and one that was added or has a problem leads to this [tab].
List<SettingEntry> attributeSettings(AttributePlace place, {required String tab, required String group, DocLink? docs}) => <SettingEntry>[
      for (final MapEntry<String, String> each in attributeLabels.entries)
        if (attributePlace(each.key) == place) SettingEntry(childPath(_path, each.key), each.value, tab: tab, group: group, advanced: true, docs: docs),
    ];

/// The numbers of the body that a file sets, with a way to set another one.
class AttributeRows extends StatelessWidget implements SettingPlace {
  const AttributeRows(this.file, {this.where, this.bodyType, this.depth = 0, super.key});

  final FileContext file;

  /// Which attributes stand here, by their id without `minecraft:`. Null
  /// shows all.
  final bool Function(String id)? where;

  /// The body whose attributes are offered first. Null for a trait group.
  final String? bodyType;
  final int depth;

  @override
  Iterable<String> get places => <String>[
        for (final AttributeSpec spec in attributeSpecs(file.schema))
          if (where?.call(spec.id) ?? true) ...<String>[childPath(_path, spec.id), childPath(_path, '$attributeNamespace${spec.id}')],
      ];

  @override
  Widget build(BuildContext context) => WorkProperties(depth: depth, children: rows(file, where: where, bodyType: bodyType));

  static List<Widget> rows(FileContext file, {bool Function(String id)? where, String? bodyType}) {
    final List<AttributeSpec> specs = <AttributeSpec>[for (final AttributeSpec spec in attributeSpecs(file.schema)) if (where?.call(spec.id) ?? true) spec];
    final Map<String, AttributeSpec> table = <String, AttributeSpec>{for (final AttributeSpec spec in specs) spec.id: spec};
    final Map<String, String> replaced = attributeOverrides(asMap(file.at(r'$.modules')));
    final Set<String> set = bareAttributes(file.at(_path)).keys.toSet();
    return <Widget>[
      for (final String key in asMap(file.at(_path)).keys)
        if (where?.call(bareAttributeId(key)) ?? true) _AttributeRow(file, key, spec: table[bareAttributeId(key)], replaced: replaced[bareAttributeId(key)], key: ValueKey<String>('attribute $key')),
      if (!file.finding)
        _add(file, specs, bodyType)
      else
        for (final AttributeSpec spec in specs)
          if (!set.contains(spec.id) && file.found!.entries.any((SettingEntry each) => each.path == file.full(childPath(_path, spec.id)))) _UnsetRow(file, spec),
    ];
  }

  static Widget _add(FileContext file, List<AttributeSpec> specs, String? bodyType) {
    final JsonMap set = bareAttributes(file.at(_path));
    final List<AttributeOption> options = attributeOptions(specs, set, bodyType);
    final bool full = options.every((AttributeOption option) => option.disabled);
    final Widget add = PickField<String>(
      label: full ? 'Every attribute is set' : 'Add attribute',
      adds: true,
      disabled: full,
      picks: () => <Pick<String>>[for (final AttributeOption option in options) if (!option.disabled) Pick<String>(option.value, option.label, group: option.group, note: option.description, words: option.keywords)],
      onPicked: (String id) => _start(file, specs.firstWhere((AttributeSpec each) => each.id == id)),
    );
    return GroupActs(<Widget>[add]);
  }
}

/// Gives the file the number that counts anyway, for somebody to change.
void _start(FileContext file, AttributeSpec spec) {
  file.expect(childPath(_path, spec.id));
  file.edit(_path, withAttribute(file.latest.at(_path), spec.id, jsonNumber(spec.defaultValue)), step: 'add ${inSentence(attributeLabel(spec.id))}');
}

/// An attribute that somebody looked for and that the file does not set.
class _UnsetRow extends StatelessWidget implements SettingPlace {
  const _UnsetRow(this.file, this.spec);

  final FileContext file;
  final AttributeSpec spec;

  @override
  Iterable<String> get places => <String>[childPath(_path, spec.id)];

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex);

  @override
  Widget build(BuildContext context) {
    final String label = attributeLabel(spec.id);
    return SettingRow(
      file,
      childPath(_path, spec.id),
      label: label,
      tip: spec.description,
      note: attributeRange(spec),
      control: (String id) => StyledBox(styles: const <BoxStyle>[
        _line
      ], children: <Widget>[
        Button(id: id, label: 'Add', semanticLabel: 'Add $label', icon: ArcaneIcon.plus(size: IconSize.sm), variant: ButtonVariant.outline, size: ButtonSize.sm, onPressed: () => _start(file, spec)),
      ]),
    );
  }
}

class _AttributeRow extends StatelessWidget implements SettingPlace {
  const _AttributeRow(this.file, this.written, {this.spec, this.replaced, super.key});

  final FileContext file;

  /// The id as the file has it.
  final String written;
  final AttributeSpec? spec;

  /// Why another setting counts in place of it.
  final String? replaced;

  @override
  Iterable<String> get places => <String>[childPath(_path, written)];

  @override
  Widget build(BuildContext context) {
    final String id = bareAttributeId(written);
    final String label = attributeLabel(id);
    final AttributeSpec? known = spec;
    final Object? value = file.at(childPath(_path, written));
    final String? fault = known == null ? 'Not an attribute the server knows' : known.problem(value);
    final bool said = file.problemsAt(childPath(_path, written)).any((Diagnostic each) => each.severity == DiagnosticSeverity.error);
    void put(num? next, {bool typing = false}) => file.edit(_path, withAttribute(file.latest.at(_path), id, next), step: next == null ? 'reset ${inSentence(label)}' : changeStep(label), coalesce: typing ? childPath(_path, id) : null);
    return SettingRow(
      file,
      childPath(_path, written),
      label: label,
      tip: <String>[if (known?.description case final String about when about.isNotEmpty) about, if (file.advanced) 'Id: $attributeNamespace$id'].join(' '),
      note: <String>[if (known != null) attributeRange(known), ?replaced].join('. '),
      fault: said ? null : fault,
      control: (String control) => NumberField(
        id: control,
        label: label,
        value: value is num ? value.toDouble() : null,
        min: known == null || known.minimum <= -double.maxFinite ? null : known.minimum,
        max: known == null || known.maximum >= double.maxFinite ? null : known.maximum,
        step: 0.1,
        required: true,
        placeholder: known == null ? null : formatAttribute(known.defaultValue),
        onChanged: (double? next) {
          if (next != null) put(jsonNumber(next), typing: true);
        },
      ),
      tools: <Widget>[
        IconButton(icon: ArcaneIcon.x(size: IconSize.sm), tooltip: known == null ? 'Remove $label' : 'Reset ${inSentence(label)} to ${formatAttribute(known.defaultValue)}', size: ButtonSize.iconSm, onPressed: () => put(null)),
      ],
    );
  }
}

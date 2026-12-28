import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/editor_view.dart' show FileState;
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_presets.dart';
import '../../logic/inspect/schema_fields.dart';
import '../../logic/offline/document_fixes.dart' show parseJsonPath;
import '../../logic/plural.dart';
import '../../logic/suggest/field_profile.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/ordered_rows.dart' show OrderedItem;
import '../../parts/form/schema_form.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/form/value_rows.dart';
import '../../parts/gui/gui_rows.dart';
import '../../parts/gui/named_rows.dart';
import '../../parts/pick/pick_field.dart';
import '../../parts/row_fact.dart';
import '../text_animation/text_animation_editor.dart' show animationOrders;

/// A kind of file that presets fill: "Damage indicators" for
/// `damage-indicators`.
String presetKindLabel(String kind) => switch (kind) {
      'inventories' => 'Chest GUIs',
      'animations' => 'Text animations',
      'motd' => 'Server list text',
      _ => '${kind[0].toUpperCase()}${kind.substring(1).replaceAll('-', ' ')}',
    };

/// Whether the preset [other] of [named] starts from [name], over any number
/// of others.
bool presetBuildsOn(JsonMap named, String other, String name) {
  final Set<String> seen = <String>{};
  String? at = other;
  while (at != null && seen.add(at)) {
    if (at == name) return true;
    at = asString(asMap(named[at])['extends']);
  }
  return false;
}

/// The defaults and the presets of one kind of file at a time.
class PresetsTab extends StatelessWidget {
  const PresetsTab(this.file, {super.key});

  final FileContext file;

  /// The kind that somebody picked, for as long as the file is known.
  static final Expando<String> _kinds = Expando<String>();

  static const String _defaults = r'$.defaults', _presets = r'$.presets';

  /// The kinds that have defaults or presets, in the order of the schema.
  static List<String> _used(FileContext file) {
    final JsonMap defaults = asMap(file.at(_defaults)), presets = asMap(file.at(_presets));
    return <String>[
      for (final String kind in presetKinds)
        if (defaults.containsKey(kind) || presets.containsKey(kind)) kind,
    ];
  }

  static String _kindOf(FileContext file) {
    final FileState state = file.state;
    if (file.wanted == null ? null : parseJsonPath(file.wanted!) case <JsonStep>['defaults' || 'presets', final String kind, ...] when presetKinds.contains(kind)) _kinds[state] = kind;
    return _kinds[state] ??= _used(file).firstOrNull ?? 'inventories';
  }

  @override
  Widget build(BuildContext context) => Watch<String>(
        read: (Editor editor) => _kindOf(file),
        also: file,
        builder: (BuildContext context, Editor editor, String kind) => file.finding ? _found() : _form(kind),
      );

  /// Find a setting goes over every kind that is in use.
  Widget _found() => StyledBox(children: <Widget>[
        for (final String kind in _used(file)) ...<Widget>[_defaultsOf(kind), _presetsOf(kind)],
      ]);

  Widget _form(String kind) => StyledBox(children: <Widget>[
        WorkProperties(children: <Widget>[
          WorkProperty(
            label: 'For',
            tip: 'The kind of file that the values are for. Only Gloss reads them. A file that names a preset gets a button that copies its values in.',
            control: PickField<String>(
              label: 'For',
              value: kind,
              shown: presetKindLabel(kind),
              picks: _picks,
              onPicked: (String next) => file.editor.view.change(() => _kinds[file.state] = next),
            ),
          ),
        ]),
        _defaultsOf(kind),
        _presetsOf(kind),
      ]);

  List<Pick<String>> _picks() {
    final List<String> used = _used(file);
    Pick<String> pick(String kind, String group) {
      final int presets = asMap(asMap(file.at(_presets))[kind]).length;
      return Pick<String>(kind, presetKindLabel(kind), group: group, detail: presets == 0 ? null : countOf(presets, 'preset'), words: <String>[kind]);
    }

    return <Pick<String>>[
      for (final String kind in used) pick(kind, 'In use'),
      for (final String kind in presetKinds)
        if (!used.contains(kind)) pick(kind, 'Others'),
    ];
  }

  Widget _defaultsOf(String kind) {
    final String path = childPath(_defaults, kind);
    final FileContext tidy = file.tidy(_defaults).tidy(path);
    return partGroup(
      tidy,
      'Defaults',
      <String>[path],
      () => _values(tidy, path, kind, label: 'Defaults for ${presetKindLabel(kind)}', depth: 0),
      of: kind,
      depth: 0,
      startsOpen: asMap(file.at(path)).isNotEmpty,
      summary: () => switch (asMap(file.at(path)).length) { 0 => 'Not set', final int count => 'Set $count' },
    );
  }

  Widget _presetsOf(String kind) {
    final String path = childPath(_presets, kind);
    final FileContext tidy = file.tidy(_presets);
    return partGroup(
      tidy,
      'Presets',
      <String>[path],
      () => <Widget>[
        NamedRows(
          tidy,
          path,
          label: 'Presets',
          noun: 'preset',
          nameTip: 'A new name goes to the presets that build on it as well.',
          nothing: 'No presets yet',
          code: false,
          refuses: (String to) => to.isEmpty ? 'Needs a name' : (validPresetName(to) ? null : r'Without .., / and \'),
          blank: (JsonMap now) {
            int next = now.length + 1;
            while (now.containsKey('preset$next')) {
              next++;
            }
            return ('preset$next', <String, Object?>{'extends': null, 'values': <String, Object?>{}});
          },
          renamed: (String name, String to) => _rename(path, name, to),
          removed: (String name, Object? value) => asMap(asMap(value)['values']).isEmpty ? null : 'Removed the preset $name',
          item: (String name, Object? value) {
            final String? base = asString(asMap(value)['extends']);
            final int set = asMap(asMap(value)['values']).length;
            return OrderedItem(
              name,
              marks: <Widget>[if (base != null) RowFact('Builds on $base'), if (set > 0) RowFact('Set $set')],
              body: () => WorkProperties(depth: 1, children: <Widget>[
                _base(path, name, base),
                ..._values(tidy, childPath(childPath(path, name), 'values'), kind, label: 'Values of $name', depth: 1),
              ]),
            );
          },
        ),
      ],
      of: kind,
      depth: 0,
      startsOpen: true,
      summary: () => switch (asMap(file.at(path)).length) { 0 => 'None', final int count => '$count' },
    );
  }

  void _rename(String path, String name, String to) {
    final JsonMap renamed = renameKey(asMap(file.latest.at(path)), name, to);
    file.latest.edit(
      path,
      <String, Object?>{
        for (final MapEntry<String, Object?> each in renamed.entries) each.key: asMap(each.value)['extends'] == name ? <String, Object?>{...asMap(each.value), 'extends': to} : each.value,
      },
      step: 'rename preset',
    );
  }

  Widget _base(String path, String name, String? base) {
    final JsonMap named = asMap(file.at(path));
    final String place = childPath(childPath(path, name), 'extends');
    return SettingRow(
      file,
      place,
      warning: base == null ? null : (!named.containsKey(base) ? 'There is no preset "$base"' : (presetBuildsOn(named, base, name) ? 'It builds on itself' : null)),
      control: (String id) => PickField<String>(
        id: id,
        label: 'Builds on',
        placeholder: 'None',
        nothing: 'No other preset',
        value: base,
        shown: base,
        picks: () => <Pick<String>>[
          for (final String each in named.keys)
            if (each != name)
              if (presetBuildsOn(named, each, name)) Pick<String>(each, each, note: 'Builds on $name', disabled: true) else Pick<String>(each, each),
        ],
        onPicked: (String next) => file.latest.edit(place, next, step: 'change what a preset builds on'),
        // A preset keeps the key without a base as well.
        onCleared: base == null ? null : () => file.latest.edit(childPath(path, name), <String, Object?>{...asMap(file.latest.at(childPath(path, name))), 'extends': null}, step: 'change what a preset builds on'),
      ),
    );
  }

  static const Set<String> _playing = <String>{'mode', 'frameIntervalMs', 'show'};

  /// The settings of the file that the kind fills, or names and values for a
  /// kind that only Gloss has.
  List<Widget> _values(FileContext file, String path, String kind, {required String label, required int depth}) {
    String at(String key) => childPath(path, key);
    Widget typed([Set<String>? keys]) => SettingPart(
          places: <String>[path],
          inset: true,
          child: KeyValueRows(file, path, label: label, keys: keys, keeps: depth > 0, nothing: keys == null ? 'Nothing set' : null, profileOf: (String _) => FieldProfile.guiText),
        );
    if (kind == 'animations') {
      return <Widget>[
        ChoiceRow<String>(file, at('mode'), label: 'Order', standard: '', options: const <Pick<String>>[Pick<String>.unset(''), ...animationOrders]),
        NumberRow(file, at('frameIntervalMs'), label: 'Each frame', unit: 'ms', whole: true, min: 1, max: 60000, step: 50, placeholder: 'Not set'),
        GuiTextRow.condition(file, at('show'), label: 'Show when'),
        typed(<String>{for (final String key in asMap(file.at(path)).keys) if (!_playing.contains(key)) key}),
      ];
    }
    final SchemaView? schema = presetSchema(kind);
    if (schema == null) return <Widget>[typed()];
    final JsonMap node = presetFormNode(schema.root);
    final List<Widget> rows = SchemaForm.rows(
      file,
      path,
      view: schema,
      node: node,
      skip: <String>{'show', if (kind == 'inventories') 'mask'},
      depth: depth,
      profileOf: (String _, FieldSpec field) => field.kind == FieldKind.string ? FieldProfile.guiText : FieldProfile.none,
    );
    if (kind == 'inventories') {
      final int above = schema.fields(node, file.at(path)).takeWhile((FieldSpec field) => field.key != 'mask').where((FieldSpec field) => field.key != 'show').length;
      rows.insert(above.clamp(0, rows.length), _mask(file, at('mask')));
    }
    return <Widget>[...rows, GuiTextRow.condition(file, at('show'), label: 'Show when')];
  }

  /// The letters of a mask have to stand under each other.
  static Widget _mask(FileContext file, String place) => SettingRow(
        file,
        place,
        label: 'Mask',
        wide: true,
        control: (String id) => LinesField(
          id: id,
          label: 'Mask',
          code: true,
          lines: jsonStrings(file.at(place)),
          onChanged: (List<String> next) => file.edit(place, next.isEmpty ? null : next, step: 'change mask', coalesce: place),
        ),
      );
}

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/gui/gui_text.dart' show guiPlainText;
import '../../../logic/npc/npc_integrations.dart';
import '../../../logic/plural.dart';
import '../../../logic/suggest/person_names.dart';
import '../../../logic/words.dart' show inSentence;
import '../../../model/document_kind.dart';
import '../../../parts/form/choice_field.dart';
import '../../../parts/form/module_rows.dart';
import '../../../parts/form/number_field.dart';
import '../../../parts/form/on_off.dart';
import '../../../parts/form/schema_form.dart' show LinesField;
import '../../../parts/form/setting_group.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/form/value_rows.dart' show MutedLine;
import '../../../parts/pick/file_picker.dart';
import '../../../parts/pick/person_picker.dart';
import '../../../parts/pick/pick_field.dart';
import '../../../state/editor_store.dart';
import '../npc_values.dart';
import '../rich_text_field.dart';
import '../state_rows.dart';
import '../taken_line.dart';
import '../value_chips.dart';

const String mirrorModule = 'animus:mirror';
const String modelEngineModule = 'animus:modelengine';
const String mythicModule = 'mythic:mob';

const String _bar = r'$.bossBar', _viewers = r'$.viewers';

const Map<String, String> _barFlags = <String, String>{'darken_sky': 'Darkens the sky', 'play_boss_music': 'Plays boss music', 'create_fog': 'Makes fog'};

/// The bar at the top of the screen of players near it.
SettingGroup bossBarGroup(FileContext file, NpcValues values) => SettingGroup(
      file,
      label: 'Boss bar',
      paths: const <String>[_bar],
      also: values,
      summary: () {
        if (values.json['bossBar'] == null) return 'Not set';
        final String title = guiPlainText(asString(values.at(const <String>['bossBar', 'title'])) ?? '').trim();
        return title.isEmpty ? 'With its name' : title;
      },
      rows: () => _barRows(file, values),
    );

List<Widget> _barRows(FileContext file, NpcValues values) {
  final String? from = values.from('bossBar');
  final bool on = values.json['bossBar'] != null;
  return <Widget>[
    SettingRow(
      file,
      _bar,
      label: 'Shown',
      own: true,
      from: from,
      onSetHere: () => file.edit(_bar, deepCopy(values.shared(const <String>['bossBar'])), step: 'set boss bar here'),
      control: (String id) => OnOff(id: id, label: 'Boss bar shown', value: on, onChanged: from != null ? null : (bool next) => next ? file.edit(_bar, const <String, Object?>{}, step: 'add boss bar') : file.remove(_bar, step: 'remove boss bar', toast: asMap(file.at(_bar)).isEmpty ? null : 'Boss bar removed')),
    ),
    if (on && from == null) ...<Widget>[
      SettingRow(
        file,
        '$_bar.title',
        control: (String id) => RichTextField(id: id, label: 'Title', value: asString(file.at('$_bar.title')) ?? '', placeholder: 'Default', onChanged: (String text) => file.edit('$_bar.title', text.isEmpty ? null : text, step: 'change title', coalesce: '$_bar.title')),
      ),
      PresetRow(file, '$_bar.color', values, at: const <String>['bossBar', 'color'], standard: 'purple', options: _named(const <String>['pink', 'blue', 'red', 'green', 'yellow', 'purple', 'white'])),
      PresetRow(file, '$_bar.style', values, at: const <String>['bossBar', 'style'], standard: 'solid', options: const <Pick<String>>[
        Pick<String>('solid', 'Solid'),
        Pick<String>('segmented_6', '6 parts'),
        Pick<String>('segmented_10', '10 parts'),
        Pick<String>('segmented_12', '12 parts'),
        Pick<String>('segmented_20', '20 parts'),
      ]),
      _FillRow(file),
      NumberRow(file, '$_bar.range', min: 1, max: 256, standard: 64, unit: 'blocks'),
      _FlagsRow(file),
      TextRow(file, '$_bar.permission', code: true, placeholder: 'Everyone'),
      ...TakenLine.of(values, _bar, const <String>['bossBar'], without: const <String>{'color', 'style'}),
    ],
  ];
}

List<Pick<String>> _named(List<String> values) => <Pick<String>>[for (final String each in values) Pick<String>(each, humanizeKey(each))];

/// How full the bar is: always full, as full as its health, or a share.
class _FillRow extends StatelessWidget implements SettingPlace {
  const _FillRow(this.file);

  final FileContext file;

  static const String _path = '$_bar.progress';
  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, columnGap: Length.px(8), rowGap: Length.px(4));

  @override
  Iterable<String> get places => const <String>[_path];

  @override
  Widget build(BuildContext context) {
    final Object? value = file.at(_path);
    return SettingRow(
      file,
      _path,
      control: (String id) => StyledBox(styles: const <BoxStyle>[
        _line
      ], children: <Widget>[
        ChoiceField<String>(
          id: id,
          label: 'Fill',
          value: value == null ? 'full' : (value is num ? 'share' : 'health'),
          options: const <Pick<String>>[Pick<String>('full', 'Full'), Pick<String>('health', 'Its health'), Pick<String>('share', 'A share')],
          onChanged: (String next) => file.edit(_path, switch (next) { 'health' => 'health', 'share' => value is num ? value : 0.5, _ => null }, step: 'change fill'),
        ),
        if (value is num) NumberField(label: 'Share', value: (value * 100).toDouble(), min: 0, max: 100, step: 5, unit: '%', required: true, width: 110, onChanged: (double? next) => file.edit(_path, jsonNumber((next ?? 100) / 100), step: 'change fill', coalesce: _path)),
      ]),
    );
  }
}

class _FlagsRow extends StatelessWidget implements SettingPlace {
  const _FlagsRow(this.file);

  final FileContext file;

  static const String _path = '$_bar.flags';
  static const BoxStyle _checks = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, columnGap: Length.px(16), rowGap: Length.px(4), minHeight: Length.px(28));

  @override
  Iterable<String> get places => const <String>[_path];

  @override
  Widget build(BuildContext context) => SettingRow(
        file,
        _path,
        named: false,
        control: (String _) => StyledBox(semantics: const BoxSemantics(role: BoxRole.group, label: 'Effects of the bar'), styles: const <BoxStyle>[
          _checks
        ], children: <Widget>[
          for (final MapEntry<String, String> flag in _barFlags.entries)
            Checkbox(
              label: flag.value,
              size: ComponentSize.sm,
              value: jsonStrings(file.at(_path)).contains(flag.key),
              onChanged: (bool on) {
                final List<String> next = <String>[
                  for (final String each in _barFlags.keys)
                    if (each == flag.key ? on : jsonStrings(file.latest.at(_path)).contains(each)) each,
                ];
                file.edit(_path, next.isEmpty ? null : next, step: 'change effects of the bar');
              },
            ),
        ]),
      );
}

/// Which players are sent the body at all, and what each one sees of it.
SettingGroup viewersGroup(FileContext file, NpcValues values) => SettingGroup(
      file,
      label: 'Who sees it',
      paths: <String>[_viewers, modulePath(mirrorModule)],
      also: values,
      summary: () {
        final JsonMap viewers = asMap(values.json['viewers']);
        final int named = asList(viewers['players']).length + asList(viewers['groups']).length + asList(viewers['permissions']).length;
        final bool mirrors = asMap(values.json['modules'])[mirrorModule] != null;
        if (values.isGroup && viewers.isEmpty && !mirrors) return 'Not set';
        return <String>[
          if (viewers['mode'] == 'allow') 'Only ${countOf(named, 'entry', plural: 'entries')}' else if (named > 0) 'All but ${countOf(named, 'entry', plural: 'entries')}' else 'Everyone',
          if (mirrors) 'mirrors the viewer',
        ].join(', ');
      },
      rows: () => _viewerRows(file, values),
    );

List<Widget> _viewerRows(FileContext whole, NpcValues values) {
  final FileContext file = whole.tidy(_viewers);
  return <Widget>[
    PresetRow(
      file,
      '$_viewers.mode',
      values,
      at: const <String>['viewers', 'mode'],
      standard: 'deny',
      // A group has a third choice, too long to stand beside these two.
      beside: values.isGroup ? false : null,
      options: const <Pick<String>>[Pick<String>('deny', 'All but the named'), Pick<String>('allow', 'Only the named')],
    ),
    _PlayersRow(file),
    _ListRow(file, '$_viewers.groups'),
    _ListRow(file, '$_viewers.permissions'),
    NumberRow(file, '$_viewers.range', min: 1, max: 512, unit: 'blocks', placeholder: 'Any'),
    ...TakenLine.of(values, _viewers, const <String>['viewers'], without: const <String>{'mode'}),
    ModuleRows(whole, mirrorModule, label: 'Mirrors the viewer', from: values.moduleFrom(mirrorModule), inherited: values.moduleInherited(mirrorModule)),
  ];
}

class _PlayersRow extends StatelessWidget implements SettingPlace {
  const _PlayersRow(this.file);

  final FileContext file;

  static const String _path = '$_viewers.players';

  @override
  Iterable<String> get places => const <String>[_path];

  @override
  Widget build(BuildContext context) {
    final List<String> players = jsonStrings(file.at(_path));
    final Map<String, String> names = personNames(file.editor.names.sources, PersonKind.player);
    void put(List<String> next, String step) => file.edit(_path, next.isEmpty ? null : next, step: step);
    return SettingRow(
      file,
      _path,
      named: false,
      wide: true,
      control: (String id) => ValueChips(
        label: 'Players',
        chips: <ValueChip>[
          for (final String player in players)
            ValueChip(names[player] ?? unknownPersonLabel(PersonKind.player, player, advanced: true), note: player, onRemove: () => put(<String>[...jsonStrings(file.latest.at(_path))]..remove(player), 'remove player')),
        ],
        add: players.length >= 256
            ? null
            : PersonPicker(
                id: id,
                kind: PersonKind.player,
                value: null,
                label: 'Add player',
                adds: true,
                exclude: players.toSet(),
                onChanged: (String? uuid) {
                  if (uuid != null) put(<String>[...jsonStrings(file.latest.at(_path)), uuid], 'add player');
                },
              ),
      ),
    );
  }
}

/// Names of groups or permissions, one a line.
class _ListRow extends StatelessWidget implements SettingPlace {
  const _ListRow(this.file, this.path);

  final FileContext file;
  final String path;

  @override
  Iterable<String> get places => <String>[path];

  @override
  Widget build(BuildContext context) => SettingRow(
        file,
        path,
        wide: true,
        control: (String id) => LinesField(id: id, label: file.entry(path)?.label ?? path, code: true, lines: jsonStrings(file.at(path)), onChanged: (List<String> next) => file.edit(path, next.isEmpty ? null : next, step: 'change ${inSentence(file.entry(path)?.label ?? 'names')}', coalesce: path)),
      );
}

/// A model of the workspace in place of the body.
SettingGroup rigGroup(FileContext file, NpcValues values) => SettingGroup(
      file,
      label: 'Rig',
      paths: const <String>[r'$.rig'],
      also: (values, file.store.libraryRevisionOf(DocumentKind.rig)),
      summary: () => switch (asString(values.at(const <String>['rig', 'id']))) {
        null => 'No rig',
        final String id => file.editor.actions.nameOf(DocumentKind.rig, id),
      },
      rows: () => <Widget>[
        FileRow(
          file.tidy(r'$.rig'),
          r'$.rig.id',
          kind: DocumentKind.rig,
          placeholder: 'None',
          from: values.from('rig.id'),
          inherited: values.inherited('rig.id'),
        ),
      ],
    );

/// Settings that only count beside another plugin of the server.
SettingGroup pluginGroup(FileContext file, NpcValues values) {
  final List<String> modules = <String>[
    for (final String module in const <String>[modelEngineModule, mythicModule])
      if (offersModule(module, file.plugins) || asMap(values.json['modules'])[module] != null) module,
  ];
  final bool disguise = offersField('disguise', file.plugins) || values.json['disguise'] != null;
  return SettingGroup(
    file,
    label: 'Other plugins',
    paths: <String>[r'$.disguise', modulePath(modelEngineModule), modulePath(mythicModule)],
    also: (values, file.plugins.join(' ')),
    summary: () => <String>[
      if (values.json['disguise'] != null) 'Disguise',
      if (asMap(values.json['modules'])[modelEngineModule] != null) 'Model Engine',
      if (asMap(values.json['modules'])[mythicModule] != null) 'MythicMobs',
    ].join(', ').ifEmpty('None'),
    rows: () => <Widget>[
      if (!disguise && modules.isEmpty) const StyledBox(styles: <BoxStyle>[_words], children: <Widget>[MutedLine('Needs LibsDisguises, Model Engine or MythicMobs on the server')]),
      if (disguise) TextRow(file, r'$.disguise', code: true, from: values.from('disguise'), inherited: values.inherited('disguise')),
      for (final String module in modules) ModuleRows(file, module, from: values.moduleFrom(module), inherited: values.moduleInherited(module)),
    ],
  );
}

const BoxStyle _words = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset), vertical: Length.px(4)));

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

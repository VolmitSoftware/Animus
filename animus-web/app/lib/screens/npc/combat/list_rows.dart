import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../../frame/editor_scope.dart';
import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/inspect/named_ids.dart' show idName;
import '../../../logic/minecraft_ids.dart';
import '../../../logic/npc/combat_settings.dart';
import '../../../logic/npc/npc_appearance.dart' show bodyLabel;
import '../../../logic/npc/npc_ids.dart';
import '../../../logic/suggest/completion_sources.dart' show RegistryKind;
import '../../../logic/suggest/person_names.dart';
import '../../../model/animus_document.dart';
import '../../../model/document_kind.dart';
import '../../../parts/form/schema_form.dart' show LinesField;
import '../../../parts/form/setting_row.dart';
import '../../../parts/pick/pick_field.dart';
import '../value_chips.dart';
import 'combat_form.dart';

/// The texts of a list, or null while something else stands there.
List<String>? textsOf(Object? value) => value == null
    ? const <String>[]
    : value is List<Object?> && value.every((Object? each) => each is String)
        ? <String>[for (final Object? each in value) each! as String]
        : null;

/// What the entries of a rule name.
enum NameKind { mob, player, npc, squad, effect, team }

/// A list of names, each with a way to take it out, and a picker for more.
class NamesRow extends StatelessWidget implements SettingPlace {
  const NamesRow(this.form, this.place, this.kind, {this.named, super.key});

  final ModuleForm form;
  final String place;
  final NameKind kind;
  final String? named;

  FileContext get _file => form.file;

  @override
  Iterable<String> get places => <String>[form.at(place)];

  static const Map<NameKind, String> _nouns = <NameKind, String>{
    NameKind.mob: 'mob type',
    NameKind.player: 'player',
    NameKind.npc: 'NPC',
    NameKind.squad: 'squad',
    NameKind.effect: 'effect',
    NameKind.team: 'team',
  };

  List<String> get _latest => textsOf(form.readLatest(place)) ?? const <String>[];

  void _add(String text) {
    final List<String> now = _latest;
    if (!now.contains(text)) form.write(place, <Object?>[...now, text], 'add ${_nouns[kind]} ${_name(text)}');
  }

  void _remove(String text) {
    final List<Object?> next = <Object?>[..._latest]..remove(text);
    form.write(place, next.isEmpty ? null : next, 'remove ${_nouns[kind]} ${_name(text)}');
  }

  String _name(String text) => switch (kind) {
        NameKind.mob => bodyLabel(text),
        NameKind.effect => idName(text),
        NameKind.player => personNames(_file.editor.names.sources, PersonKind.player)[text] ?? text,
        NameKind.npc => switch (NpcIds.of(_file.store).fileOf(text)) { final String npc => _file.editor.actions.nameOf(DocumentKind.npc, npc), null => text },
        _ => text,
      };

  List<Pick<String>> _picks(Set<String> set) {
    final Editor editor = _file.editor;
    Pick<String> id(String id, String name, [String? group]) => Pick<String>(id, name, group: group, detail: id, words: <String>[id]);
    final List<Pick<String>> all = switch (kind) {
      NameKind.mob => <Pick<String>>[
          for (final String type in combatCommonEntityTypes) id(type, bodyLabel(type), 'Common'),
          for (final String type in editor.names.sources.registry(RegistryKind.entity))
            if (!combatCommonEntityTypes.contains(type)) id(type, bodyLabel(type), 'All'),
        ],
      NameKind.effect => <Pick<String>>[for (final String effect in editor.names.sources.registry(RegistryKind.effect)) id(effect, idName(effect))],
      NameKind.player => <Pick<String>>[for (final String name in personNames(editor.names.sources, PersonKind.player).values) Pick<String>(name, name)],
      NameKind.npc => <Pick<String>>[
          for (final String npc in NpcIds.of(_file.store).ids)
            if (NpcIds.of(_file.store).fileOf(npc) case final String npcFile when npcFile != _file.id) id(npc, _name(npc)),
        ],
      NameKind.squad => <Pick<String>>[for (final String squad in squadsOf(editor.store.workspace?.documents ?? const <AnimusDocument>[])) Pick<String>(squad, squad)],
      NameKind.team => const <Pick<String>>[],
    };
    return <Pick<String>>[for (final Pick<String> each in all) if (!set.contains(each.value)) each];
  }

  static final RegExp _id = RegExp(r'^([a-z0-9_.-]+:)?[a-z0-9_./-]+$');

  String? _typed(String text) {
    final String entry = text.trim();
    if (entry.isEmpty || entry.length > 256) return null;
    return switch (kind) {
      NameKind.mob || NameKind.effect => _id.hasMatch(entry) ? withNamespace(entry) : null,
      _ => entry,
    };
  }

  @override
  Widget build(BuildContext context) {
    final List<String>? set = textsOf(form.read(place));
    if (set == null) return form.kept(place, named: named);
    final String noun = _nouns[kind]!, label = form.words(place, named: named).label;
    return SettingRow(
      _file,
      form.at(place),
      label: label,
      tip: form.tip(place, named: named),
      named: false,
      control: (String id) => ValueChips(
        label: label,
        chips: <ValueChip>[
          for (final String text in set)
            ValueChip(
              _name(text),
              note: _name(text) == text ? null : text,
              onOpen: kind == NameKind.npc && NpcIds.of(_file.store).fileOf(text) != null ? () => _file.open(DocumentKind.npc, NpcIds.of(_file.store).fileOf(text)!) : null,
              onRemove: () => _remove(text),
            ),
        ],
        add: kind == NameKind.team
            ? _TeamAdd(onAdded: _add)
            : PickField<String>(id: id, label: 'Add $noun', adds: true, nothing: 'Type a name to add', picks: () => _picks(set.toSet()), typed: _typed, free: kind == NameKind.squad, onPicked: _add),
      ),
    );
  }
}

final Expando<List<String>> _squads = Expando<List<String>>('squads');

/// Every squad that an NPC of [documents] is in or names, by its name.
List<String> squadsOf(List<AnimusDocument> documents) => _squads[documents] ??= <String>{
      for (final AnimusDocument document in documents)
        if (document.kind == DocumentKind.npc || document.kind == DocumentKind.group)
          if (asMap(asMap(asMap(document.kind == DocumentKind.npc ? document.json : asMap(document.json)['values'])['modules'])[combatModule]) case final JsonMap combat) ...<String>[
            ?asString(asMap(combat['squad'])['name']),
            for (final String rules in combatRuleSections) ...?textsOf(asMap(combat[rules])['squads']),
          ],
    }.where((String each) => each.isNotEmpty).toList()
      ..sort();

/// A town, nation, faction or scoreboard team: which of them, and its name.
class _TeamAdd extends StatefulWidget {
  const _TeamAdd({required this.onAdded});

  final ValueChanged<String> onAdded;

  @override
  State<_TeamAdd> createState() => _TeamAddState();
}

class _TeamAddState extends State<_TeamAdd> {
  static const Map<String, String> _kinds = <String, String>{
    'towny': 'Town',
    'nation': 'Nation',
    'nationenemies': 'Enemies of nation',
    'nationallies': 'Allies of nation',
    'factions': 'Faction',
    'factionsenemy': 'Enemies of faction',
    'factionsally': 'Allies of faction',
    'sbteam': 'Scoreboard team',
  };

  static final RegExp _allowed = RegExp(r'^[^\s:]{1,64}$');

  String _kind = combatTeamKinds.first, _name = '';

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, columnGap: Length.px(6), rowGap: Length.px(6), minWidth: Length.zero);
  static const BoxStyle _select = BoxStyle(width: Length.px(150)), _text = BoxStyle(width: Length.px(130));

  void _add() {
    widget.onAdded('$_kind:$_name');
    setState(() => _name = '');
  }

  @override
  Widget build(BuildContext context) {
    final bool ready = _allowed.hasMatch(_name);
    return StyledBox(styles: const <BoxStyle>[
      _line
    ], onKey: (KeyPress press) {
      if (press.key != BoxKey.enter || !ready) return false;
      _add();
      return true;
    }, children: <Widget>[
      StyledBox(styles: const <BoxStyle>[
        _select
      ], children: <Widget>[
        ArcaneSelect(
          ariaLabel: 'Kind of team',
          fullWidth: true,
          value: _kind,
          options: <ArcaneSelectOption>[for (final String each in combatTeamKinds) ArcaneSelectOption(value: each, label: _kinds[each]!)],
          onChanged: (String next) => setState(() => _kind = next),
        ),
      ]),
      StyledBox(styles: const <BoxStyle>[_text], children: <Widget>[WorkText(label: 'Name of the team', value: _name, placeholder: 'Riverton', onChanged: (String next) => setState(() => _name = next.trim()))]),
      Button(label: 'Add team', icon: ArcaneIcon.plus(size: IconSize.sm), variant: ButtonVariant.outline, size: ButtonSize.sm, disabled: !ready, onPressed: _add),
    ]);
  }
}

/// A list of texts that nobody can offer, one a line.
class TextsRow extends StatelessWidget implements SettingPlace {
  const TextsRow(this.form, this.place, {this.named, this.code = false, super.key});

  final ModuleForm form;
  final String place;
  final String? named;
  final bool code;

  @override
  Iterable<String> get places => <String>[form.at(place)];

  @override
  Widget build(BuildContext context) {
    final List<String>? set = textsOf(form.read(place));
    if (set == null) return form.kept(place, named: named);
    final String label = form.words(place, named: named).label;
    return SettingRow(
      form.file,
      form.at(place),
      label: label,
      tip: form.tip(place, named: named),
      control: (String id) => LinesField(id: id, label: label, lines: set, code: code, placeholder: 'One a line', onChanged: (List<String> next) => form.write(place, next.isEmpty ? null : next, changeStep(label), coalesce: form.at(place))),
    );
  }
}

/// Which of a few kinds a list has, as checks side by side.
class ChecksRow extends StatelessWidget implements SettingPlace {
  const ChecksRow(this.form, this.place, {required this.options, this.label, this.tip, this.unset = const <String>{}, this.named, this.onChanged, super.key});

  final ModuleForm form;
  final String place;
  final Map<String, String> options;
  final String? label, tip;

  /// What counts while the file has no list.
  final Set<String> unset;
  final String? named;

  /// Writes the kinds in another way than as the list at [place].
  final ValueChanged<Set<String>>? onChanged;

  @override
  Iterable<String> get places => <String>[form.at(place)];

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, columnGap: Length.px(14), rowGap: Length.px(2), minHeight: Length.px(28), minWidth: Length.zero);

  Set<String> _on(Object? value) => value == null ? unset : (textsOf(value) ?? const <String>[]).toSet();

  void _put(String option, bool on) {
    final Set<String> now = _on(form.readLatest(place));
    final Set<String> next = on ? <String>{...now, option} : now.difference(<String>{option});
    if (onChanged != null) {
      onChanged!(next.intersection(options.keys.toSet()));
      return;
    }
    // Those that no check stands for stay where they are.
    final List<String> list = <String>[for (final String each in options.keys) if (next.contains(each)) each, for (final String each in next) if (!options.containsKey(each)) each];
    form.write(place, list.isEmpty ? null : list, changeStep(label ?? form.words(place, named: named).label));
  }

  @override
  Widget build(BuildContext context) {
    final Object? value = form.read(place);
    if (textsOf(value) == null) return form.kept(place, named: named);
    final Set<String> on = _on(value);
    final String name = label ?? form.words(place, named: named).label;
    return SettingRow(
      form.file,
      form.at(place),
      label: name,
      tip: tip ?? form.tip(place, named: named),
      named: false,
      control: (String id) => StyledBox(semantics: BoxSemantics(role: BoxRole.group, label: name), styles: const <BoxStyle>[
        _line
      ], children: <Widget>[
        for (final MapEntry<String, String> each in options.entries) Checkbox(label: each.value, value: on.contains(each.key), size: ComponentSize.sm, onChanged: (bool next) => _put(each.key, next)),
      ]),
    );
  }
}

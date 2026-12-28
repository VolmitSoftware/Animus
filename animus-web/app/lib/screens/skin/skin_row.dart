import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart';
import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_text.dart' show guiPlainText;
import '../../logic/npc/default_skins.dart';
import '../../logic/npc/skin_edits.dart';
import '../../logic/plural.dart';
import '../../logic/page/setting_index.dart';
import '../../logic/words.dart' show inSentence;
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/face.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/module_rows.dart' show modulePath;
import '../../parts/form/on_off.dart';
import '../../parts/form/setting_group.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/pick/pick_field.dart';
import '../../state/editor_store.dart';
import '../../state/library.dart';
import '../../state/skin_signing.dart';
import '../npc/npc_values.dart';
import '../npc/state_rows.dart';
import 'skin_chooser.dart';
import 'skin_work.dart';

const String skinModuleKey = 'animus:skin';
final String skinModulePath = modulePath(skinModuleKey);

/// The parts of the outer layer that a body can hide, by their field.
const Map<String, String> skinLayers = <String, String>{
  'hat': 'Hat',
  'jacket': 'Jacket',
  'leftSleeve': 'Left sleeve',
  'rightSleeve': 'Right sleeve',
  'leftPants': 'Left trouser leg',
  'rightPants': 'Right trouser leg',
  'cape': 'Cape',
};

/// The settings of [SkinRow] and [SkinOptions] on the tab [tab].
List<SettingEntry> skinSettings({required String tab, required String group}) => <SettingEntry>[
      SettingEntry(r'$.skin', 'Skin', tab: tab, group: group, words: const <String>['texture', 'player', 'clothes', 'face'], docs: Docs.npcSkins),
      SettingEntry(_armsPath, 'Arms', tab: tab, group: skinOptionsGroup, words: const <String>['slim', 'classic', 'alex', 'steve', 'model'], docs: Docs.npcSkins),
      SettingEntry(r'$.player', 'Skin layers', tab: tab, group: skinOptionsGroup, words: const <String>['hat', 'jacket', 'sleeve', 'trousers', 'cape', 'outer layer'], docs: Docs.npcSkins),
      SettingEntry(r'$.player.gameMode', 'Game mode', tab: tab, group: skinOptionsGroup, tip: 'Spectator shows only a see-through head.', words: const <String>['ghost', 'spectator'], docs: Docs.npcSkins),
      SettingEntry('$skinModulePath.refresh', 'Follow this player', tab: tab, group: skinOptionsGroup, tip: 'Wears the new skin of the player when they change it.', words: const <String>['refresh', 'update'], docs: Docs.npcSkins),
      SettingEntry('$skinModulePath.fromName', 'Skin from its name', tab: tab, group: skinOptionsGroup, tip: 'Without a skin it wears that of the Minecraft account with its name.', words: const <String>['account'], docs: Docs.npcSkins),
    ];

const String skinOptionsGroup = 'Skin options';

final RegExp _accountName = RegExp(r'^[A-Za-z0-9_]{1,16}$');

/// The account whose skin an NPC without one wears, or null.
String? skinAccountOf(JsonMap npc) {
  if (asMap(asMap(npc['modules'])[skinModuleKey])['fromName'] != true) return null;
  final String name = guiPlainText(asString(npc['name']) ?? '').trim();
  return _accountName.hasMatch(name) ? name : null;
}

/// What the body wears: its face and name, the way to another one and the
/// one to none.
class SkinRow extends StatefulWidget implements SettingPlace {
  const SkinRow(this.file, this.values, {super.key});

  final FileContext file;
  final NpcValues values;

  @override
  Iterable<String> get places => const <String>[r'$.skin'];

  @override
  State<SkinRow> createState() => _SkinRowState();
}

class _SkinRowState extends State<SkinRow> {
  bool _choosing = false, _signing = false;

  FileContext get _file => widget.file;
  SkinTarget get _target => SkinTarget(_file.kind, _file.id);

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(8), rowGap: Length.px(4), minWidth: Length.zero, minHeight: Length.px(28), on: <BoxOn>[
    // The name needs the width that a phone has beside the buttons.
    BoxOn(BoxWhen.atMost(WorkSize.narrow), BoxStyle(wrap: true)),
  ]);
  static const BoxStyle _skin = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(8), minWidth: Length.zero);
  static const BoxStyle _name = BoxStyle(whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true, minWidth: Length.zero, padding: Insets.only(right: Length.px(4)));

  /// Beside a name that is cut the button keeps its word on one line.
  static const BoxStyle _whole = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(4), shrink: 0);

  void _pick(String id) {
    if (!mounted) return;
    setState(() => _choosing = false);
    if (asString(_file.latest.at(r'$.skin')) == id) return;
    _file.edit(r'$.skin', id, step: 'choose a skin');
  }

  Future<void> _sign(AnimusDocument skin) async {
    final Editor editor = _file.editor;
    setState(() => _signing = true);
    try {
      await SkinWork(editor).sign(skin);
      editor.toasts.undoable('Skin signed');
    } on SkinLost {
      return;
    } on Object catch (failure) {
      editor.toasts.say(signFailureText(failure), tone: WorkTone.problem);
    } finally {
      if (mounted) setState(() => _signing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final String? own = asString(_file.at(r'$.skin')), from = widget.values.from('skin');
    final String? worn = own ?? asString(widget.values.inherited('skin'));
    return Watch<(LibraryEntry?, AnimusDocument?, bool)>(
      read: (Editor editor) => worn == null
          ? (null, null, false)
          : (editor.store.libraryEntry(DocumentKind.skin, worn), editor.store.document(DocumentKind.skin, worn), editor.session != null),
      also: (_file.key, _file.part(r'$'), widget.values, _file.problemsAt(r'$.skin').map((Diagnostic each) => each.message).join('\n'), _file.advanced, _file.phone, _choosing, _signing),
      builder: (BuildContext context, Editor editor, (LibraryEntry?, AnimusDocument?, bool) now) => _row(editor, own: own, from: own == null ? from : null, worn: worn, entry: now.$1, skin: now.$2),
    );
  }

  Widget _row(Editor editor, {required String? own, required String? from, required String? worn, required LibraryEntry? entry, required AnimusDocument? skin}) {
    final bool unsigned = skin != null && skinUnsigned(skin.json);
    final bool canSign = unsigned && SkinWork(editor).canSign(skin);
    final List<Widget> tools = <Widget>[
      if (canSign) Button.outline(label: 'Sign', loadingLabel: 'Signing', semanticLabel: 'Sign the skin', size: ButtonSize.sm, loading: _signing, onPressed: () => unawaited(_sign(skin))),
      if (entry != null && _file.advanced) IconButton(icon: ArcaneIcon.arrowUpRight(size: IconSize.sm), tooltip: 'Open ${entry.name}', size: ButtonSize.iconSm, onPressed: () => _file.open(DocumentKind.skin, entry.id)),
      if (own != null) IconButton(icon: ArcaneIcon.x(size: IconSize.sm), tooltip: 'Take the skin off', size: ButtonSize.iconSm, onPressed: () => _file.edit(r'$.skin', null, step: 'take the skin off')),
    ];
    return StyledBox(children: <Widget>[
      SettingRow(
        _file,
        r'$.skin',
        from: from,
        onSetHere: () => _file.edit(r'$.skin', worn, step: 'choose a skin'),
        warning: !unsigned
            ? own != null && !widget.values.reaches((String body) => body == playerBody)
                ? 'No member has a player body'
                : null
            : editor.session == null
                ? null
                : canSign
                    ? 'Not signed, so players see the default skin'
                    : 'Not signed, so players see the default skin. Choose the PNG again to sign it',
        note: unsigned && editor.session == null ? 'Signed once a server applies it' : null,
        // A phone has the buttons in the line under the name.
        tools: _file.phone ? const <Widget>[] : tools,
        control: (String id) => StyledBox(styles: const <BoxStyle>[
          _line
        ], children: <Widget>[
          StyledBox(styles: const <BoxStyle>[
            _skin
          ], children: <Widget>[
            if (worn != null) Face.skin(worn, texture: entry?.summary.texture) else Face(uuid: asString(widget.values.own['uuid'])),
            StyledBox.text(_named(worn, entry), tag: BoxTag.span, title: worn != null && _file.advanced ? worn : null, styles: const <BoxStyle>[_name]),
          ]),
          StyledBox(styles: const <BoxStyle>[
            _whole
          ], children: <Widget>[
            Button.outline(id: id, label: 'Change', semanticLabel: 'Change the skin', size: ButtonSize.sm, onPressed: () => setState(() => _choosing = true)),
            if (_file.phone) ...tools,
          ]),
        ]),
      ),
      if (_choosing)
        SkinDialog(
          worn: worn,
          slim: skin != null && (skinInfoOf(skin)?.slim ?? false),
          wearer: _target,
          onPicked: _pick,
          onClose: () => setState(() => _choosing = false),
        ),
    ]);
  }

  String _named(String? worn, LibraryEntry? entry) {
    if (worn != null) return entry?.name ?? (_file.advanced ? 'Not in this workspace, ${worn.length > 12 ? worn.substring(0, 12) : worn}' : 'A skin that is not in this workspace');
    if (_file.kind == DocumentKind.group) return 'Not set';
    final String? account = skinAccountOf(widget.values.json);
    return account == null ? 'Default: ${vanillaDefaultSkin(asString(widget.values.own['uuid'])).label}' : 'From its name: $account';
  }
}

/// Arms, layers and where the skin comes from, closed until somebody needs
/// them.
class SkinOptions extends StatelessWidget implements SettingPlace {
  const SkinOptions(this.file, this.values, {super.key});

  final FileContext file;
  final NpcValues values;

  @override
  Iterable<String> get places => <String>[_armsPath, r'$.player', skinModulePath];

  @override
  Widget build(BuildContext context) => Watch<(AnimusDocument?,)>(
        read: (Editor editor) => (
          switch (asString(file.at(r'$.skin'))) {
            null => null,
            final String id => editor.store.document(DocumentKind.skin, id),
          },
        ),
        also: (file.key, file.part(r'$'), values, file.advanced, file.found, file.phone, file.wanted),
        builder: (BuildContext context, Editor editor, (AnimusDocument?,) now) => _SkinOptions(file, values, now.$1),
      );
}

/// The arms are part of the skin and no value of the file, so their row
/// stands at a place of its own.
const String _armsPath = r'$.skin.model';

class _SkinOptions extends StatelessWidget {
  const _SkinOptions(this.file, this.values, this.skin);

  final FileContext file;
  final NpcValues values;

  /// The skin that the file itself names, once it is here.
  final AnimusDocument? skin;

  FileContext get _body => file.tidy(r'$.player');
  bool get _slim => skin != null && (skinInfoOf(skin!)?.slim ?? false);

  @override
  Widget build(BuildContext context) => SettingGroup(
        file,
        label: skinOptionsGroup,
        depth: 1,
        paths: <String>[r'$.player', skinModulePath],
        also: (file.part(r'$.skin'), skin, values),
        summary: _summary,
        rows: _rows,
      );

  String? _summary() {
    final JsonMap body = asMap(values.json['player']), module = asMap(asMap(values.json['modules'])[skinModuleKey]);
    final int hidden = skinLayers.keys.where((String each) => body[each] == 'hidden').length;
    final List<String> words = <String>[
      if (skin != null) _slim ? 'Slim arms' : 'Classic arms',
      if (hidden > 0) countOf(hidden, 'hidden layer'),
      if (asString(body['gameMode']) case final String mode when mode != 'survival') humanizeKey(mode),
      if (module['refresh'] == true) 'follows the player',
      if (module['fromName'] == true) 'from its name',
    ];
    return words.isEmpty ? null : words.join(', ');
  }

  List<Widget> _rows() {
    final JsonMap module = asMap(asMap(values.json['modules'])[skinModuleKey]);
    final bool follows = module['refresh'] == true, byName = module['fromName'] == true;
    final bool ofPlayer = asMap(skin?.json)['player'] is String;
    final String? block = skin == null ? null : skinEditBlock(skin!.json);
    return <Widget>[
      if (skin != null)
        SettingRow(
          file,
          _armsPath,
          label: 'Arms',
          note: block,
          control: (String id) => ChoiceField<bool>(
            id: id,
            label: 'Arms',
            value: _slim,
            disabled: block != null,
            options: const <Pick<bool>>[Pick<bool>(false, 'Classic'), Pick<bool>(true, 'Slim')],
            onChanged: (bool slim) => unawaited(_arms(slim)),
          ),
        ),
      if (values.isGroup)
        for (final MapEntry<String, String> layer in skinLayers.entries)
          PresetRow(
            _body,
            '\$.player.${layer.key}',
            values,
            at: <String>['player', layer.key],
            label: layer.value,
            standard: 'shown',
            options: const <Pick<String>>[Pick<String>('shown', 'Shown'), Pick<String>('hidden', 'Hidden')],
          )
      else
        _LayersRow(_body, values),
      PresetRow(
        _body,
        r'$.player.gameMode',
        values,
        at: const <String>['player', 'gameMode'],
        standard: 'survival',
        beside: false,
        options: const <Pick<String>>[Pick<String>('survival', 'Survival'), Pick<String>('creative', 'Creative'), Pick<String>('adventure', 'Adventure'), Pick<String>('spectator', 'Spectator')],
      ),
      if (module['refresh'] != null || ofPlayer || file.advanced) _ModuleSwitch(file, values, 'refresh', on: follows),
      if (module['fromName'] != null || values.json['skin'] == null || file.advanced) _ModuleSwitch(file, values, 'fromName', on: byName),
    ];
  }

  Future<void> _arms(bool slim) async {
    try {
      await SkinWork(file.editor).arms(skin!, slim: slim, only: SkinTarget(file.kind, file.id));
    } on SkinLost {
      return;
    }
  }
}

/// One of the switches of the module `animus:skin`, which leaves the file
/// with its last one.
class _ModuleSwitch extends StatelessWidget implements SettingPlace {
  const _ModuleSwitch(this.file, this.values, this.name, {required this.on});

  final FileContext file;
  final NpcValues values;
  final String name;
  final bool on;

  String get _path => '$skinModulePath.$name';

  @override
  Iterable<String> get places => <String>[_path];

  @override
  Widget build(BuildContext context) {
    final String? from = values.moduleFrom(skinModuleKey);
    final String label = file.entry(_path)?.label ?? name;
    if (values.isGroup) {
      return SettingRow(file, _path, control: (String id) => OnOffOrLeft(id: id, label: label, left: 'Not set', value: switch (file.at(_path)) { final bool own => own, _ => null }, onChanged: (bool? next) => _put(label, next)));
    }
    return SettingRow(
      file,
      _path,
      from: from,
      onSetHere: () => file.edit(skinModulePath, values.moduleInherited(skinModuleKey), step: changeStep(label)),
      control: (String id) => OnOff(id: id, label: label, value: on, onChanged: from != null ? null : (bool next) => _put(label, next || values.shared(<String>['modules', skinModuleKey, name]) == true ? next : null)),
    );
  }

  void _put(String label, bool? next) {
    final JsonMap module = <String, Object?>{...asMap(file.latest.at(skinModulePath))}
      ..remove('enabled')
      ..remove(name);
    if (next != null) module[name] = next;
    file.edit(skinModulePath, module.isEmpty ? null : module, step: changeStep(label));
  }
}

/// What of the outer layer shows, as a check for each part.
class _LayersRow extends StatelessWidget implements SettingPlace {
  const _LayersRow(this.file, this.values);

  final FileContext file;
  final NpcValues values;

  @override
  Iterable<String> get places => const <String>[r'$.player'];

  static const BoxStyle _checks = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, columnGap: Length.px(16), rowGap: Length.px(4), minHeight: Length.px(28));

  void _show(MapEntry<String, String> layer, bool shown) {
    final bool shared = values.shared(<String>['player', layer.key]) != 'hidden';
    file.edit('\$.player.${layer.key}', shown == shared ? null : (shown ? 'shown' : 'hidden'), step: '${shown ? 'show' : 'hide'} ${inSentence(layer.value)}');
  }

  @override
  Widget build(BuildContext context) {
    final Set<String> givers = <String>{for (final String key in skinLayers.keys) ?values.from('player.$key')};
    final JsonMap body = asMap(values.json['player']);
    return SettingRow(
      file,
      r'$.player',
      own: true,
      named: false,
      note: givers.isEmpty ? null : 'Some taken from ${namesLine(givers.toList())}',
      control: (String _) => StyledBox(
        semantics: const BoxSemantics(role: BoxRole.group, label: 'Skin layers'),
        styles: const <BoxStyle>[_checks],
        children: <Widget>[
          for (final MapEntry<String, String> layer in skinLayers.entries)
            Checkbox(label: layer.value, value: body[layer.key] != 'hidden', size: ComponentSize.sm, onChanged: (bool shown) => _show(layer, shown)),
        ],
      ),
    );
  }
}

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart';
import '../../frame/editor_scope.dart';
import '../../logic/gui/shop_entries.dart' show shopKinds;
import '../../logic/gui/shop_templates.dart';
import '../../logic/gui/shop_words.dart';
import '../../logic/npc/route_fields.dart' show routeModeLabels;
import '../../logic/offline/new_documents.dart';
import '../../logic/page/kind_words.dart';
import '../../logic/page/npc_list_rows.dart' show folderLabel;
import '../../logic/plural.dart';
import '../../logic/suggest/person_names.dart' show PersonKind;
import '../../logic/words.dart' show playbackWords;
import '../../model/document_kind.dart';
import '../../parts/face.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/number_field.dart';
import '../../parts/form/on_off.dart';
import '../../parts/form/vector_field.dart';
import '../../parts/pick/file_picker.dart';
import '../../parts/pick/name_picker.dart' show WorldPicker;
import '../../parts/pick/person_picker.dart';
import '../../parts/pick/pick_field.dart';
import '../npc/basics/body_row.dart' show bodyPicks;
import '../server/fact_row.dart';
import 'new_file_draft.dart';

/// The rows of the New dialog. They write into the draft, and [onChanged]
/// draws the dialog again.
final class NewFileFields {
  NewFileFields(this._editor, this._draft, {required this.fault, required this.onChanged, required this.onSubmitted, required this.onFirst, required this.name});

  final Editor _editor;
  final NewFileDraft _draft;

  /// What is wrong with the file, and the field that shows it.
  final NotMade? fault;
  final void Function(void Function() edit) onChanged;
  final VoidCallback onSubmitted;

  /// Makes another file first, and hands its id over.
  final void Function(DocumentKind kind, void Function(String id) take) onFirst;
  final CaretControl name;

  bool get _advanced => _editor.advanced;
  bool get _copies => _draft.copyOf != null;

  List<Widget> rows() => <Widget>[
        ..._fields(),
        if (_advanced && _draft.hasFolder) _folder(),
        if (_advanced && _draft.only == null) _text('Id', _draft.id, _draft.typeId, field: 'id', code: true, problem: _draft.typedId == null ? null : _draft.idProblem),
      ];

  // The kinds of rows.

  Widget _row(String label, Widget control, {String? id, String? field, String? tip, DocLink? docs, String? problem, List<Widget> tools = const <Widget>[], bool wide = false}) => WorkProperty(
        key: ValueKey<String>(label),
        label: label,
        controlId: id,
        tip: tip,
        tipHref: docs?.url,
        problem: field != null && fault?.field == field ? fault!.words : problem,
        tools: tools,
        wide: wide,
        control: control,
      );

  Widget _text(String label, String value, void Function(String next) write, {String field = 'name', String? placeholder, bool code = false, String? problem, String? tip}) {
    final String id = 'new-$field';
    // In Simple there is no field for the id, so its problem stands here.
    final bool takes = field == 'name' && fault?.field == 'id' && !_advanced;
    return _row(
      label,
      WorkText(
        id: id,
        value: value,
        placeholder: placeholder,
        code: code,
        control: field == 'name' ? name : null,
        autofocus: field == 'name',
        onChanged: (String next) => onChanged(() => write(next)),
        onSubmitted: (String _) => onSubmitted(),
      ),
      id: id,
      field: field,
      tip: tip,
      problem: takes ? fault!.words : problem,
    );
  }

  Widget _named(String label, {String? placeholder}) => _text(label, _draft.name, (String next) => _draft.name = next, placeholder: placeholder);

  Widget _choice<T extends Object>(String label, String id, T value, List<Pick<T>> options, void Function(T next) write, {String? tip, DocLink? docs}) => _row(
        label,
        ChoiceField<T>(id: id, label: label, value: value, options: options, beside: false, onChanged: (T next) => onChanged(() => write(next))),
        id: id,
        tip: tip,
        docs: docs,
      );

  Widget _folder() {
    final bool npc = _draft.kind == DocumentKind.npc;
    String shown(String folder) => npc ? folderLabel(folder) : folder;
    return _row(
      'Folder',
      PickField<String>(
        id: 'new-folder',
        label: 'Folder',
        value: _draft.folder,
        shown: shown(_draft.folder),
        picks: () => <Pick<String>>[for (final String each in _draft.folders) Pick<String>(each, shown(each), words: <String>[each])],
        free: true,
        typed: _draft.folderFrom,
        onPicked: (String next) => onChanged(() => _draft.moveTo(next)),
      ),
      id: 'new-folder',
      tip: npc
          ? "Where the NPC's file is kept. It changes nothing in game."
          : _draft.kind == DocumentKind.behavior
              ? 'Behaviors in one folder share their flags and quests.'
              : 'Where the file is kept.',
      docs: Docs.fileLayout,
    );
  }

  // The kinds of files.

  List<Widget> _fields() {
    if (_copies) return <Widget>[_named('Name')];
    return switch (_draft.kind) {
      DocumentKind.npc => <Widget>[
          _named('Name'),
          _row(
            'Body',
            PickField<String>(
              id: 'new-body',
              label: 'Body',
              value: _draft.body,
              shown: bodyPicks.firstWhere((Pick<String> each) => each.value == _draft.body).name,
              leading: Face(body: _draft.body, uuid: _draft.uuid),
              picks: () => bodyPicks,
              onPicked: (String next) => onChanged(() => _draft.body = next),
            ),
            id: 'new-body',
            tip: 'What the NPC looks like.',
            docs: Docs.npcAppearance,
          ),
        ],
      DocumentKind.behavior => _draft.conversation ? <Widget>[_named('Name'), _npc('Said by')] : _behavior(),
      DocumentKind.shop => _shop(),
      DocumentKind.quest => <Widget>[_named('Title', placeholder: 'New quest'), _npc('Giver')],
      DocumentKind.route => <Widget>[
          _named('Name'),
          _choice<String>('Travel', 'new-moves', _draft.moves, <Pick<String>>[for (final MapEntry<String, String> each in routeModeLabels.entries) Pick<String>(each.key, each.value)], (String next) => _draft.moves = next),
          _place('Start point', 'new-start', _draft.start, (List<double?> next) {
            _draft
              ..start = next
              ..startSet = true;
          }),
        ],
      DocumentKind.pack => <Widget>[
          _named('Name'),
          _text('Description', _draft.description, (String next) => _draft.description = next, field: 'description'),
        ],
      DocumentKind.group => <Widget>[_named('Name')],
      DocumentKind.inventory || DocumentKind.menu => <Widget>[_named('Title')],
      DocumentKind.hologram => <Widget>[_named('First line')],
      DocumentKind.textAnimation => <Widget>[
          _named('Name'),
          _row(
            'Frames',
            WorkText(id: 'new-frames', value: _draft.frames, maxLines: 6, onChanged: (String next) => onChanged(() => _draft.frames = next)),
            id: 'new-frames',
            tip: 'One frame in each line.',
          ),
          _row(
            'Each frame',
            NumberField(id: 'new-time', value: _draft.frameTime, min: 50, max: 600000, step: 50, whole: true, required: true, unit: 'ms', onChanged: (double? next) => onChanged(() => _draft.frameTime = next ?? 500)),
            id: 'new-time',
          ),
        ],
      DocumentKind.rig => <Widget>[
          _named('Name'),
          _choice<RigStarter>('Start from', 'new-start-from', _draft.rigStarter, <Pick<RigStarter>>[for (final RigStarter each in RigStarter.values) Pick<RigStarter>(each, each.label)], (RigStarter next) => _draft.rigStarter = next),
          _row('Show the NPC body', OnOff(id: 'new-shown', label: 'Show the NPC body', value: _draft.bodyShown, onChanged: (bool next) => onChanged(() => _draft.bodyShown = next)), id: 'new-shown'),
        ],
      DocumentKind.animation => _animation(),
      DocumentKind.presets => const <Widget>[],
      DocumentKind.serverBehaviors => <Widget>[
          if (!_draft.exists)
            _row('Starts with', Fact(_draft.serverBehaviors.isEmpty ? 'None' : countOf(_draft.serverBehaviors.length, 'server behavior'))),
        ],
      DocumentKind.skin || DocumentKind.recording => const <Widget>[],
    };
  }

  Widget _place(String label, String id, List<double?> value, void Function(List<double?> next) write, {bool whole = false, String? tip, DocLink? docs}) =>
      _row(label, VectorField(id: id, label: label, values: value, whole: whole, onChanged: (List<double?> next) => onChanged(() => write(next))), id: id, tip: tip, docs: docs, wide: _editor.phone);

  Widget _npc(String label) {
    final bool gives = label == 'Giver';
    return _row(
      label,
      FilePicker(
        id: 'new-npc',
        kind: DocumentKind.npc,
        label: label,
        value: gives ? _draft.giver : _draft.npc,
        placeholder: 'None',
        opens: false,
        makes: false,
        typed: false,
        onChanged: (String? next) => onChanged(() => gives ? _draft.giver = next : _draft.npc = next),
      ),
      id: 'new-npc',
      field: 'npc',
      tip: _draft.template == BehaviorTemplate.patrol && !gives ? 'The patrol walks around this NPC.' : null,
    );
  }

  List<Widget> _behavior() => <Widget>[
        _named('Name', placeholder: _draft.template.label),
        _choice<BehaviorTemplate>(
          'Start from',
          'new-start-from',
          _draft.template,
          <Pick<BehaviorTemplate>>[
            for (final BehaviorTemplate each in BehaviorTemplate.values)
              if (_advanced || !each.advancedOnly) Pick<BehaviorTemplate>(each, each.label),
          ],
          (BehaviorTemplate next) => _draft.template = next,
        ),
        if (_draft.template == BehaviorTemplate.shop) _first(DocumentKind.shop, 'Shop', _draft.shop, (String? next) => _draft.shop = next),
        if (_draft.template != BehaviorTemplate.server) _npc('Give to NPC'),
      ];

  /// A file that the new one needs, with the way to make it now.
  Widget _first(DocumentKind kind, String label, String? value, void Function(String? next) write) {
    final String field = kind.wireName;
    return _row(
      label,
      FilePicker(id: 'new-$field', kind: kind, label: label, value: value, required: true, opens: false, makes: false, typed: false, placeholder: 'Choose', onChanged: (String? next) => onChanged(() => write(next))),
      id: 'new-$field',
      field: field,
      tools: <Widget>[Button.outline(label: 'New $field', size: ButtonSize.sm, onPressed: () => onFirst(kind, write))],
    );
  }

  List<Widget> _shop() => <Widget>[
        _named('Title'),
        _choice<ShopTemplate>(
          'Start from',
          'new-start-from',
          _draft.shopTemplate,
          <Pick<ShopTemplate>>[for (final ShopTemplate each in ShopTemplate.values) Pick<ShopTemplate>(each, each.label, detail: each.needs)],
          (ShopTemplate next) => _draft.shopTemplate = next,
        ),
        if (_draft.shopTemplate == ShopTemplate.chest) ...<Widget>[
          _row(
            'Owner',
            PersonPicker(
              id: 'new-owner',
              kind: PersonKind.player,
              label: 'Owner',
              value: _draft.owner,
              knownName: _draft.owner != null && _draft.owner == _editor.session?.connection.token?.admin ? 'You' : null,
              required: true,
              onChanged: (String? next) => onChanged(() => _draft.owner = next),
            ),
            id: 'new-owner',
            field: 'owner',
            tip: 'Who owns the chest and runs the shop in game.',
            docs: Docs.playerShops,
          ),
          _choice<String>(
            'Kind',
            'new-shop-kind',
            _draft.shopKind,
            <Pick<String>>[for (final String each in shopKinds) Pick<String>(each, shopKindLabels[each] ?? each)],
            (String next) => _draft.shopKind = next,
            docs: Docs.playerShops,
            tip: 'What the shop does with its chest.',
          ),
          _row('World', WorldPicker(id: 'new-world', label: 'World', value: _draft.world, onChanged: (String? next) => onChanged(() => _draft.world = next ?? 'world')), id: 'new-world'),
          _place('Chest', 'new-chest', _draft.chest, (List<double?> next) => _draft.chest = next, whole: true, tip: 'Holds the stock and takes the earnings.', docs: Docs.chestShops),
        ],
      ];

  List<Widget> _animation() => <Widget>[
        _first(DocumentKind.rig, 'Rig', _draft.rig, (String? next) => _draft.rig = next),
        _named('Name', placeholder: _draft.motion == AnimationStarter.empty ? null : _draft.motion.label),
        _choice<AnimationStarter>(
          'Motion',
          'new-motion',
          _draft.motion,
          <Pick<AnimationStarter>>[for (final AnimationStarter each in AnimationStarter.values) Pick<AnimationStarter>(each, each.label)],
          (AnimationStarter next) => _draft.motion = next,
        ),
        _row(
          'Length',
          NumberField(id: 'new-length', value: _draft.length, min: 1, max: 1200, whole: true, required: true, unit: 'ticks', onChanged: (double? next) => onChanged(() => _draft.length = next ?? 20)),
          id: 'new-length',
          tip: '20 ticks are one second.',
        ),
        _choice<String>(
          'Loop',
          'new-loop',
          _draft.loop,
          <Pick<String>>[for (final MapEntry<String, String> each in playbackWords.entries) Pick<String>(each.key, each.value)],
          (String next) => _draft.loop = next,
        ),
      ];
}

/// "conversation", "trait group", "chest GUI".
String newFileNoun(DocumentKind kind, {required bool conversation}) => conversation ? 'conversation' : kindNoun(kind);

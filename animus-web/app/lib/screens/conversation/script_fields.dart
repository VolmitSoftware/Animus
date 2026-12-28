import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/conversation/conversation_edit.dart' show assignTriggerIds;
import '../../logic/conversation/conversation_model.dart';
import '../../logic/conversation/conversation_words.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/action_groups.dart' show actionGroup, actionGroupRank, actionKeywords;
import '../../logic/inspect/behavior_edit.dart' show changeCapability;
import '../../logic/inspect/behavior_words.dart' show soundName;
import '../../logic/inspect/completion_catalog.dart';
import '../../logic/suggest/field_profile.dart';
import '../../logic/suggest/field_profiles.dart';
import '../../logic/words.dart' show inSentence;
import '../../model/document_kind.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/form/time_row.dart';
import '../../parts/game_colors.dart';
import '../../parts/items/item_picker.dart';
import '../../parts/pick/file_picker.dart';
import '../../parts/pick/name_picker.dart';
import '../../parts/pick/pick_field.dart';
import '../../parts/text/expression_field.dart';
import '../../parts/text/guide_field.dart';
import '../../parts/text/guide_names.dart';
import '../behavior/capability_fields.dart';
import 'script_edits.dart';
import 'script_rows.dart' show partPicks;
import 'script_scope.dart';

/// The settings of a row, under it and in line with its text.
class ScriptSettings extends StatelessWidget {
  const ScriptSettings({required this.phone, required this.children, super.key});

  final bool phone;
  final List<Widget> children;

  static const BoxStyle _wide = BoxStyle(padding: Insets.only(left: Length.px(12), bottom: Length.px(6)));
  static const BoxStyle _tight = BoxStyle(padding: Insets.only(bottom: Length.px(6)));

  @override
  Widget build(BuildContext context) => StyledBox(styles: <BoxStyle>[phone ? _tight : _wide], children: <Widget>[WorkProperties(depth: 1, children: children)]);
}

const List<String> lineParts = <String>['delay', 'sound', 'animation'];

/// What is set on a line besides its text: "2 s, Chime".
String? lineNote(ConversationLine line) {
  final List<String> set = <String>[
    if (line.delayTicks case final int ticks when ticks > 0) ticks % 20 == 0 ? '${ticks ~/ 20} s' : '${(ticks / 20).toStringAsFixed(1)} s',
    if (line.sound case final String sound) soundName(sound),
    if (line.animation case final String animation) _lastPart(animation),
  ];
  return set.isEmpty ? null : set.join(', ');
}

String _lastPart(String id) => id.split(RegExp('[:/]')).last;

List<Widget> stepSettings(ScriptScope scope, StepAt at, ConversationStep step) => switch (step) {
      ConversationLine() => _lineSettings(scope, at, step),
      ConversationBranch() => _checkSettings(scope, at, step),
      ConversationAction() => _actSettings(scope, at, step),
      _ => const <Widget>[],
    };

List<Widget> _lineSettings(ScriptScope scope, StepAt at, ConversationLine line) {
  final FileContext file = scope.file;
  void put(String part, void Function(ConversationLine line) change, {bool typing = false}) => scope.edit('change the $part of a line', (Conversation c) {
        if (stepAt(c, at) case final ConversationLine line) change(line);
      }, coalesce: typing ? '$part ${at.key}' : null);
  return <Widget>[
    TimeRow(
      file,
      scope.linePath(at, 'delay'),
      label: 'Delay',
      tip: 'Ticks to wait before the line. 20 ticks are a second.',
      value: line.delayTicks,
      placeholder: 'None',
      onChanged: (int? ticks) => put('delay', (ConversationLine line) => line.delayTicks = ticks, typing: true),
    ),
    SettingRow(
      file,
      scope.linePath(at, 'sound'),
      label: 'Sound',
      tip: 'Played at the NPC for the player it talks to.',
      control: (String id) => SoundPicker(id: id, label: 'Sound', value: line.sound, onChanged: (String? next) => put('sound', (ConversationLine line) => line.sound = next)),
    ),
    SettingRow(
      file,
      scope.linePath(at, 'animation'),
      label: 'Animation',
      tip: 'A clip of the rig of the NPC, played while the line is said.',
      control: (String id) => file.advanced
          ? GuideField(
              id: id,
              label: 'Animation',
              value: line.animation ?? '',
              code: true,
              profile: idProfile(const ValueRef.document(DocumentKind.animation)),
              onChanged: (String next) => put('animation', (ConversationLine line) => line.animation = next.trim().isEmpty ? null : next.trim(), typing: true),
            )
          : FilePicker(id: id, kind: DocumentKind.animation, label: 'Animation', value: line.animation, placeholder: 'None', makes: false, opens: false, onChanged: (String? next) => put('animation', (ConversationLine line) => line.animation = next)),
    ),
  ];
}

/// The setting [key] of a check or an action at [path], a text.
Widget _name(ScriptScope scope, String path, String key, String label, {FieldProfile? profile, bool code = false}) {
  final FileContext file = scope.file;
  final String place = childPath('$path.arguments', key);
  return SettingRow(
    file,
    place,
    label: label,
    control: (String id) => GuideField(
      id: id,
      label: label,
      value: asString(file.at(place)) ?? '',
      code: code,
      profile: profile ?? FieldProfile.none,
      onChanged: (String next) => file.edit(place, next, step: changeStep(label), coalesce: place),
    ),
  );
}

const Map<String, String> _keptFor = <String, String>{'player': 'This player', 'npc': 'This NPC', 'global': 'Everyone'};

/// Who a flag or a quest stage is kept for.
Widget _scopeRow(ScriptScope scope, String path) {
  final FileContext file = scope.file;
  final String place = '$path.arguments.scope';
  final String value = asString(file.at(place)) ?? 'player';
  return SettingRow(
    file,
    place,
    label: 'Kept for',
    tip: 'The player who talks, the NPC, or everyone on the server.',
    named: false,
    control: (String id) => ChoiceField<String>(
      id: id,
      label: 'Kept for',
      value: value,
      options: <Pick<String>>[
        for (final MapEntry<String, String> each in _keptFor.entries) Pick<String>(each.key, each.value),
        if (!_keptFor.containsKey(value)) Pick<String>(value, value),
      ],
      onChanged: (String next) => file.edit(place, next == 'player' ? null : next, step: changeStep('Kept for')),
    ),
  );
}

List<Widget> _checkSettings(ScriptScope scope, StepAt at, ConversationBranch branch) {
  final FileContext file = scope.file;
  final String path = scope.nodes[at.key]!.main;
  final CheckKind kind = CheckKind.of(branch);
  return <Widget>[
    SettingRow(
      file,
      '$path.capability',
      label: 'Check',
      control: (String id) => ChoiceField<CheckKind>(
        id: id,
        label: 'Check',
        value: kind,
        options: <Pick<CheckKind>>[
          for (final CheckKind each in CheckKind.values)
            if (each == kind || each != CheckKind.other && (file.advanced || each != CheckKind.expression)) Pick<CheckKind>(each, each == CheckKind.other ? actionLabel(branch.capability ?? '', const <String, Object?>{}) : each.label),
        ],
        onChanged: (CheckKind next) {
          if (next == kind) return;
          scope.edit('check ${inSentence(next.label)}', (Conversation c) {
            if (stepAt(c, at) case final ConversationBranch branch) next.ask(branch);
          });
        },
      ),
    ),
    ...switch (kind) {
      CheckKind.flag => <Widget>[_name(scope, path, 'name', 'Flag', profile: argumentProfile(flagCheck, 'name'), code: file.advanced), _scopeRow(scope, path)],
      CheckKind.relationship => <Widget>[_name(scope, path, 'name', 'Flag', profile: argumentProfile(flagCheck, 'name'), code: file.advanced)],
      CheckKind.quest => <Widget>[
          _name(scope, path, 'name', 'Quest', profile: argumentProfile(questCheck, 'name'), code: file.advanced),
          ..._stageRows(scope, path, branch.arguments),
          _scopeRow(scope, path),
        ],
      CheckKind.permission => <Widget>[_name(scope, path, 'permission', 'Permission', code: file.advanced)],
      CheckKind.item => <Widget>[
          SettingRow(
            file,
            '$path.expression',
            label: 'Item',
            control: (String id) => ItemPicker(id: id, label: 'Item', value: heldItemOf(branch.expression ?? ''), required: true, onChanged: (String next) => file.edit('$path.expression', heldItemExpression(next), step: changeStep('Item'))),
          ),
        ],
      CheckKind.expression => <Widget>[
          SettingRow(
            file,
            '$path.expression',
            label: 'Expression',
            wide: file.phone,
            control: (String id) => GuideNames(
              behavior: scope.desk.namesIn(at.block, scope.steps),
              child: ExpressionField(
                id: id,
                label: 'Expression',
                value: branch.expression ?? '',
                placeholder: 'player.level >= 10',
                onChanged: (String next) => file.edit('$path.expression', next, step: changeStep('Expression'), coalesce: '$path.expression'),
              ),
            ),
          ),
        ],
      CheckKind.other => capabilityRows(scope.steps, path, asMap(file.at(path)), most: 4),
    },
  ];
}

const Map<String, String> _compares = <String, String>{'equals': 'Exactly', 'atLeast': 'At least', 'atMost': 'At most'};

List<Widget> _stageRows(ScriptScope scope, String path, JsonMap arguments) {
  final FileContext file = scope.file;
  final String compare = _compares.keys.firstWhere(arguments.containsKey, orElse: () => 'atLeast');
  return <Widget>[
    SettingRow(
      file,
      '$path.arguments',
      own: true,
      label: 'Stage is',
      named: false,
      control: (String id) => ChoiceField<String>(
        id: id,
        label: 'Stage is',
        value: compare,
        options: <Pick<String>>[for (final MapEntry<String, String> each in _compares.entries) Pick<String>(each.key, each.value)],
        onChanged: (String next) {
          final JsonMap now = asMap(file.latest.at('$path.arguments'));
          file.edit(
            '$path.arguments',
            <String, Object?>{for (final MapEntry<String, Object?> each in now.entries) if (!_compares.containsKey(each.key)) each.key: each.value, next: now[compare] ?? 1},
            step: changeStep('Stage'),
          );
        },
      ),
    ),
    NumberRow(file, '$path.arguments.$compare', label: 'Stage', whole: true, required: true),
  ];
}

/// The actions that every list has first. "Start quest" sets its first stage.
const List<(String, String)> _firstActions = <(String, String)>[
  (_startQuest, 'Start quest'),
  ('animus:set-flag', 'Set flag'),
  ('animus:give-item', 'Give item'),
  ('animus:take-item', 'Take item'),
  ('animus:command', 'Run command'),
  ('animus:open-shop', 'Open shop'),
  (playAnimationCapability, 'Play animation'),
  ('animus:teleport', 'Teleport'),
  (_setStage, 'Set quest stage'),
];
const String _startQuest = 'start-quest', _setStage = 'animus:set-quest-state';

List<Pick<String>> _actions(ScriptScope scope, String now) {
  bool first(String id) => _firstActions.any(((String, String) each) => each.$1 == id);
  return <Pick<String>>[
    for (final (String id, String name) in _firstActions) Pick<String>(id, name, words: <String>[...actionKeywords(id, '')], group: scope.file.advanced ? 'Often used' : null),
    if (scope.file.advanced)
      for (final CapabilitySpec each in <CapabilitySpec>[...scope.steps.catalog.capabilitiesFor('action')]..sort((CapabilitySpec a, CapabilitySpec b) => actionGroupRank(actionGroup(a.id)).compareTo(actionGroupRank(actionGroup(b.id)))))
        if (!first(each.id) && each.id != sayCapability && each.id != choicesCapability) Pick<String>(each.id, _actionName(scope, each.id), group: actionGroup(each.id), words: actionKeywords(each.id, each.description)),
    if (!scope.file.advanced && now.isNotEmpty && !first(now)) Pick<String>(now, _actionName(scope, now)),
  ];
}

String _actionName(ScriptScope scope, String id) {
  for (final (String each, String name) in _firstActions) {
    if (each == id) return name;
  }
  // The first list has the other way to start one, by its stage.
  if (id == 'animus:start-quest') return 'Start quest file';
  final CapabilitySpec? spec = scope.steps.catalog.capability(id);
  return spec == null ? id : capabilityChoiceLabel(spec);
}

List<Widget> _actSettings(ScriptScope scope, StepAt at, ConversationAction action) {
  final FileContext file = scope.file;
  final String path = scope.nodes[at.key]!.main;
  final String now = action.capability;
  return <Widget>[
    SettingRow(
      file,
      '$path.capability',
      label: 'Action',
      control: (String id) => PickField<String>(id: id, label: 'Action', value: now, shown: now.isEmpty ? null : _actionName(scope, now), placeholder: 'Pick an action', picks: () => _actions(scope.latest, now), onPicked: (String next) => _pickAction(scope, at, next)),
    ),
    if (now.isNotEmpty) ...capabilityRows(scope.steps, path, asMap(file.at(path)), most: 4),
  ];
}

void _pickAction(ScriptScope scope, StepAt at, String next) {
  final ScriptScope now = scope.latest;
  if (stepAt(now.conversation, at) case ConversationAction(:final String capability) when capability == next) return;
  if (foldedInto(now.conversation, at, next) case final String part) {
    // The line before it takes the sound or the animation, and chooses it.
    scope.edit('add ${part == 'sound' ? 'a sound' : 'an animation'} to a line', (Conversation c) {
      final StepList? list = listAt(c, at.block, at.listRoute);
      list?.steps.removeAt(at.index);
    });
    scope.showLinePart(at.sibling(at.index - 1), part);
    return;
  }
  String? asked;
  final String capability = next == _startQuest ? _setStage : next;
  scope.edit(
    'choose ${inSentence(_actionName(now, next))}',
    (Conversation c) {
      final ConversationStep? step = stepAt(c, at);
      if (step is! ConversationAction) return;
      final JsonMap made = changeCapability(<String, Object?>{'capability': step.capability, 'arguments': step.arguments}, capability, now.steps.catalog);
      step
        ..capability = capability
        ..arguments = <String, Object?>{...asMap(made['arguments']), if (next == _startQuest) 'value': 1};
      asked = step.arguments.entries.where((MapEntry<String, Object?> each) => each.value == '').firstOrNull?.key;
    },
    asks: (ScriptScope after) {
      final String path = after.nodes[at.key]!.main;
      return asked == null ? '$path.capability' : childPath('$path.arguments', asked!);
    },
    starts: at,
  );
}

/// The colors that the list has. Any other can be typed.
const Map<String, String> _colors = <String, String>{'green': 'Green', 'red': 'Red', 'gold': 'Gold', 'yellow': 'Yellow', 'aqua': 'Aqua', 'light_purple': 'Pink', 'white': 'White', 'gray': 'Gray'};

const Map<String, String> answerStyles = <String, String>{'bold': 'Bold', 'italic': 'Italic', 'underlined': 'Underlined', 'plain': 'Plain'};

List<Widget> answerSettings(ScriptScope scope, StepAt at, int index) {
  final FileContext file = scope.file;
  final String path = '${scope.optionsPath(at)}[$index]';
  final String? color = asString(file.at('$path.color')), style = asString(file.at('$path.style'));
  final String? next = switch (stepAt(scope.conversation, at)) {
    ConversationChoices(:final List<ConversationOption> options) when index < options.length => options[index].next,
    _ => null,
  };
  return <Widget>[
    SettingRow(
      file,
      '$path.color',
      label: 'Color',
      tip: 'Without one, answers like yes are green and answers like no are red.',
      control: (String id) => PickField<String>(
        id: id,
        label: 'Color',
        value: color,
        shown: color == null ? null : _colors[color] ?? color,
        leading: color == null ? null : _swatch(color),
        placeholder: 'Default',
        picks: () => <Pick<String>>[for (final MapEntry<String, String> each in _colors.entries) Pick<String>(each.key, each.value, leading: _swatch(each.key))],
        typed: (String text) => GameColors.of(text.trim().toLowerCase()) == null ? null : text.trim().toLowerCase(),
        onPicked: (String next) => file.edit('$path.color', next, step: changeStep('Color')),
        onCleared: () => file.edit('$path.color', null, step: changeStep('Color')),
      ),
    ),
    SettingRow(
      file,
      '$path.hover',
      label: 'Hover text',
      tip: 'Shown while the player points at the answer.',
      control: (String id) => GuideField(
        id: id,
        label: 'Hover text',
        value: asString(file.at('$path.hover')) ?? '',
        profile: FieldProfile.richText,
        onChanged: (String next) => file.edit('$path.hover', next.isEmpty ? null : next, step: changeStep('Hover text'), coalesce: '$path.hover'),
      ),
    ),
    SettingRow(
      file,
      '$path.style',
      label: 'Style',
      control: (String id) => ChoiceField<String>(
        id: id,
        label: 'Style',
        value: style ?? '',
        options: <Pick<String>>[
          const Pick<String>.unset('', 'Default'),
          for (final MapEntry<String, String> each in answerStyles.entries) Pick<String>(each.key, each.value),
          if (style != null && !answerStyles.containsKey(style)) Pick<String>(style, style),
        ],
        onChanged: (String next) => file.edit('$path.style', next.isEmpty ? null : next, step: changeStep('Style')),
      ),
    ),
    SettingRow(
      file,
      '$path.id',
      label: 'Leads to',
      control: (String id) => PickField<String>(
        id: id,
        label: 'Leads to',
        value: next,
        shown: next == null ? null : (scope.conversation.blocks.containsKey(next) ? partTitle(scope.conversation, next) : next),
        placeholder: 'None',
        picks: () => partPicks(scope.latest),
        onPicked: (String next) => _lead(scope, at, index, next),
        onCleared: () => _lead(scope, at, index, null),
      ),
    ),
  ];
}

void _lead(ScriptScope scope, StepAt at, int index, String? next) => scope.remove('change where an answer leads', 'Answer changed', (Conversation c) {
      if (stepAt(c, at) case ConversationChoices(:final List<ConversationOption> options) when index < options.length) {
        options[index].next = next;
        assignTriggerIds(c);
      }
    }, quiet: true);

/// The color of an answer beside its name.
Widget? _swatch(String color) => switch (GameColors.of(color)) {
      final Color ground => StyledBox(semantics: BoxSemantics.decoration, styles: <BoxStyle>[_square, BoxStyle(background: ground)]),
      null => null,
    };

const BoxStyle _square = BoxStyle(width: Length.px(14), height: Length.px(14), shrink: 0, corners: BoxCorners.all(Length.px(3)));

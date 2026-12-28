import '../../config/docs_links.dart';
import '../../logic/page/setting_index.dart';

const String _stage = 'stage';

/// A phone has the timeline on a page of its own. Elsewhere it stands under
/// the stage.
const String _timeline = 'timeline';

/// The rows of a rig: those of one bone, and those of the whole rig.
const List<SettingEntry> rigSettings = <SettingEntry>[
  SettingEntry(r'$.bones[*].id', 'Name', tab: _stage, group: 'Bone', words: <String>['rename']),
  SettingEntry(r'$.bones[*].parent', 'Parent', tab: _stage, group: 'Bone', tip: 'The bone this one moves with.', docs: Docs.rigs),
  SettingEntry(r'$.bones[*].pivot', 'Pivot', tab: _stage, group: 'Bone', tip: 'Where the bone turns, in blocks from the origin of the rig.', docs: Docs.rigs),
  SettingEntry(r'$.bones[*].rotation', 'Rotation', tab: _stage, group: 'Bone', tip: 'The turn of the rest pose in degrees. Animations turn from here.'),
  SettingEntry(r'$.bones[*].visual.type', 'Shows', tab: _stage, group: 'Visual', words: <String>['item', 'block', 'text']),
  SettingEntry(r'$.bones[*].visual.item.id', 'Item', tab: _stage, group: 'Visual'),
  SettingEntry(r'$.bones[*].visual.item.count', 'Count', tab: _stage, group: 'Visual'),
  SettingEntry(r'$.bones[*].visual.item.components', 'Components', tab: _stage, group: 'Visual', tip: 'As in a command, such as [custom_model_data={floats:[1]}].'),
  SettingEntry(r'$.bones[*].visual.itemDisplay', 'Held as', tab: _stage, group: 'Visual'),
  SettingEntry(r'$.bones[*].visual.block', 'Block', tab: _stage, group: 'Visual'),
  SettingEntry(r'$.bones[*].visual.text', 'Text', tab: _stage, group: 'Visual'),
  SettingEntry(r'$.bones[*].visual.billboard', 'Turns to the player', tab: _stage, group: 'Visual', words: <String>['billboard']),
  SettingEntry(r'$.bones[*].visual.background', 'Background', tab: _stage, group: 'Visual'),
  SettingEntry(r'$.bones[*].visual.lineWidth', 'Line width', tab: _stage, group: 'Visual'),
  SettingEntry(r'$.bones[*].visual.shadow', 'Text shadow', tab: _stage, group: 'Visual'),
  SettingEntry(r'$.bones[*].visual.translation', 'Offset', tab: _stage, group: 'Visual', tip: 'Moves what is drawn, and not the bone.'),
  SettingEntry(r'$.bones[*].visual.rotation', 'Turn', tab: _stage, group: 'Visual', tip: 'Turns what is drawn, and not the bone.'),
  SettingEntry(r'$.bones[*].visual.scale', 'Scale', tab: _stage, group: 'Visual'),
  SettingEntry(r'$.sockets', 'Sockets', tab: _stage, group: 'Sockets', words: <String>['equipment', 'hand', 'armor'], docs: Docs.rigs),
  SettingEntry(r'$.animations', 'Animation names', tab: _stage, group: 'Animation names', words: <String>['idle', 'walk'], docs: Docs.animations),
  SettingEntry(r'$.body', 'Body', tab: _stage, group: 'Rig', docs: Docs.rigs),
];

/// The rows of an animation.
const List<SettingEntry> animationSettings = <SettingEntry>[
  SettingEntry(r'$.durationTicks', 'Length', tab: _timeline, group: 'Timeline', words: <String>['duration']),
  SettingEntry(r'$.loop', 'Loop', tab: _timeline, group: 'Timeline', words: <String>['repeat', 'once', 'hold'], docs: Docs.animations),
  SettingEntry(r'$.tracks[*].blend', 'Blend', tab: _stage, group: 'Track', words: <String>['add', 'multiply'], docs: Docs.animations),
  SettingEntry(r'$.tracks[*].keyframes[*].tick', 'Tick', tab: _stage, group: 'Keyframe'),
  SettingEntry(r'$.tracks[*].keyframes[*].easing', 'Easing', tab: _stage, group: 'Keyframe', words: <String>['curve', 'bezier'], docs: Docs.animations),
  SettingEntry(r'$.tracks[*].keyframes[*].value', 'Value', tab: _stage, group: 'Keyframe'),
  SettingEntry(r'$.events[*].tick', 'Tick', tab: _stage, group: 'Event'),
  SettingEntry(r'$.events[*].capability', 'Plays', tab: _stage, group: 'Event', words: <String>['sound', 'particle'], docs: Docs.animationEvents),
  SettingEntry(r'$.events[*].arguments', 'Settings', tab: _stage, group: 'Event', docs: Docs.animationEvents),
];

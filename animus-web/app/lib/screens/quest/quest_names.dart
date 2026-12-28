import '../../config/docs_links.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/npc/npc_ids.dart';
import '../../logic/page/setting_index.dart';
import '../../logic/suggest/field_profile.dart';
import '../../model/document_kind.dart';

const String questTab = 'quest', stagesTab = 'stages', rewardsTab = 'rewards';
const String questGroup = 'Quest', whoGroup = 'Who and how often', messagesGroup = 'Messages', rewardsGroup = 'Rewards', stagesGroup = 'Stages';

const int maxGivers = 16, maxRequired = 32, maxStages = 32, maxObjectives = 16, maxRewardItems = 27, maxRewardCommands = 16, maxRewardFlags = 16;

const Map<String, (String, String)> messageWords = <String, (String, String)>{
  'offer': ('Offer', 'Said by the giver before the Accept and Decline buttons. Empty uses the description.'),
  'accept': ('Accepted', 'Said when the player accepts.'),
  'decline': ('Declined', 'Said when the player declines.'),
  'complete': ('Completed', 'Said when the quest is done.'),
};

const FieldProfile messageProfile = FieldProfile(miniMessage: true, placeholders: <String, String>{'player': "the player's name", 'quest': 'the quest title'});
const FieldProfile commandProfile = FieldProfile(command: true, placeholders: <String, String>{'player': "The player's name"});

/// What players call the NPC with the id [id].
String npcNameIn(FileContext file, String id) => switch (NpcIds.of(file.store).fileOf(id)) {
      final String npc => file.editor.actions.nameOf(DocumentKind.npc, npc),
      null => id,
    };

final List<SettingEntry> questSettings = <SettingEntry>[
  const SettingEntry(r'$.title', 'Title', tab: questTab, group: questGroup, tip: 'Shown in the offer, messages and the journal. Color codes such as &6 work.', docs: Docs.quests, words: <String>['name']),
  const SettingEntry(r'$.description', 'Description', tab: questTab, group: questGroup, tip: 'The offer, and the text in the journal.', docs: Docs.quests, words: <String>['text', 'story', 'lore']),
  const SettingEntry(r'$.icon', 'Journal icon', tab: questTab, group: questGroup, words: <String>['item', 'picture']),
  const SettingEntry(r'$.givers', 'Givers', tab: questTab, group: questGroup, tip: 'NPCs that offer the quest on right click. With none it starts only by command or behavior.', docs: Docs.quests, words: <String>['npc', 'start', 'who offers']),
  const SettingEntry(r'$.turnIn', 'Turn in', tab: questTab, group: questGroup, advanced: true, tip: 'The NPC to return to after the last stage.', docs: Docs.quests, words: <String>['npc', 'finish', 'return', 'hand in']),
  const SettingEntry(r'$.requirements.permission', 'Permission', tab: questTab, group: whoGroup, advanced: true, tip: 'Needed before a giver offers the quest.', docs: Docs.permissions),
  const SettingEntry(r'$.requirements.quests', 'Finished first', tab: questTab, group: whoGroup, advanced: true, tip: 'Quests the player must have finished at least once.', words: <String>['requires', 'chain', 'after']),
  const SettingEntry(r'$.requirements.condition', 'Condition', tab: questTab, group: whoGroup, advanced: true, tip: "A behavior expression that must be true. Flags and quests are those of this quest's namespace.", docs: Docs.behaviorExpressions, words: <String>['only when', 'flag']),
  const SettingEntry(r'$.repeat', 'Repeat', tab: questTab, group: whoGroup, advanced: true, tip: "Daily: again after the server's local midnight.", words: <String>['daily', 'again', 'cooldown']),
  const SettingEntry(r'$.repeat.seconds', 'Cooldown', tab: questTab, group: whoGroup, advanced: true, tip: 'How long after finishing before it can start again.'),
  for (final MapEntry<String, (String, String)> each in messageWords.entries) SettingEntry('\$.messages.${each.key}', each.value.$1, tab: questTab, group: messagesGroup, advanced: true, tip: each.value.$2, words: const <String>['message', 'chat', 'says']),
  const SettingEntry(r'$.stages', 'Stages', tab: stagesTab, group: stagesGroup, docs: Docs.quests, words: <String>['steps', 'objectives', 'kill', 'collect', 'bring', 'talk']),
  const SettingEntry(r'$.stages[*].description', 'Journal text', tab: stagesTab, group: stagesGroup, words: <String>['name']),
  const SettingEntry(r'$.stages[*].order', 'Order', tab: stagesTab, group: stagesGroup, advanced: true, tip: 'All at once: objectives count in any order. One after another: each starts when the one before is done.'),
  const SettingEntry(r'$.stages[*].objectives', 'Objectives', tab: stagesTab, group: stagesGroup, words: <String>['task', 'goal']),
  const SettingEntry(r'$.rewards.items', 'Items', tab: rewardsTab, group: rewardsGroup, tip: "Given on completion. What does not fit drops at the player's feet.", docs: Docs.quests, words: <String>['loot', 'reward']),
  const SettingEntry(r'$.rewards.money', 'Money', tab: rewardsTab, group: rewardsGroup, tip: 'Paid through the server economy.', words: <String>['coins', 'vault', 'pay']),
  const SettingEntry(r'$.rewards.experience', 'Experience', tab: rewardsTab, group: rewardsGroup, tip: 'Experience points, not levels.', words: <String>['xp']),
  const SettingEntry(r'$.rewards.commands', 'Commands', tab: rewardsTab, group: rewardsGroup, tip: 'They run only when the quest or its namespace is on the command allow-list in config.toml.', docs: Docs.commands, words: <String>['run', 'console']),
  const SettingEntry(r'$.rewards.flags', 'Flags', tab: rewardsTab, group: rewardsGroup, advanced: true, tip: "Behavior flags of this quest's namespace.", words: <String>['remember', 'state', 'variable']),
];

import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart' show jsonStrings;
import '../../logic/page/setting_index.dart';
import '../../model/document_kind.dart';
import '../../state/editor_store.dart';
import '../cast/cast_work.dart';
import '../preview/npc_preview.dart';
import '../test/test_panel.dart';
import 'basics/basics_tab.dart';
import 'combat/combat_tab.dart';
import 'look/look_tab.dart';
import 'more/more_tab.dart';
import 'movement/movement_tab.dart';
import 'npc_values.dart';
import 'talk/talk_tab.dart';

/// An NPC.
final class NpcEditor extends FileEditor {
  const NpcEditor();

  static final List<SettingEntry> _settings = <SettingEntry>[...basicsSettings, ...lookSettings, ...movementSettings, ...talkSettings, ...combatSettings, ...moreSettings];

  @override
  List<SettingEntry> get settings => _settings;

  @override
  List<FileTab> tabs(FileContext file) => const <FileTab>[
        FileTab('basics', 'Basics'),
        FileTab('look', 'Look'),
        FileTab('movement', 'Movement'),
        FileTab('talk-and-trade', 'Talk and trade'),
        FileTab('combat', 'Combat'),
        FileTab('modules', 'More', advanced: true),
      ];

  @override
  List<DockTab> dock(FileContext file) => const <DockTab>[
        DockTab('preview', 'Preview', leads: true, keeps: true),
        DockTab('test', 'Test', leads: true, apart: true),
      ];

  @override
  Widget body(FileContext file, String tab) => switch (tab) {
        'look' => LookTab(file),
        'movement' => MovementTab(file),
        'talk-and-trade' => TalkTab(file),
        'combat' => CombatTab(file),
        'modules' => MoreTab(file),
        _ => BasicsTab(file),
      };

  @override
  Widget dockBody(FileContext file, String dockTab) => dockTab == 'test' ? _TestOf(file) : NpcPreview(file);

  @override
  List<ArcaneMenuItem> menu(FileContext file) {
    final CastWork work = CastWork(file.editor);
    return <ArcaneMenuItem>[
      if (work.canSpawn) ...<ArcaneMenuItem>[
        MenuItemAction(label: 'Spawn now', icon: ArcaneIcon.play(size: IconSize.sm), onSelect: () => unawaited(work.spawn(<String>[file.id], spawn: true))),
        MenuItemAction(label: 'Despawn now', icon: ArcaneIcon.square(size: IconSize.sm), onSelect: () => unawaited(work.spawn(<String>[file.id], spawn: false))),
      ],
    ];
  }
}

/// Runs the behaviors that the NPC has, with those of its trait groups.
class _TestOf extends StatelessWidget {
  const _TestOf(this.file);

  final FileContext file;

  @override
  Widget build(BuildContext context) => Watch<(int,)>(
        read: (Editor editor) => (editor.store.libraryRevisionOf(DocumentKind.group),),
        also: (file.key, file.parts(const <String>[r'$.behaviors', r'$.groups'])),
        builder: (BuildContext context, Editor editor, (int,) now) => TestPanel(behaviorIds: jsonStrings(NpcValues(file).json['behaviors']), npcId: file.id),
      );
}

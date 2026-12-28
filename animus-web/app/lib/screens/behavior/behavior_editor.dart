import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/conversation/conversation_json.dart';
import '../conversation/script_outline.dart' show conversationIn;
import '../conversation/script_tab.dart';
import '../test/test_panel.dart';
import 'steps_tab.dart';

/// A behavior: the script of a conversation where it is one, and its steps.
final class BehaviorEditor extends FileEditor {
  const BehaviorEditor();

  static const FileTab _script = FileTab('conversation', 'Conversation');

  @override
  List<FileTab> tabs(FileContext file) => switch (conversationIn(file.document)) {
        ConversationFits() => const <FileTab>[_script, FileTab('steps', 'Steps', advanced: true)],
        ConversationMisfit() => const <FileTab>[FileTab('steps', 'Steps')],
      };

  @override
  List<DockTab> dock(FileContext file) => const <DockTab>[
        DockTab('test', 'Test', apart: true),
      ];

  @override
  Widget body(FileContext file, String tab) => tab == _script.slug ? ScriptTab(file) : StepsTab(file);

  @override
  Widget dockBody(FileContext file, String dockTab) => TestPanel(behaviorIds: <String>[file.id]);

  @override
  List<ArcaneMenuItem> menu(FileContext file) => switch (conversationIn(file.document)) {
        // Somebody who looks for the script hears why there is none.
        ConversationMisfit(:final String reason) when file.advanced => <ArcaneMenuItem>[MenuItemAction(label: 'Open as conversation', description: reason, disabled: true, onSelect: () {})],
        _ => const <ArcaneMenuItem>[],
      };
}

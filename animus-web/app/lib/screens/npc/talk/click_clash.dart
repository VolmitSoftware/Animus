import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/npc/click_answers.dart';
import '../../../logic/npc/npc_paths.dart' show npcLocalIdOf;
import '../../../model/animus_document.dart';
import '../../../model/document_kind.dart';
import '../npc_values.dart';

/// Which of the things that a click opens never gets one, by the module that
/// opens it, with the whole order in a sentence. A trait group has no clicks,
/// and an NPC that passes its clicks on answers none.
Map<String, String> clickClashes(FileContext file, NpcValues values) {
  final JsonMap npc = values.json;
  if (values.isGroup || npc['clickRedirect'] != null) return const <String, String>{};
  String named(DocumentKind kind, String id) => file.editor.actions.nameOf(kind, id);
  final String self = npcLocalIdOf(file.id);
  final Map<String, JsonMap> behaviors = <String, JsonMap>{};
  for (final Object? id in asList(npc['behaviors'])) {
    if (id is! String) continue;
    final Object? json = file.store.document(DocumentKind.behavior, id)?.json;
    if (json is JsonMap) behaviors[id] = json;
  }
  final Set<String> quests = <String>{
    for (final AnimusDocument each in file.store.workspace?.documents ?? const <AnimusDocument>[])
      if (each.kind == DocumentKind.quest && questAsks(asMap(each.json), self)) named(DocumentKind.quest, each.id),
  };
  final Map<String, List<String>> clashes = <String, List<String>>{};
  for (final NpcClick click in NpcClick.values) {
    final ClickAnswers answers = clickAnswers(
      npc,
      click,
      behaviors: behaviors,
      behaviorName: (String id) => named(DocumentKind.behavior, id),
      // The names of shops can be anything, also "the GUI".
      shopName: (String id) => 'its shop',
      questNames: quests,
    );
    for (final (String name, String module) in const <(String, String)>[('its shop', 'animus:shop'), ('the GUI', 'animus:gui')]) {
      if (answers.blocked.contains(name)) (clashes[module] ??= <String>[]).add(answers.line!);
    }
  }
  return <String, String>{for (final MapEntry<String, List<String>> each in clashes.entries) each.key: each.value.join(' ')};
}

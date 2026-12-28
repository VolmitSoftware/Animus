/// What the editor knows about a file beside its schema, for the kinds that
/// have checks of their own: quests, routes, shops, and NPCs with a route or a
/// recording of their own.
library;

import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../citizens/definition_validation.dart' show effectiveActivationDiagnostics;
import '../gui/gui_json.dart';
import '../gui/shop_checks.dart' show ItemList, shopOfferChecks;
import '../npc/group_model.dart' show npcGroupDiagnostics;
import '../npc/npc_appearance.dart' show MisplacedField, misplacedBodyFields;
import '../npc/route_fields.dart' show routeProblemText;
import '../npc/route_model.dart';
import '../npc/route_usage.dart' show inlineRouteOf;
import '../offline/document_fixes.dart' show leftOverCode;
import '../quest/quest_model.dart' show questChecks;

/// The problems of [document] that need no server. [npcs] and [quests] are the
/// ids that the workspace has, [items] those of the game when known, and
/// [groups] the trait groups with their values.
List<Diagnostic> fileChecks(AnimusDocument document, {required Set<String> Function() npcs, required Set<String> Function() quests, ItemList? items, Map<String, JsonMap> Function()? groups}) {
  final Object? json = document.json;
  if (json is! JsonMap) return const <Diagnostic>[];
  return <Diagnostic>[
    for (final Diagnostic each in switch (document.kind) {
      DocumentKind.quest => questChecks(
          json,
          npcs: npcs(),
          quests: quests(),
          knownItem: items == null ? null : (String id) => items.has(id) ?? true,
        ),
      DocumentKind.route => _route(json, r'$'),
      DocumentKind.npc => <Diagnostic>[..._leftOver(json), if (groups != null) ..._shared(json, groups()), ..._navigation(json)],
      DocumentKind.shop => shopOfferChecks(json),
      _ => const <Diagnostic>[],
    })
      // The schema may have said it already, in words of its own.
      if (each.severity != DiagnosticSeverity.info && !document.diagnostics.any((Diagnostic said) => said.path == each.path)) each,
  ];
}

/// What an earlier body left behind. The server refuses an NPC that has it.
List<Diagnostic> _leftOver(JsonMap npc) => <Diagnostic>[
      for (final MisplacedField each in misplacedBodyFields(npc, asString(npc['type']) ?? 'minecraft:player')) Diagnostic(DiagnosticSeverity.warning, '\$.${each.field}', _inSentence(each.reason), code: leftOverCode),
    ];

/// What the trait groups of an NPC make of it: a group that is not here, and
/// a value of one that its body cannot have.
List<Diagnostic> _shared(JsonMap npc, Map<String, JsonMap> groups) => <Diagnostic>[...npcGroupDiagnostics(npc, groups.keys.toSet()), ...effectiveActivationDiagnostics(npc, groups)];

List<Diagnostic> _route(JsonMap route, String base, {String? ownStyle}) => <Diagnostic>[
      for (final (String field, String message) in RouteSpec(route).problems(ownStyle: ownStyle)) Diagnostic(DiagnosticSeverity.error, '$base.$field', _inSentence(routeProblemText(field, message))),
    ];

/// The report writes "Speed: must be ..." and ends without a point.
String _inSentence(String text) => text.isEmpty ? text : '${text[0].toLowerCase()}${text.substring(1)}'.replaceFirst(RegExp(r'\.$'), '');

List<Diagnostic> _navigation(JsonMap npc) {
  final String base = childPath(r'$.modules', navigationModule);
  final JsonMap module = asMap(asMap(npc['modules'])[navigationModule]);
  if (module.isEmpty) return const <Diagnostic>[];
  final JsonMap? own = inlineRouteOf(npc);
  return <Diagnostic>[
    for (final (String field, String message) in navigationProblems(module)) Diagnostic(DiagnosticSeverity.error, '$base.$field', message),
    if (own != null && module['enabled'] == true) ..._route(own, base, ownStyle: asString(asMap(npc['movement'])['style'])),
  ];
}

/// Diagnostics in an admin's words: the field's label in place of its JSON
/// path, and each problem said once.
library;

import '../model/animus_document.dart';
import '../model/document_kind.dart';
import 'gui/gui_json.dart';
import 'inspect/json_syntax.dart';
import 'npc/npc_appearance.dart' show clickRedirectField;
import 'npc/npc_attributes.dart' show attributeLabel, attributesField;
import 'npc/npc_integrations.dart' show integrationFields;
import 'npc/npc_tabs.dart' show npcLaidOut, tabModules;
import 'offline/document_fixes.dart' show parseJsonPath;
import 'words.dart';

/// The field a diagnostic path names, as a label: `$.uuid` reads "UUID",
/// `$.lines[2]` "Third line", `$.position.x` "X"; null for the document itself.
String? diagnosticField(String path) {
  final List<JsonStep>? steps = parseJsonPath(path);
  if (steps == null || steps.isEmpty) return null;
  final JsonStep last = steps.last;
  if (last is String && steps.length > 1 && steps[steps.length - 2] == attributesField) return attributeLabel(last);
  if (last is String) return last.length == 1 ? last.toUpperCase() : amountName(last);
  final int index = last as int;
  for (int at = steps.length - 2; at >= 0; at--) {
    final JsonStep step = steps[at];
    if (step is String) return _itemName(humanizeKey(step), index);
  }
  return 'Item ${index + 1}';
}

const List<String> _places = <String>['First', 'Second', 'Third', 'Fourth', 'Fifth', 'Sixth', 'Seventh', 'Eighth', 'Ninth', 'Tenth'];

/// The item at [index] of [list]: "First giver", "Giver 11". A list whose name
/// is not a plural keeps it: "Buy item 1".
String _itemName(String list, int index) {
  final String? one = singular(list);
  if (one == null || one.contains(':')) return '$list item ${index + 1}';
  return index < _places.length ? '${_places[index]} ${inSentence(one)}' : '$one ${index + 1}';
}

/// The ".0" that the server's schema writes behind a whole number.
final RegExp _wholeNumber = RegExp(r'(?<=\d)\.0(?!\d)');

/// One line for [diagnostic]: "UUID is required", "Step height: expected
/// at most 1.5", or the message alone for the whole document. [field] is the
/// label that the form has for it.
String diagnosticSentence(Diagnostic diagnostic, {String? field}) {
  final String? name = field ?? diagnosticField(diagnostic.path);
  final String message = diagnostic.message.replaceAll(_wholeNumber, '');
  if (name == null) return capital(message);
  return message.startsWith('is ') ? '$name $message' : '$name: $message';
}

/// [diagnostic] in the row of its own field, whose label says the name:
/// "Required", "Expected at most 1.5". A row that offers the choices does not
/// list what the file calls them, and one whose value is [missing] asks for it.
String rowSentence(Diagnostic diagnostic, {required bool advanced, bool missing = false}) {
  final String message = _short(diagnostic.message.replaceAll(_wholeNumber, ''), diagnostic, advanced: advanced);
  if (message.startsWith('expected one of ')) return missing ? 'Required' : 'Not one of the choices';
  return capital(message.startsWith('is ') ? message.substring(3) : message);
}

/// [diagnostic] as the mode shows it: Simple keeps a config allow-list
/// note to what it means, since its fix names ids and config keys.
String diagnosticSentenceIn(Diagnostic diagnostic, {required bool advanced, String? field}) =>
    _short(diagnosticSentence(diagnostic, field: field), diagnostic, advanced: advanced);

String _short(String sentence, Diagnostic diagnostic, {required bool advanced}) {
  if (advanced || diagnostic.code != 'command-allow-list') return sentence;
  final int fix = sentence.lastIndexOf(': ');
  return fix < 0 ? sentence : '${sentence.substring(0, fix)}. Edit in Advanced to see how.';
}

/// Root keys of every kind that only Advanced shows.
const Set<String> _bookkeeping = <String>{'uuid', 'id', 'schemaVersion', 'revision'};

/// Root keys of an NPC or trait group that only Advanced shows.
final Set<String> _npcAdvanced = <String>{
  'group', 'owner', 'tags', 'groups', 'poses', 'anchors', 'rig', 'player', 'bossBar', 'viewers', 'inventory', 'movement',
  clickRedirectField, attributesField, ...integrationFields.keys,
};

/// Whether the field at [path] of a [kind] file is one Simple does not show.
bool simpleHides(DocumentKind kind, String path) {
  final List<JsonStep>? steps = parseJsonPath(path);
  if (steps == null || steps.isEmpty || steps.first is! String) return false;
  final String root = steps.first as String;
  if (_bookkeeping.contains(root)) return true;
  if (kind != DocumentKind.npc && kind != DocumentKind.group) return false;
  if (root == 'position') return steps.length > 1 && steps[1] == 'pitch';
  if (root == 'modules') return steps.length > 1 && steps[1] is String && !tabModules.contains(steps[1]);
  return _npcAdvanced.contains(root) || !npcLaidOut.contains(root);
}

/// [diagnostic] as the mode shows it, without naming a field Simple does
/// not show.
String problemSentence(Diagnostic diagnostic, DocumentKind kind, {required bool advanced, String? field}) {
  if (!advanced && simpleHides(kind, diagnostic.path)) return 'A setting Simple does not show needs a fix.';
  return diagnosticSentenceIn(diagnostic, advanced: advanced, field: field);
}

/// Where a file that is not a JSON object stops being one, for its page.
String unreadableLine(String source) => jsonSyntaxProblem(source)?.text ?? 'The file holds JSON, but not an object.';

bool _same(Diagnostic a, Diagnostic b) => a.path == b.path && a.message == b.message;

/// The server's diagnostics the browser does not already show in [local].
List<Diagnostic> serverOnly(List<Diagnostic> local, List<Diagnostic> server) => <Diagnostic>[
      for (final Diagnostic diagnostic in server)
        if (!local.any((Diagnostic mine) => _same(mine, diagnostic))) diagnostic,
    ];

/// [all] with each path and message kept once, first one wins.
List<Diagnostic> withoutRepeats(List<Diagnostic> all) {
  final List<Diagnostic> kept = <Diagnostic>[];
  for (final Diagnostic diagnostic in all) {
    if (!kept.any((Diagnostic seen) => _same(seen, diagnostic))) kept.add(diagnostic);
  }
  return kept;
}

/// [all] with one problem at the same field of several list items
/// (`$.events[3].item`, `$.events[7].item`) said once, with how many items
/// have it: "Item is required (5 events)". The first one's path stays, so a
/// fix or a jump still finds it.
List<Diagnostic> groupRepeats(List<Diagnostic> all) {
  final Map<String, List<Diagnostic>> groups = <String, List<Diagnostic>>{};
  for (final Diagnostic diagnostic in all) {
    final String key = '${diagnostic.severity.name}|${diagnostic.message}|${diagnostic.path.replaceAll(RegExp(r'\[\d+\]'), '[*]')}';
    (groups[key] ??= <Diagnostic>[]).add(diagnostic);
  }
  return <Diagnostic>[
    for (final List<Diagnostic> group in groups.values)
      if (group.length == 1)
        group.single
      else
        Diagnostic(group.first.severity, group.first.path, '${group.first.message} (${group.length} ${_itemsOf(group.first.path)})', code: group.first.code),
  ];
}

/// What the list items of [path] are called: "events" for `$.events[3].item`.
String _itemsOf(String path) {
  final List<JsonStep>? steps = parseJsonPath(path);
  if (steps != null) {
    for (int at = steps.length - 1; at > 0; at--) {
      final JsonStep step = steps[at - 1];
      if (steps[at] is int && step is String) return humanizeKey(step).toLowerCase();
    }
  }
  return 'places';
}

/// What a document's status badge says.
enum DocumentCheck { valid, checking, problems }

/// [problems] are the ones shown; [shown] is [all] less the problems held
/// back while a field is being filled in. Notes that are not problems (a kind
/// without a schema) leave a document valid.
DocumentCheck documentCheck({required List<Diagnostic> all, required List<Diagnostic> shown, required List<Diagnostic> problems}) {
  if (problems.isNotEmpty) return DocumentCheck.problems;
  return shown.length < all.length ? DocumentCheck.checking : DocumentCheck.valid;
}

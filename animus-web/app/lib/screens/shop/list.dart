import '../../frame/editor_scope.dart';
import '../../frame/library/list_spec.dart';
import '../../logic/gui/shop_board.dart' show shopListLine, shopOpeners;
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../state/library.dart';

/// The list of shops.
const ListSpec shopList = ListSpec(
  kind: DocumentKind.shop,
  label: 'Shops',
  note: _note,
  tip: _line,
  filters: <ListFilter>[ListFilter('unused', 'Opened by nobody', _unused)],
  sorts: <ListSort>[ListSort('offers', 'Offers', _byOffers)],
);

String _note(Editor editor, LibraryEntry entry) => shopListLine(entry.summary.count('offers'), const <String>[]) ?? '';

/// "12 offers, opened by Baker and 2 more".
String _line(Editor editor, LibraryEntry entry) => shopListLine(entry.summary.count('offers'), _openersOf(editor)[entry.id] ?? const <String>[]) ?? '';

bool _unused(Editor editor, LibraryEntry entry) => !_openersOf(editor).containsKey(entry.id);

int _byOffers(LibraryEntry a, LibraryEntry b) => (b.summary.count('offers') ?? 0).compareTo(a.summary.count('offers') ?? 0);

final Expando<Map<String, List<String>>> _openers = Expando<Map<String, List<String>>>();

/// Read once for each state of the workspace, as every row asks for it.
Map<String, List<String>> _openersOf(Editor editor) {
  final List<AnimusDocument>? documents = editor.store.workspace?.documents;
  return documents == null ? const <String, List<String>>{} : _openers[documents] ??= shopOpeners(documents);
}

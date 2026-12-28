/// What Search lists, and how it ranks what fits the typed words.
library;

/// The parts of what Search finds, each with a tab of its own.
enum SearchPart {
  files('Files'),
  settings('Settings'),
  actions('Actions');

  const SearchPart(this.label);

  final String label;
}

/// One thing that Search can find.
final class SearchItem {
  const SearchItem(this.part, this.label, this.run, {this.note, this.owner, this.keys, this.keywords = const <String>[], this.content = const <String>[], this.about});

  final SearchPart part;
  final String label;
  final void Function() run;

  /// A few words at the right: the kind of a file, the place of a setting.
  final String? note;

  /// The file that a setting is of. It narrows a search and finds nothing by
  /// itself, or the name of an NPC would list all of its settings.
  final String? owner;

  /// The keys that do the same, as `WorkShortcut` reads them.
  final String? keys;
  final List<String> keywords;

  /// Words from inside a file, such as the items it uses. They match after
  /// everything else.
  final List<String> content;

  /// What the picture of the row is drawn from.
  final Object? about;
}

List<String> _words(String query) => query.trim().toLowerCase().split(RegExp(r'\s+')).where((String word) => word.isNotEmpty).toList();

/// Whether a word of [text] begins with [word]: "ba" is in "Boss bar" and not
/// in "Combat".
bool _begins(String text, String word) {
  final String all = text.toLowerCase();
  for (int at = all.indexOf(word); at >= 0; at = all.indexOf(word, at + 1)) {
    if (at == 0 || !_letter.hasMatch(all[at - 1])) return true;
  }
  return false;
}

final RegExp _letter = RegExp(r'[\p{L}\p{N}]', unicode: true);

bool _named(SearchItem item, String word) => item.label.toLowerCase().contains(word) || _begins(item.note ?? '', word) || item.keywords.any((String keyword) => _begins(keyword, word));

bool _owned(SearchItem item, String word) => _begins(item.owner ?? '', word);

String? _inContent(SearchItem item, String word) => item.content.where((String term) => term.toLowerCase().contains(word)).firstOrNull;

/// The items that fit [query]: every word must stand in the label, the note,
/// a keyword or the content, whatever the case. The best come first: a label,
/// a keyword or the end of an id (`citizens-60` of `world/citizens-60`) that
/// is the query, then a label that begins with it, then one with a word that
/// does or an id, then the rest, then what fits by its content alone. Of
/// equal ones files are before settings, and those before actions.
List<SearchItem> findItems(List<SearchItem> items, String query) {
  final String whole = query.trim().toLowerCase();
  final List<String> words = _words(query);
  if (words.isEmpty) return items;
  final List<(int, int, SearchItem)> found = <(int, int, SearchItem)>[];
  for (final (int at, SearchItem item) in items.indexed) {
    bool inContent = false, named = false, fits = true;
    for (final String word in words) {
      if (_named(item, word)) {
        named = true;
        continue;
      }
      if (_owned(item, word)) continue;
      if (_inContent(item, word) == null) {
        fits = false;
        break;
      }
      inContent = true;
    }
    if (fits && (named || inContent)) found.add(((inContent ? 4 : _rank(item, whole)) * SearchPart.values.length + item.part.index, at, item));
  }
  found.sort(((int, int, SearchItem) a, (int, int, SearchItem) b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  return <SearchItem>[for (final (int, int, SearchItem) each in found) each.$3];
}

/// What in the content of [item] made it fit [query], such as "Bread" for a
/// shop that sells bread; null when its name, note or keywords did.
String? contentMatch(SearchItem item, String query) {
  for (final String word in _words(query)) {
    if (_named(item, word)) continue;
    if (_inContent(item, word) case final String term) return term;
  }
  return null;
}

int _rank(SearchItem item, String query) {
  final String label = item.label.toLowerCase();
  final List<String> ids = <String>[for (final String keyword in item.keywords) keyword.toLowerCase()];
  if (label == query || ids.any((String id) => id == query || id.split(RegExp('[/:]')).last == query)) return 0;
  if (label.startsWith(query)) return 1;
  return _begins(label, query) || ids.any((String id) => id.split(RegExp('[/:]')).any((String part) => part.startsWith(query))) ? 2 : 3;
}

/// At most [most] rows for the tab of everything: files may fill it, but
/// some settings and actions that fit always show.
List<SearchItem> mixed(List<SearchItem> found, int most) {
  if (found.length <= most) return found;
  final Map<SearchPart, int> room = <SearchPart, int>{for (final SearchPart part in SearchPart.values) part: 0};
  final Map<SearchPart, int> count = <SearchPart, int>{for (final SearchPart part in SearchPart.values) part: found.where((SearchItem each) => each.part == part).length};
  int left = most;
  // Every part gets a share, and what it leaves goes to the first ones.
  for (final SearchPart part in SearchPart.values) {
    room[part] = count[part]!.clamp(0, most ~/ 6);
    left -= room[part]!;
  }
  for (final SearchPart part in SearchPart.values) {
    final int more = (count[part]! - room[part]!).clamp(0, left);
    room[part] = room[part]! + more;
    left -= more;
  }
  final Map<SearchPart, int> taken = <SearchPart, int>{};
  return <SearchItem>[
    for (final SearchItem each in found)
      if ((taken[each.part] = (taken[each.part] ?? 0) + 1) <= room[each.part]!) each,
  ];
}

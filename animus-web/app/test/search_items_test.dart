import 'package:animus_editor/logic/page/search_items.dart';
import 'package:test/test.dart';

void _none() {}

SearchItem file(String label, {String? note, List<String> keywords = const <String>[], List<String> content = const <String>[]}) =>
    SearchItem(SearchPart.files, label, _none, note: note, keywords: keywords, content: content);

SearchItem setting(String label, {String? note, String? owner}) => SearchItem(SearchPart.settings, label, _none, note: note, owner: owner);

SearchItem action(String label, {List<String> keywords = const <String>[]}) => SearchItem(SearchPart.actions, label, _none, keywords: keywords);

void main() {
  final List<SearchItem> items = <SearchItem>[
    file('Baker', note: 'NPC, town', keywords: const <String>['town/baker', 'npc', 'open']),
    file('market-loop', note: 'Route', keywords: const <String>['market-loop', 'route', 'open']),
    action('Light theme', keywords: const <String>['theme', 'dark']),
  ];

  List<String> labels(List<SearchItem> from, String query) => <String>[for (final SearchItem each in findItems(from, query)) each.label];

  test('should list everything for an empty or blank query', () {
    expect(labels(items, ''), hasLength(3));
    expect(labels(items, '   '), hasLength(3));
  });

  test('should match the label, note and keywords without case', () {
    expect(labels(items, 'BAKER'), <String>['Baker']);
    expect(labels(items, 'route'), <String>['market-loop']);
    expect(labels(items, 'dark'), <String>['Light theme']);
  });

  test('should need every word of the query, in any field', () {
    expect(labels(items, 'open npc'), <String>['Baker']);
    expect(labels(items, 'open nothing'), isEmpty);
  });

  test('should rank an exact id first, then ids that start with it, then the rest', () {
    final List<SearchItem> npcs = <SearchItem>[
      for (final String id in <String>['town/asiantown5', 'world/citizens-600', 'harbor/old-citizens-60', 'world/citizens-60', 'world/citizens-61'])
        file(id.contains('asian') ? 'Asian town 5' : id.split('/').last, note: 'NPC', keywords: <String>[id, 'npc']),
      file('Mentions citizens-60 in its name', keywords: const <String>['town/talker', 'npc']),
    ];
    final List<String> found = labels(npcs, 'citizens-60');
    expect(found.first, 'citizens-60');
    expect(found.indexOf('citizens-600'), lessThan(found.indexOf('old-citizens-60')));
    expect(found, isNot(contains('Asian town 5')));
    expect(found, hasLength(4));
  });

  test('should list names that begin with the query first, and of equal ones files, settings and actions', () {
    final List<SearchItem> mixedUp = <SearchItem>[action('Pair a server'), setting('Repair'), setting('Pair with a mount'), file('Seller of a boot pair'), file('Pair of boots')];
    expect(labels(mixedUp, 'pair'), <String>['Pair of boots', 'Pair with a mount', 'Pair a server', 'Seller of a boot pair', 'Repair']);
  });

  test('should not find what only has the query inside a word of its note or keywords', () {
    final List<SearchItem> some = <SearchItem>[setting('Range', note: 'Combat, Fighting'), setting('Boss bar', note: 'Look')];
    expect(labels(some, 'ba'), <String>['Boss bar']);
  });

  test('should not list the settings of a file by its name alone', () {
    final List<SearchItem> some = <SearchItem>[file('Baker'), setting('Speed', note: 'Movement', owner: 'Baker'), setting('Range', note: 'Combat', owner: 'Baker')];
    expect(labels(some, 'baker'), <String>['Baker']);
    expect(labels(some, 'baker speed'), <String>['Speed']);
  });

  test('should find a file by an item it uses, after files named like it', () {
    final List<SearchItem> shops = <SearchItem>[file('Bakery', note: 'Shop', content: const <String>['Bread', 'Emerald']), file('Bread stall', note: 'Shop')];
    expect(labels(shops, 'bread'), <String>['Bread stall', 'Bakery']);
    expect(contentMatch(shops.first, 'bread'), 'Bread');
    expect(contentMatch(shops.first, 'bakery'), isNull, reason: 'the name matched, no item to say');
    expect(contentMatch(shops.last, 'bread'), isNull);
  });

  group('mixed', () {
    final List<SearchItem> many = <SearchItem>[for (int at = 0; at < 200; at++) file('File $at'), for (int at = 0; at < 40; at++) setting('Setting $at'), action('Action')];

    test('should keep settings and actions when files alone would fill the list', () {
      final List<SearchItem> shown = mixed(many, 60);
      int of(SearchPart part) => shown.where((SearchItem each) => each.part == part).length;
      expect(shown, hasLength(60));
      expect(of(SearchPart.settings), 10);
      expect(of(SearchPart.actions), 1);
      expect(of(SearchPart.files), 49);
    });

    test('should leave a short list as it is', () {
      expect(mixed(items, 60), same(items));
    });
  });
}

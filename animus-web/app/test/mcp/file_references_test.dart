import 'package:animus_editor/mcp/file_references.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

NamedFile _file(DocumentKind kind, String id, [Map<String, Object?> json = const <String, Object?>{}]) => (kind: kind, id: id, path: '${kind.folder}/$id', json: json);

const String _uuid = '00000000-0000-4000-8000-000000000001';

void main() {
  final NamedFile guard = _file(DocumentKind.npc, 'town/guard', const <String, Object?>{'id': 'guard', 'uuid': _uuid, 'group': 'town'});

  List<String> named(NamedFile by, List<NamedFile> files) => <String>[
        for (final ({NamedFile named, List<Object> at}) each in FileReferences(<NamedFile>[by, ...files]).usesOf(by)) '${each.named.kind.wireName} ${each.named.id} ${each.at.join('/')}',
      ];

  test('should tell files with the same id apart by the key', () {
    final NamedFile sign = _file(DocumentKind.menu, 'town:sign', const <String, Object?>{
      'open': <String, Object?>{'menu': 'town:bakery', 'shop': 'town:bakery'},
    });
    expect(
      named(sign, <NamedFile>[_file(DocumentKind.menu, 'town:bakery'), _file(DocumentKind.shop, 'town:bakery')]),
      <String>['menu town:bakery open/menu', 'shop town:bakery open/shop'],
    );
  });

  test('should find an NPC by its id, its file and its UUID', () {
    final NamedFile quest = _file(DocumentKind.quest, 'town:bread', const <String, Object?>{
      'givers': <Object?>['guard', 'town/guard'],
      'turnIn': 'guard',
      'title': 'guard',
      'near': _uuid,
    });
    expect(named(quest, <NamedFile>[guard]), <String>['npc town/guard givers/0', 'npc town/guard givers/1', 'npc town/guard turnIn', 'npc town/guard near']);
  });

  test('should take a plain id only under a key that says its kind', () {
    final NamedFile walker = _file(DocumentKind.npc, 'town/walker', const <String, Object?>{
      'id': 'walker',
      'group': 'patrol',
      'name': 'patrol',
      'groups': <Object?>['patrol'],
      'modules': <String, Object?>{
        'animus:navigation': <String, Object?>{'route': 'patrol'},
      },
    });
    expect(
      named(walker, <NamedFile>[_file(DocumentKind.route, 'patrol'), _file(DocumentKind.group, 'patrol')]),
      <String>['group patrol groups/0', 'route patrol modules/animus:navigation/route'],
    );
  });

  test('should find a text animation inside a text, also without its namespace', () {
    final NamedFile sign = _file(DocumentKind.hologram, 'town:sign', const <String, Object?>{
      'lines': <Object?>['Fresh |animation.glow| bread', '|animation.shop:glow|'],
    });
    expect(
      named(sign, <NamedFile>[_file(DocumentKind.textAnimation, 'town:glow'), _file(DocumentKind.textAnimation, 'shop:glow')]),
      <String>['text-animation town:glow lines/0', 'text-animation shop:glow lines/1'],
    );
  });

  test('should list who names a file, and leave out the file itself', () {
    final NamedFile shop = _file(DocumentKind.shop, 'town:bakery', const <String, Object?>{'id': 'town:bakery', 'sign': 'town:bakery'});
    final NamedFile menu = _file(DocumentKind.menu, 'town:counter', const <String, Object?>{'shop': 'town:bakery'});
    final List<NamingPlace> places = FileReferences(<NamedFile>[shop, menu, guard]).usersOf(shop);
    expect(places.single.file.id, 'town:counter');
    expect(places.single.at, <Object>['shop']);
  });
}

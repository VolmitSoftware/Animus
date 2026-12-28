import 'package:animus_editor/logic/page/new_file_kinds.dart';
import 'package:animus_editor/logic/page/kind_words.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/state/workspace_route.dart';
import 'package:test/test.dart';

void main() {
  group('folderFor', () {
    test('a namespaced document from an NPC goes in the NPC folder\'s first part', () {
      expect(folderFor(DocumentKind.npc, 'town/market/baker', DocumentKind.rig), 'town');
      expect(folderFor(DocumentKind.npc, 'baker', DocumentKind.rig), isNull);
    });

    test('a namespaced document keeps the namespace', () {
      expect(folderFor(DocumentKind.behavior, 'town:welcome', DocumentKind.shop), 'town');
      expect(folderFor(DocumentKind.npc, 'town/baker', DocumentKind.npc), 'town');
    });

    test('kinds without folders get none', () {
      expect(folderFor(DocumentKind.npc, 'town/baker', DocumentKind.route), isNull);
      expect(folderFor(DocumentKind.route, 'patrol', DocumentKind.rig), isNull);
    });

    test('an animation made from a rig goes under that rig', () {
      expect(folderFor(DocumentKind.rig, 'town:golem', DocumentKind.animation), 'town:golem');
      expect(folderFor(DocumentKind.animation, 'town:golem/walk', DocumentKind.animation), 'town:golem');
      expect(folderFor(DocumentKind.npc, 'town/baker', DocumentKind.animation), isNull);
    });
  });

  group('routes', () {
    test('a prefilled create step round-trips through the hash', () {
      const NewDocumentRoute route = NewDocumentRoute.prefilled('ws 1', DocumentKind.rig, folder: 'town', name: 'Big golem');
      expect(route.format(), '#/workspace/ws%201/new/rig?folder=town&name=Big%20golem');
      expect(EditorRoute.parse(route.format()), route);
      expect(EditorRoute.parse('#/workspace/ws/new/npc?folder=town/market'), const NewDocumentRoute.inFolder('ws', DocumentKind.npc, 'town/market'));
    });

    test('a kind list round-trips', () {
      expect(EditorRoute.parse(const KindListRoute('ws', DocumentKind.textAnimation).format()), const KindListRoute('ws', DocumentKind.textAnimation));
    });
  });

  test('kinds are named as people say them', () {
    expect(<String>[for (final DocumentKind kind in <DocumentKind>[DocumentKind.npc, DocumentKind.rig, DocumentKind.inventory, DocumentKind.textAnimation, DocumentKind.behavior]) kindNoun(kind)], <String>['NPC', 'rig', 'chest GUI', 'text animation', 'behavior']);
    expect(<String>[for (final DocumentKind kind in <DocumentKind>[DocumentKind.npc, DocumentKind.rig, DocumentKind.inventory]) kindPlural(kind)], <String>['NPCs', 'rigs', 'chest GUIs']);
  });
}

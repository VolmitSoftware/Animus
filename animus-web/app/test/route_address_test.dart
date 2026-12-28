import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/state/workspace_route.dart';
import 'package:arcane_ui/arcane_ui.dart' show MemoryHistory;
import 'package:test/test.dart';

/// The page history holds addresses as `Uri`s; links and pairing codes hold
/// them as text behind a `#`.
void main() {
  test('should come back from the page history as the same page', () {
    for (final EditorRoute route in <EditorRoute>[
      const HomeRoute(),
      const PairRoute('AbC-_9.x=='),
      const PairRoute('', 'harbor smp'),
      const KindListRoute('ws-1', DocumentKind.behavior, conversations: true),
      const WorkspaceRoute('server-0a1b'),
      const NpcListRoute('ws-1'),
      const SyncRoute('ws-1', compare: 'npc:town/guard & co'),
      const KindListRoute('ws-1', DocumentKind.serverBehaviors),
      const DocumentRoute('ws-1', DocumentKind.npc, 'town/guard house', ViewMode.code, 'movement'),
      const DocumentRoute('ws-1', DocumentKind.shop, 'town:bakery'),
      const NewDocumentRoute.prefilled('ws-1', DocumentKind.npc, folder: 'town/a & b', name: 'Bäcker?'),
      const CitizensRoute(workspaceId: 'ws-1'),
      const TownRoute('ws-1'),
      const TownRoute('ws-1', at: 'town/guard & co'),
    ]) {
      final MemoryHistory history = MemoryHistory();
      history.write(Uri.parse(route.format().substring(1)), replace: true);
      expect('#${history.location}', route.format(), reason: 'the address stays as it was written');
      expect(EditorRoute.parse('#${history.location}').format(), route.format());
    }
  });

  test('should lead the addresses of tabs that are gone to the tab that has their settings', () {
    expect(EditorRoute.parse('#/workspace/ws-1/npc/town%2Fbaker?tab=attributes'), const DocumentRoute('ws-1', DocumentKind.npc, 'town/baker', ViewMode.visual, 'modules'));
    expect(EditorRoute.parse('#/workspace/ws-1/group/guards?tab=integrations'), const DocumentRoute('ws-1', DocumentKind.group, 'guards', ViewMode.visual, 'look'));
    expect(EditorRoute.parse('#/workspace/ws-1/shop/market?tab=attributes'), const DocumentRoute('ws-1', DocumentKind.shop, 'market', ViewMode.visual, 'attributes'));
  });

  test('should take an address with a cut or foreign character code as it stands', () {
    for (final String id in const <String>['a%FF', 'caf%E9', '100%', '%zz']) {
      expect(EditorRoute.parse('#/workspace/ws-1/npc/$id'), DocumentRoute('ws-1', DocumentKind.npc, id), reason: id);
    }
  });

  test('should keep a wrong address below a workspace in that workspace', () {
    expect(EditorRoute.parse('#/workspace/ws-1/holograms').workspaceIdOrNull, 'ws-1');
    expect(EditorRoute.parse('#/workspace/ws-1/holograms'), isA<NotFoundRoute>());
    expect(EditorRoute.parse('#/nowhere').workspaceIdOrNull, isNull);
  });

  test('should list conversations only among behaviors', () {
    expect(EditorRoute.parse('#/workspace/ws-1/list/shop?show=conversations'), const KindListRoute('ws-1', DocumentKind.shop));
  });
}

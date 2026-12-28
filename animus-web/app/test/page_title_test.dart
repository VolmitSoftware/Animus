import 'package:animus_editor/logic/page/page_title.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/state/workspace_route.dart';
import 'package:test/test.dart';

final PageWords words = (
  list: (DocumentKind kind) => kind.wireName,
  job: (DocumentKind kind) => kind == DocumentKind.npc ? 'NPCs' : 'GUIs',
  noun: (DocumentKind kind) => kind.wireName,
  import: 'Import',
);

void main() {
  test('should name a document, its job and its workspace', () {
    expect(pageTitle(const DocumentRoute('ws-1', DocumentKind.npc, 'town/baker'), words: words, workspace: 'Examples', document: 'Baker'), 'Baker · NPCs · Examples');
    expect(pageTitle(const DocumentRoute('ws-1', DocumentKind.npc, 'town/baker'), words: words, workspace: 'Examples'), 'town/baker · NPCs · Examples');
  });

  test('should show a title expression as its expression, without braces', () {
    expect(
      pageTitle(const DocumentRoute('ws-1', DocumentKind.inventory, 'town:menu'), words: words, workspace: 'Examples', document: 'Online: {{ server.online }}'),
      'Online: server.online · GUIs · Examples',
    );
  });

  test('should name workspace pages and end pages outside one with the editor', () {
    expect(pageTitle(const WorkspaceRoute('ws-1'), words: words, workspace: 'Examples'), 'Examples');
    expect(pageTitle(const NpcListRoute('ws-1'), words: words, workspace: 'Examples'), 'NPCs · Examples');
    expect(pageTitle(const TownRoute('ws-1', at: 'town/baker'), words: words, workspace: 'Examples'), 'Town · Examples');
    expect(pageTitle(const NewDocumentRoute('ws-1'), words: words, workspace: 'Examples'), 'New file · Examples');
    expect(pageTitle(const HomeRoute(), words: words), editorName);
    expect(pageTitle(const PairRoute(), words: words), 'Pair a server · $editorName');
    expect(pageTitle(const NotFoundRoute('#/nowhere'), words: words), 'Page not found · $editorName');
    expect(pageTitle(const WorkspaceRoute('server-x'), words: words, unpaired: true), 'Server not paired · $editorName');
    expect(pageTitle(const WorkspaceRoute('ws-1'), words: words), editorName, reason: 'a workspace still opening');
  });
}

import '../../frame/editor_scope.dart';
import '../../state/workspace_route.dart';

final Expando<EditorRoute> _waiting = Expando<EditorRoute>('after pairing');

/// Pairs a server for a task at [then], which goes on afterwards. Without it
/// the page opens the paired server.
void pairFor(Editor editor, EditorRoute then, {String? serverId}) {
  _waiting[editor] = then;
  editor.go(PairRoute('', serverId));
}

/// Where the pair page that opens now leads back to, once.
EditorRoute? takePairReturn(Editor editor) {
  final EditorRoute? then = _waiting[editor];
  _waiting[editor] = null;
  return then;
}

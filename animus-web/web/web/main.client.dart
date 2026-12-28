import 'package:animus_editor/frame/editor_app.dart';
import 'package:animus_editor/frame/editor_scope.dart';
import 'package:animus_editor_site/browser_host.dart';
import 'package:animus_editor_site/slots/slots.dart';
import 'package:arcane_ui_jaspr/arcane_ui_jaspr.dart';
import 'package:jaspr/client.dart' show Jaspr, runApp;
import 'package:web/web.dart' as web;

Future<void> main() async {
  Jaspr.initializeApp();
  final BrowserHost host = await BrowserHost.open();
  runApp(ArcaneApp(slots: browserSlots(host.stages), child: EditorApp(Editor(host))));
  web.document.getElementById('loading')?.remove();
}

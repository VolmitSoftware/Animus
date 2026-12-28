import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../logic/page/file_facts.dart' show kindTitle;
import '../logic/page/page_title.dart';
import '../logic/page/kind_words.dart' show kindNoun;
import '../model/document_kind.dart';
import '../screens/create/new_file_dialog.dart';
import '../state/workspace_route.dart';
import 'editor_frame.dart';
import 'editor_scope.dart';
import 'editor_theme.dart';
import 'editor_view.dart';
import 'search/search_window.dart';
import 'shortcut_keys.dart';
import 'shortcut_list.dart';
import 'toasts.dart';

/// The whole page.
class EditorApp extends StatefulWidget {
  const EditorApp(this.editor, {super.key});

  final Editor editor;

  @override
  State<EditorApp> createState() => _EditorAppState();
}

class _EditorAppState extends State<EditorApp> {
  late final StreamSubscription<void> _page;

  @override
  void initState() => _page = widget.editor.host.page.changes.listen((void _) => widget.editor.changed());

  @override
  void dispose() => unawaited(_page.cancel());

  @override
  Widget build(BuildContext context) => EditorScope(
        editor: widget.editor,
        child: Watch<(ArcaneTheme,)>(
          read: (Editor editor) => (themeOf(editor),),
          builder: (BuildContext context, Editor editor, (ArcaneTheme,) now) => WorkPage(
            theme: now.$1,
            onKey: (KeyPress press) => pageShortcuts(editor).handle(press),
            overlays: <Widget>[
              const ToastView(),
              const SearchWindow(),
              const ShortcutList(),
              const _NewFile(),
              WorkQuestionDialog(editor.questions),
              const _Drop(),
            ],
            child: const _Page(),
          ),
        ),
      );
}

/// Hands the window to the editor before anything on the page asks for it,
/// and keeps the title of the browser tab.
class _Page extends StatefulWidget {
  const _Page();

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  late Editor _editor;
  VoidCallback? _resized;
  (bool, bool)? _class;
  String? _title;

  @override
  void didChangeDependencies() {
    final PageWindow window = PageWindow.of(context);
    _editor = EditorScope.of(context)
      ..window = window
      ..computer = Files.of(context);
    _class = (_editor.phone, _editor.narrow);
    _resized?.call();
    _resized = window.onResize(_measure);
    _editor
      ..removeListener(_name)
      ..addListener(_name);
    _name();
  }

  void _measure() {
    final (bool, bool) next = (_editor.phone, _editor.narrow);
    if (next == _class) return;
    _class = next;
    _editor.changed();
  }

  void _name() {
    final Editor editor = _editor;
    final EditorRoute route = editor.route;
    final String title = pageTitle(
      route,
      words: _words,
      workspace: editor.store.workspace?.name,
      document: route is DocumentRoute ? editor.actions.nameOf(route.kind, route.documentId) : null,
      unpaired: editor.absence == Absence.unpaired,
    );
    if (title == _title) return;
    _title = title;
    editor.host.showTitle(title);
  }

  static const PageWords _words = (list: kindTitle, job: kindTitle, noun: kindNoun, import: 'Import');

  @override
  void dispose() {
    _resized?.call();
    _editor.removeListener(_name);
  }

  @override
  Widget build(BuildContext context) => const EditorFrame();
}

/// The New dialog, for a button that asked for it or for its address.
class _NewFile extends StatelessWidget {
  const _NewFile();

  @override
  Widget build(BuildContext context) => Watch<(NewFile?, NewDocumentRoute?)>(
        read: (Editor editor) => (editor.view.newFile, editor.inWorkspace && editor.route is NewDocumentRoute ? editor.route as NewDocumentRoute : null),
        builder: (BuildContext context, Editor editor, (NewFile?, NewDocumentRoute?) now) {
          final NewFile? start = now.$1 ??
              switch (now.$2) {
                final NewDocumentRoute route => NewFile(kind: route.kind, conversation: route.conversation, folder: route.folder, name: route.name),
                null => null,
              };
          if (start == null) return const StyledBox();
          return NewFileDialog(
            key: ValueKey<Object>(now.$1 ?? now.$2!),
            kind: start.kind,
            conversation: start.conversation,
            folder: start.folder,
            name: start.name,
            copyOf: start.copyOf,
            onCreated: (DocumentKind kind, String id) => editor.actions.created(kind, id),
            onClose: editor.actions.closeNewFile,
          );
        },
      );
}

/// A folder or a zip that is dropped anywhere opens as a workspace. The import
/// takes what is dropped on it.
class _Drop extends StatelessWidget {
  const _Drop();

  @override
  Widget build(BuildContext context) => Watch<(bool,)>(
        read: (Editor editor) => (editor.place == Place.start,),
        builder: (BuildContext context, Editor editor, (bool,) now) => WorkDrop(label: now.$1 ? 'Open here' : 'Open as a new workspace', onFiles: (List<PageFile> files) => unawaited(editor.actions.openPicked(files))),
      );
}

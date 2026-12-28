import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../logic/diagnostic_text.dart' show unreadableLine;
import '../../logic/gui/gui_json.dart';
import '../../logic/page/editor_mode.dart';
import '../../parts/text/code_view.dart';
import '../../state/editor_store.dart';
import '../../state/workspace_route.dart';
import '../dock.dart' show DockBody;
import '../editor_actions.dart';
import '../editor_scope.dart';
import '../same.dart';
import '../shortcut_keys.dart' show undoKeys;
import 'file_editor.dart';
import 'file_header.dart';
import 'file_reveal.dart';
import 'file_states.dart';
import 'find_setting.dart';
import 'open_file.dart';

/// The open file in the middle of the page: its header, Find a setting, and
/// the form, the code or a page of the dock under them.
class FileScreen extends StatefulWidget {
  const FileScreen({super.key});

  @override
  State<FileScreen> createState() => _FileScreenState();
}

class _FileScreenState extends State<FileScreen> {
  /// Under this width of the middle the tabs go under the name.
  static const double _ownLine = 640;

  /// From this width on the code fits beside the form.
  static const double _beside = 1100;

  Editor? _editor;
  FileReveal? _reveal;
  VoidCallback? _stop;
  (bool, bool) _room = (false, false);

  @override
  void didChangeDependencies() {
    final Editor editor = EditorScope.of(context);
    if (identical(editor, _editor)) return;
    _editor = editor;
    _reveal = FileReveal(editor);
    _room = _measure();
    _stop?.call();
    _stop = editor.window.onSize(contentId, _look);
  }

  @override
  void dispose() {
    _stop?.call();
    _reveal?.dispose();
  }

  void _look() {
    final (bool, bool) room = _measure();
    if (mounted && room != _room) setState(() => _room = room);
  }

  /// Until the page is drawn, the width is what the panes leave.
  (bool, bool) _measure() {
    final Editor editor = _editor!;
    final double width = editor.window.areaOf(contentId)?.width ??
        editor.window.width - (editor.phone || !editor.view.sideOpen ? 0 : 280) - (editor.narrow || !editor.view.dockOpen || !editor.docks ? 0 : 340);
    return (width < _ownLine, width >= _beside);
  }

  @override
  Widget build(BuildContext context) => Watch<_Facts>(
        read: (Editor editor) {
          final DocumentRoute? route = editor.file;
          final FileContext? file = editor.open.context;
          return (
            route: route == null ? null : (route.kind, route.documentId, route.view, route.tab),
            file: file,
            before: editor.before,
            entry: route == null ? null : editor.store.libraryEntry(route.kind, route.documentId),
            typed: route != null && editor.store.hasCodeDraft(route.kind, route.documentId),
            asked: file?.wanted == null ? null : editor.reveal.asked,
            rests: file == null || !file.phone ? null : dockRests(file),
          );
        },
        also: _room,
        builder: (BuildContext context, Editor editor, _Facts now) {
          final FileContext? file = now.file;
          if (file == null) return editor.file == null ? const StyledBox() : FileAbsent(editor.file!);
          _reveal!.follow(file);
          return _file(editor, file);
        },
      );

  Widget _file(Editor editor, FileContext file) {
    final FileEditor kind = editor.editorOf(file.kind);
    final DocumentRoute route = editor.file!;
    final bool readable = file.document.json is JsonMap;
    final bool split = editor.advanced && route.view == ViewMode.split && _room.$2;
    final bool code = editor.advanced && !split && (route.view == ViewMode.code || route.view == ViewMode.split);
    final String? dock = phoneDock(file);
    final FileTab? tab = file.tab;
    final bool form = readable && !code && dock == null;
    // On a phone a page of the dock can stand in place of the form.
    final String slug = dock ?? tab?.slug ?? '';
    final DockTab? page = dockTabs(file).where((DockTab each) => each.id == dock).firstOrNull;
    final Widget body = switch (null) {
      _ when code => CodeView(file),
      _ when dock != null => DockBody(file, dock),
      _ when !readable => _Unreadable(file),
      _ when file.finding => _KeptScroll(file, 'find', child: FoundRows(file)),
      _ when tab == null => const StyledBox(),
      _ when tab.fills => kind.body(file, slug),
      _ => _KeptScroll(file, slug, child: StyledBox(children: <Widget>[kind.body(file, slug), AdvancedSetRow(file)])),
    };
    // Another tab or another file fades in; what Find a setting finds does
    // not, as it changes with every key.
    final Widget shown = WorkFade(show: '${file.key} ${code ? 'code' : file.finding && form ? 'find' : slug}', fills: true, child: body);
    final bool tabs = (file.phone ? phoneTabs(file).length : formTabs(file).length) > 1;
    final Widget main = StyledBox(styles: const <BoxStyle>[
      _fill
    ], children: <Widget>[
      if (form && file.settings.isNotEmpty && !(tab?.fills ?? false)) FindSetting(file),
      // The same box without tabs: a letter can end a conversation, and the
      // field it was typed into stays.
      StyledBox(
        id: tabs ? WorkTabs.panelOf('file') : null,
        semantics: tabs ? BoxSemantics(role: BoxRole.tabPanel, label: code ? 'Code' : page?.label ?? tab?.label ?? 'File') : const BoxSemantics(),
        onKey: code || (page?.apart ?? false) ? null : (KeyPress press) => undoKeys(editor, press),
        styles: const <BoxStyle>[_fill],
        children: <Widget>[shown],
      ),
    ]);
    return StyledBox(styles: const <BoxStyle>[
      _fill
    ], children: <Widget>[
      FileHeader(file, ownLine: _room.$1, beside: _room.$2),
      const DeletedOnServer(),
      if (split) WorkSplit(label: 'Code', first: main, second: CodeView(file), size: 460, min: 320, max: 900, sizesSecond: true) else main,
    ]);
  }

  static const BoxStyle _fill = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minWidth: Length.zero, minHeight: Length.zero);
}

typedef _Facts = ({(Object, String, ViewMode, String?)? route, FileContext? file, DocumentRoute? before, Object? entry, bool typed, int? asked, Same? rests});

/// A form that is as far scrolled as it was when it was left.
class _KeptScroll extends StatefulWidget {
  const _KeptScroll(this.file, this.slug, {required this.child});

  final FileContext file;
  final String slug;
  final Widget child;

  @override
  State<_KeptScroll> createState() => _KeptScrollState();
}

class _KeptScrollState extends State<_KeptScroll> {
  VoidCallback? _stop;

  static const String _id = 'file-form';

  @override
  void initState() {
    final FileContext file = widget.file;
    final double? kept = file.wanted == null ? file.state.scrolled[widget.slug] : null;
    file.editor.window.afterBuild(() {
      if (!mounted) return;
      final PageScroll? scroll = file.editor.window.scrollOf(_id);
      if (scroll == null) return;
      if (kept != null && kept > 0) scroll.moveTo(y: kept);
      _stop = scroll.follow(() => file.state.scrolled[widget.slug] = scroll.y);
    });
  }

  @override
  void dispose() => _stop?.call();

  @override
  Widget build(BuildContext context) => WorkScroll(id: _id, maxWidth: 760, child: widget.child);
}

/// A file that holds no JSON object.
class _Unreadable extends StatelessWidget {
  const _Unreadable(this.file);

  final FileContext file;

  @override
  Widget build(BuildContext context) {
    final Editor editor = file.editor;
    return WorkEmpty.failed(
      title: 'This file cannot be read',
      reason: unreadableLine(file.document.source),
      actions: <Widget>[
        Button.outline(
          label: editor.advanced ? 'Open code' : 'Open code in Advanced',
          size: ButtonSize.sm,
          onPressed: () {
            if (!editor.advanced) editor.view.setMode(EditorMode.advanced);
            editor.go(editor.file!.withView(ViewMode.code), replace: true);
          },
        ),
      ],
    );
  }
}

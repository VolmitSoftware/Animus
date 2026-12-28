import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../logic/page/file_names.dart';
import '../../model/animus_document.dart';
import '../../parts/face.dart';
import '../../parts/file_icon.dart';
import '../../parts/form/fault_count.dart';
import '../../parts/text/hole_text.dart';
import '../../state/library.dart';
import '../../state/workspace_route.dart';
import '../dock.dart' show dockWorkTab;
import '../editor_actions.dart';
import '../editor_scope.dart';
import 'file_editor.dart';
import 'file_menu.dart';
import 'file_names.dart';
import 'open_file.dart';

enum _Edits { nothing, name, id }

/// The bar over the open file: the way back, its name, its tabs, its code and
/// what else can be done with it.
class FileHeader extends StatefulWidget {
  const FileHeader(this.file, {required this.ownLine, required this.beside, super.key});

  final FileContext file;

  /// The tabs take a line of their own under the name.
  final bool ownLine;

  /// There is room for the code beside the form.
  final bool beside;

  @override
  State<FileHeader> createState() => _FileHeaderState();
}

class _FileHeaderState extends State<FileHeader> {
  _Edits _edits = _Edits.nothing;

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, shrink: 0);
  static const BoxStyle _title = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(2), minWidth: Length.zero, shrink: 1, margin: Insets.all(Length.zero), fontSize: Length.px(13), weight: 600);

  /// The way back and the name have one width, so the tabs stay in place from
  /// file to file.
  static const BoxStyle _lead = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(4), width: Length.px(212), shrink: 0, margin: Insets.only(right: Length.px(8)));
  static const BoxStyle _grow = BoxStyle(grow: 1);
  static const BoxStyle _field = BoxStyle(width: Length.px(220), maxWidth: Length.full);

  @override
  void initState() => _stands();

  @override
  void didUpdateWidget(FileHeader oldWidget) {
    if (oldWidget.file.key == widget.file.key) return;
    _edits = _Edits.nothing;
    _stands();
  }

  void _stands() {
    final Editor editor = widget.file.editor;
    editor.window.afterBuild(editor.nameStands);
  }

  @override
  Widget build(BuildContext context) {
    final FileContext file = widget.file;
    final Editor editor = file.editor;
    final Widget? tabs = _tabs(file);
    final bool line = widget.ownLine && tabs != null;
    final Widget name = StyledBox(tag: BoxTag.h1, styles: <BoxStyle>[_title, _grow], children: <Widget>[_name(file)]);
    final List<Widget> back = _back(editor);
    return StyledBox(styles: const <BoxStyle>[
      _column
    ], children: <Widget>[
      WorkBar.header(
        label: 'File',
        start: tabs == null || line ? back : <Widget>[StyledBox(styles: const <BoxStyle>[_lead], children: <Widget>[...back, name])],
        middle: tabs == null || line ? name : tabs,
        end: <Widget>[...editor.editorOf(file.kind).headerTools(file), if (editor.advanced) _code(file), FileMenu(file, beside: widget.beside, onChangeId: () => setState(() => _edits = _Edits.id))],
      ),
      if (line) WorkBar.header(middle: tabs),
    ]);
  }

  /// Back leads to the file before this one, on a phone to the list.
  List<Widget> _back(Editor editor) {
    final DocumentRoute? before = editor.before;
    if (editor.phone) {
      return <Widget>[IconButton(icon: ArcaneIcon.chevronLeft(size: IconSize.sm), size: ButtonSize.iconSm, tooltip: 'All files', semanticLabel: 'Back to the list', onPressed: () => editor.actions.showList(widget.file.kind))];
    }
    if (before == null) return const <Widget>[];
    final String name = editor.actions.nameOf(before.kind, before.documentId);
    return <Widget>[IconButton(icon: ArcaneIcon.chevronLeft(size: IconSize.sm), size: ButtonSize.iconSm, tooltip: 'Back to $name', onPressed: editor.actions.back)];
  }

  Widget _name(FileContext file) {
    final LibraryEntry? entry = fileEntry(file);
    final String name = fileName(file);
    return StyledBox(styles: const <BoxStyle>[
      _title
    ], children: <Widget>[
      if (entry == null) FileIcon(file.kind) else FileFace(entry),
      switch (_edits) {
        _Edits.nothing => _NameButton(name: name, onRename: _rename(file)),
        _Edits.name => StyledBox(styles: const <BoxStyle>[_field], children: <Widget>[WorkNameField(name: ownPart(file), returnTo: fileNameId, onDone: (String? next) => _named(file, next))]),
        _Edits.id => StyledBox(styles: const <BoxStyle>[_field], children: <Widget>[WorkNameField(name: file.id, label: 'Id', returnTo: fileNameId, onDone: (String? next) => unawaited(_identified(file, next)))]),
      },
    ]);
  }

  /// Where a press on the name leads: to the setting that holds it, or into a
  /// field right here when the id is the name. Null for one that stays.
  VoidCallback? _rename(FileContext file) {
    final String? path = namePathOf(file.kind);
    if (path != null) return () => file.editor.actions.openAt(file.kind, file.id, path);
    return canChangeId(file.kind) ? () => setState(() => _edits = _Edits.name) : null;
  }

  void _named(FileContext file, String? next) {
    setState(() => _edits = _Edits.nothing);
    if (next != null && next != ownPart(file)) unawaited(file.editor.actions.renameFile(file.kind, file.id, next));
  }

  Future<void> _identified(FileContext file, String? next) async {
    setState(() => _edits = _Edits.nothing);
    if (next == null || next.trim() == file.id) return;
    final String? refused = await file.editor.actions.changeId(file.kind, file.id, next.trim());
    if (refused != null) file.editor.toasts.say('Not renamed: $refused', tone: WorkTone.warning);
  }

  /// "Show code", with a dot while typed code waits to be used.
  Widget _code(FileContext file) {
    final Editor editor = file.editor;
    final DocumentRoute route = editor.file!;
    final bool shown = route.view == ViewMode.code || route.view == ViewMode.split;
    final bool waits = !shown && file.store.hasCodeDraft(file.kind, file.id);
    return _CodeButton(shown: shown, waits: waits, onPressed: () => editor.go(route.withView(shown ? ViewMode.visual : ViewMode.code), replace: true));
  }

  Widget? _tabs(FileContext file) {
    final Editor editor = file.editor;
    final DocumentRoute route = editor.file!;
    final List<PhoneTab> all = file.phone ? phoneTabs(file) : <PhoneTab>[for (final FileTab tab in formTabs(file)) (form: tab, dock: null)];
    if (all.length < 2) return null;
    // Code in place of the form is no page of a tab.
    final bool code = editor.advanced && (route.view == ViewMode.code || route.view == ViewMode.split && !widget.beside);
    final Map<String, int> errors = <String, int>{};
    for (final Diagnostic each in file.report.problems) {
      if (each.severity != DiagnosticSeverity.error) continue;
      if (tabAt(file, each.path) case final FileTab tab) errors[tab.slug] = (errors[tab.slug] ?? 0) + 1;
    }
    return WorkTabs<String>(
      id: 'file',
      label: 'Parts of ${fileName(file)}',
      selected: code ? null : phoneDock(file) ?? file.tab?.slug,
      tabs: <WorkTab<String>>[
        for (final PhoneTab tab in all)
          if (tab.dock case final DockTab dock)
            dockWorkTab(file, dock)
          else
            WorkTab<String>(tab.form!.slug, tab.form!.label, mark: switch (errors[tab.form!.slug]) { null => null, final int count => FaultCount(count) }),
      ],
      onSelected: (String slug) {
        // The code goes for a tab, except where both stand beside each other.
        final ViewMode view = route.view == ViewMode.split ? ViewMode.split : ViewMode.visual;
        editor.go(DocumentRoute(route.workspaceId, route.kind, route.documentId, view, slug), replace: true);
      },
    );
  }
}

/// The name of the file. F2 does what a press does.
class _NameButton extends StatelessWidget {
  const _NameButton({required this.name, required this.onRename});

  final String name;
  final VoidCallback? onRename;

  static const BoxStyle _box = BoxStyle(
    display: BoxDisplay.flex,
    align: BoxAlign.center,
    minWidth: Length.zero,
    height: Length.px(26),
    padding: Insets.symmetric(horizontal: Length.px(6)),
    corners: BoxCorners.all(Length.px(5)),
    weight: 600,
    fontSize: Length.px(13),
    outline: BoxLine.none,
  );

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    final VoidCallback? rename = onRename;
    return StyledBox(
      id: fileNameId,
      tag: rename == null ? BoxTag.span : BoxTag.button,
      tabIndex: rename == null ? -1 : null,
      title: rename == null ? name : 'Rename $name',
      onTap: rename,
      onKey: rename == null
          ? null
          : (KeyPress press) {
              if (press.key != BoxKey.f2) return false;
              rename();
              return true;
            },
      styles: <BoxStyle>[
        _box,
        BoxStyle(color: c.ink, on: <BoxOn>[
          if (rename != null) BoxOn(BoxWhen.hovered, BoxStyle(background: c.hover)),
          BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(2, c.ring), outlineGap: -2)),
          const BoxOn(BoxWhen.coarsePointer, BoxStyle(height: Length.px(44), minWidth: Length.px(44))),
        ]),
      ],
      children: <Widget>[HoleText(name)],
    );
  }
}

class _CodeButton extends StatelessWidget {
  const _CodeButton({required this.shown, required this.waits, required this.onPressed});

  final bool shown, waits;
  final VoidCallback onPressed;

  static const BoxStyle _box = BoxStyle(position: BoxPosition.relative, display: BoxDisplay.flex);
  static const BoxStyle _dot = BoxStyle(position: BoxPosition.absolute, top: Length.px(3), right: Length.px(3), width: Length.px(7), height: Length.px(7), corners: BoxCorners.all(Length.px(4)), catchesPointer: false);

  @override
  Widget build(BuildContext context) {
    return StyledBox(styles: const <BoxStyle>[
      _box
    ], children: <Widget>[
      WorkToolButton(WorkTool(shown ? 'Hide code' : waits ? 'Show code, which is not used yet' : 'Show code', id: 'show-code', icon: ArcaneIcon.braces, pressed: shown, onPressed: onPressed)),
      if (waits) StyledBox(semantics: BoxSemantics.decoration, styles: <BoxStyle>[_dot, BoxStyle(background: WorkColors.of(context).warning)]),
    ]);
  }
}

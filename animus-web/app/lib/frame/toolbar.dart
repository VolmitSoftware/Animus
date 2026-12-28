import 'dart:async';
import 'dart:math' as math;

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../logic/page/editor_mode.dart';
import '../logic/page/shortcuts.dart';
import '../logic/plural.dart';
import '../logic/words.dart';
import '../parts/firm.dart';
import '../state/editor_store.dart';
import '../state/server_hub.dart';
import 'editor_scope.dart';
import 'editor_theme.dart' show isDark;
import 'editor_view.dart';
import 'shortcut_keys.dart';
import 'workspace_menu.dart';

/// The ids of the buttons that show the list and the search window. Both give
/// the focus back to their button.
const String sideButtonId = 'side-button', searchButtonId = 'search-button';

/// The bar over everything.
class Toolbar extends StatelessWidget {
  const Toolbar({super.key});

  @override
  Widget build(BuildContext context) => Watch<_Facts>(
        read: _read,
        builder: (BuildContext context, Editor editor, _Facts now) => WorkBar(
          label: 'Editor',
          start: <Widget>[
            if (now.inside && !now.listFills)
              WorkToolButton(WorkTool(
                now.sideShown ? 'Hide list' : 'Show list',
                id: sideButtonId,
                icon: ArcaneIcon.panelLeft,
                shortcut: shortcutOf(editor, PageKey.sideColumn),
              )),
            if (!now.phone) _Mark(words: !now.narrow),
            const WorkspaceMenu(),
          ],
          middleMin: now.phone ? 0 : 200,
          middle: now.phone ? null : _Search(onPressed: () => _search(editor)),
          end: <Widget>[
            if (now.phone)
              WorkToolButton(WorkTool('Search files and settings', id: searchButtonId, icon: ArcaneIcon.search, onPressed: () => _search(editor)))
            else
              WorkChoice<EditorMode>(
                label: 'Mode',
                value: now.mode,
                options: const <WorkOption<EditorMode>>[WorkOption<EditorMode>(EditorMode.simple, 'Simple'), WorkOption<EditorMode>(EditorMode.advanced, 'Advanced')],
                onChanged: editor.view.setMode,
              ),
          ],
          tools: WorkTools(_tools(editor, now), more: 'More'),
        ),
      );

  static List<WorkTool> _tools(Editor editor, _Facts now) => <WorkTool>[
        if (now.inside) ...<WorkTool>[
          WorkTool(
            now.undo == null || now.undo!.isEmpty ? 'Undo' : 'Undo: ${capital(now.undo!)}',
            icon: ArcaneIcon.undo2,
            priority: now.narrow ? -1 : 2,
            shortcut: shortcutOf(editor, PageKey.undo),
            onPressed: () => unawaited(editor.actions.undo()),
            disabledBecause: now.undo == null ? 'Nothing to undo' : null,
          ),
          WorkTool(
            now.redo == null || now.redo!.isEmpty ? 'Redo' : 'Redo: ${capital(now.redo!)}',
            icon: ArcaneIcon.redo2,
            priority: now.narrow ? -1 : 2,
            shortcut: shortcutOf(editor, PageKey.redo),
            onPressed: () => unawaited(editor.actions.redo()),
            disabledBecause: now.redo == null ? 'Nothing to redo' : null,
          ),
        ],
        if (now.phone)
          WorkTool(
            'Advanced',
            icon: ArcaneIcon.slidersHorizontal,
            priority: -1,
            startsGroup: true,
            pressed: now.mode == EditorMode.advanced,
            onPressed: () => editor.view.setMode(now.mode == EditorMode.advanced ? EditorMode.simple : EditorMode.advanced),
          ),
        WorkTool(
          'Theme',
          icon: now.dark ? ArcaneIcon.moon : ArcaneIcon.sun,
          priority: now.narrow ? -1 : 1,
          startsGroup: now.inside && !now.phone,
          menu: <ArcaneMenuItem>[
            for (final ThemeChoice each in ThemeChoice.values)
              MenuItemRadio(label: each.label, group: 'theme', value: each.name, selected: now.theme == each, onChanged: (String _) => editor.view.setTheme(each)),
          ],
        ),
        if (now.phone) WorkTool('Shortcuts', icon: ArcaneIcon.keyboard, priority: -1, onPressed: () => editor.view.change(() => editor.view.shortcuts = true)),
        if (now.inside && !now.phone)
          WorkTool(
            now.dock && now.dockShown ? 'Hide preview' : 'Show preview',
            icon: ArcaneIcon.panelRight,
            priority: 10,
            shortcut: shortcutOf(editor, PageKey.dock),
            onPressed: editor.actions.toggleDock,
            disabledBecause: now.dock ? null : (now.file ? 'Nothing to preview' : 'No file is open'),
          ),
        if (now.inside && !now.server) WorkTool('Export zip', icon: ArcaneIcon.download, words: true, priority: now.phone ? -1 : 5, startsGroup: true, onPressed: () => unawaited(editor.actions.exportZip())),
        if (now.server) WorkTool('Apply', semanticLabel: now.changes == 0 ? null : 'Apply ${countOf(now.changes, 'change')}', main: !now.compares, priority: 100, shortcut: shortcutOf(editor, PageKey.save), onPressed: () => unawaited(editor.actions.apply()), disabledBecause: now.rests),
      ];

  static void _search(Editor editor) => editor.view.change(() => editor.view.searching = true);

  static _Facts _read(Editor editor) {
    final EditorStore store = editor.store;
    final bool inside = editor.inWorkspace, server = inside && ServerHub.isServerWorkspace(store.workspace!.id);
    final int changes = server ? editor.session?.drafts.length ?? 0 : 0;
    return (
      inside: inside,
      server: server,
      listFills: editor.listFills,
      phone: editor.phone,
      narrow: editor.narrow,
      sideShown: editor.phone ? editor.view.sideDrawer : editor.view.sideOpen,
      dock: !editor.phone && editor.docks,
      file: editor.place == Place.file,
      // The page has its own main button then.
      compares: editor.comparing != null,
      dockShown: editor.narrow ? editor.view.dockDrawer : editor.view.dockOpen,
      undo: inside && store.canUndo ? store.undoLabel ?? '' : null,
      redo: inside && store.canRedo ? store.redoLabel ?? '' : null,
      mode: editor.view.mode,
      theme: editor.view.theme,
      dark: isDark(editor),
      changes: changes,
      rests: !server ? null : editor.actions.applyRests ?? (changes == 0 ? 'Nothing to apply' : null),
    );
  }
}

typedef _Facts = ({
  bool file,
  bool compares,
  bool inside,
  bool server,
  bool listFills,
  bool phone,
  bool narrow,
  bool sideShown,
  bool dock,
  bool dockShown,
  String? undo,
  String? redo,
  EditorMode mode,
  ThemeChoice theme,
  bool dark,
  int changes,
  String? rests,
});

/// The mark of the editor, which leads to Start.
class _Mark extends StatelessWidget {
  const _Mark({required this.words});

  final bool words;

  static const BoxStyle _box = BoxStyle(
    display: BoxDisplay.inlineFlex,
    align: BoxAlign.center,
    columnGap: Length.px(7),
    height: Length.px(28),
    padding: Insets.symmetric(horizontal: Length.px(6)),
    corners: BoxCorners.all(Length.px(5)),
    weight: 600,
    fontSize: Length.px(13),
    shrink: 0,
    decoration: TextDecoration.none,
  );

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    return StyledBox(
      tag: BoxTag.a,
      href: '#/',
      title: 'All workspaces',
      semantics: const BoxSemantics(label: 'Animus, all workspaces'),
      styles: <BoxStyle>[
        _box,
        BoxStyle(color: c.ink, on: <BoxOn>[
          BoxOn(BoxWhen.hovered, BoxStyle(background: c.hover)),
          BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(2, c.ring), outlineGap: -2)),
        ]),
      ],
      children: <Widget>[
        const Image(src: 'assets/brand/animus-mark.svg', alt: '', width: 20, height: 20),
        if (words) StyledBox.text('Animus', tag: BoxTag.span),
      ],
    );
  }
}

/// Opens the search window. It looks like the field that opens there, and
/// stands in the middle of the window whatever the page has beside it.
class _Search extends StatefulWidget {
  const _Search({required this.onPressed});

  final VoidCallback onPressed;

  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  static const String _placeId = 'search-place';
  static const double _width = 420;

  final List<VoidCallback> _stops = <VoidCallback>[];

  @override
  void didChangeDependencies() {
    final PageWindow window = PageWindow.of(context);
    dispose();
    _stops.addAll(<VoidCallback>[window.onSize(_placeId, _moved), window.onResize(_moved)]);
  }

  void _moved() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final VoidCallback stop in _stops) {
      stop();
    }
    _stops.clear();
  }

  /// The room beside the button that brings it to the middle of the window, as
  /// far as it fits.
  Insets _beside() {
    final PageWindow window = PageWindow.of(context);
    final BoxArea? place = window.areaOf(_placeId);
    if (place == null) return const Insets.all(Length.zero);
    final double off = window.width - place.left - place.right, free = math.max(0, place.width - _width);
    final Length room = Length.px(math.min(off.abs(), free).roundToDouble());
    return off > 0 ? Insets.only(left: room) : Insets.only(right: room);
  }

  static const BoxStyle _place = BoxStyle(display: BoxDisplay.flex, justify: BoxAlign.center, grow: 1, minWidth: Length.zero);
  static const BoxStyle _box = BoxStyle(
    display: BoxDisplay.flex,
    align: BoxAlign.center,
    columnGap: Length.px(8),
    width: Length.full,
    maxWidth: Length.px(_width),
    minWidth: Length.zero,
    height: Length.px(28),
    padding: Insets.symmetric(horizontal: Length.px(9)),
    corners: BoxCorners.all(Length.px(5)),
    cursor: BoxCursor.pointer,
  );
  static const BoxStyle _words = BoxStyle(grow: 1, minWidth: Length.zero, whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true, textAlign: TextAlign.start);

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    return StyledBox(id: _placeId, styles: const <BoxStyle>[
      _place
    ], moving: BoxStyle(padding: _beside()), children: <Widget>[
      StyledBox(
        id: searchButtonId,
        tag: BoxTag.button,
        onTap: widget.onPressed,
        semantics: const BoxSemantics(label: 'Search files and settings'),
        styles: <BoxStyle>[
          _box,
          BoxStyle(background: c.editor, color: c.muted, border: BoxLines.all(BoxLine(1, c.border)), on: <BoxOn>[
            BoxOn(BoxWhen.hovered, BoxStyle(color: c.ink)),
            BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(2, c.ring), outlineGap: -1)),
          ]),
        ],
        children: <Widget>[
          const Firm(Icon.catalogue(ArcaneIcon.search, size: IconSize.sm)),
          StyledBox.text('Search files and settings', tag: BoxTag.span, styles: const <BoxStyle>[_words]),
          WorkKeys(shortcutOf(EditorScope.of(context), PageKey.search).words(context)),
        ],
      ),
    ]);
  }
}

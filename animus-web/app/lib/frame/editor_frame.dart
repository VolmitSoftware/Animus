import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../screens/cast/many.dart';
import '../screens/import/import_screen.dart';
import '../screens/overview/overview_screen.dart';
import '../screens/pair/pair_screen.dart';
import '../screens/server/compare_screen.dart';
import '../screens/start/start_screen.dart';
import '../screens/town/town_dock.dart';
import '../screens/town/town_screen.dart';
import '../state/document_loader.dart' show LoadProgress;
import '../state/live_session.dart';
import '../state/workspace_route.dart';
import 'dock.dart';
import 'editor_actions.dart';
import 'editor_scope.dart';
import 'file/file_screen.dart';
import 'footer.dart';
import 'missing.dart';
import 'notices.dart';
import 'side_column.dart';
import 'toolbar.dart';

/// Where everything on the page stands: the toolbar, the strip, the side
/// column, the work, the dock and the footer.
class EditorFrame extends StatelessWidget {
  const EditorFrame({super.key});

  static const double _sideWidth = 280, _sideNarrow = 240, _dockWidth = 340;

  @override
  Widget build(BuildContext context) => Watch<_Facts>(
        read: _read,
        builder: (BuildContext context, Editor editor, _Facts now) => WorkFrame(
          toolbar: const StyledBox(children: <Widget>[SkipLink(), Toolbar()]),
          progress: const _Progress(),
          notice: const Notices(),
          side: !now.inside || now.listFills
              ? null
              : WorkPane(
                  label: 'Files',
                  width: now.narrow ? _sideNarrow : _sideWidth,
                  min: 220,
                  max: 480,
                  coversBelow: phoneWidth,
                  open: now.sideOpen,
                  drawer: now.sideDrawer,
                  onDrawer: (bool open) => editor.view.change(() => editor.view.sideDrawer = open),
                  opener: sideButtonId,
                  child: const SideColumn(),
                ),
          dock: !now.docks
              ? null
              : WorkPane(
                  label: 'Preview and problems',
                  width: _dockWidth,
                  min: 280,
                  max: 560,
                  asTab: true,
                  tabBelow: phoneWidth,
                  coversBelow: dockWidth - 1,
                  open: now.dockOpen,
                  drawer: now.dockDrawer,
                  onDrawer: (bool open) => editor.view.change(() => editor.view.dockDrawer = open),
                  child: now.town ? const TownDock() : const Dock(),
                ),
          content: const _Content(),
          footer: const Footer(),
        ),
      );

  static _Facts _read(Editor editor) => (
        docks: editor.docks,
        town: editor.place == Place.town,
        inside: editor.inWorkspace,
        listFills: editor.listFills,
        phone: editor.phone,
        narrow: editor.narrow,
        sideOpen: editor.view.sideOpen,
        dockOpen: editor.view.dockOpen,
        sideDrawer: editor.view.sideDrawer,
        dockDrawer: editor.view.dockDrawer,
      );
}

typedef _Facts = ({bool docks, bool town, bool inside, bool listFills, bool phone, bool narrow, bool sideOpen, bool dockOpen, bool sideDrawer, bool dockDrawer});

/// The work itself. Another workspace or another place fades in.
class _Content extends StatelessWidget {
  const _Content();

  static const BoxStyle _box = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minWidth: Length.zero, minHeight: Length.zero, outline: BoxLine.none);

  @override
  Widget build(BuildContext context) => Watch<_Shown>(
        read: _read,
        builder: (BuildContext context, Editor editor, _Shown now) => StyledBox(
          id: contentId,
          tabIndex: -1,
          styles: const <BoxStyle>[_box],
          children: <Widget>[
            WorkFade(
              show: (now.place, now.workspaceId, now.listFills),
              fills: true,
              child: now.listFills ? const SideColumn() : _screen(editor, now),
            ),
          ],
        ),
      );

  static Widget _screen(Editor editor, _Shown now) => switch (now.place) {
        Place.start => const StartScreen(),
        Place.pair => PairScreen(code: now.route is PairRoute && (now.route! as PairRoute).code.isNotEmpty ? (now.route! as PairRoute).code : null, serverId: (now.route as PairRoute?)?.serverId),
        Place.import => ImportScreen(workspaceId: now.workspaceId),
        Place.missing => const MissingPage(),
        Place.overview => const OverviewScreen(),
        Place.compare => CompareScreen(fileKey: now.compare!),
        Place.many => ManyScreen(ids: now.picked.ids),
        Place.town => TownScreen(at: (now.route as TownRoute?)?.at),
        Place.file => const FileScreen(),
      };

  static _Shown _read(Editor editor) {
    final Place place = editor.place;
    return (
      place: place,
      workspaceId: editor.route.workspaceIdOrNull,
      listFills: editor.listFills,
      route: place == Place.pair || place == Place.town ? editor.route : null,
      compare: place == Place.compare ? editor.comparing : null,
      picked: _Picked(place == Place.many ? editor.view.picked.toList() : const <String>[]),
    );
  }
}

typedef _Shown = ({Place place, String? workspaceId, bool listFills, EditorRoute? route, String? compare, _Picked picked});

/// The picked NPCs, equal while they are the same ones.
final class _Picked {
  const _Picked(this.ids);

  final List<String> ids;

  @override
  bool operator ==(Object other) => other is _Picked && other.ids.length == ids.length && ids.indexed.every(((int, String) each) => other.ids[each.$1] == each.$2);

  @override
  int get hashCode => Object.hashAll(ids);
}

/// The line under the toolbar while files are read or sent.
class _Progress extends StatelessWidget {
  const _Progress();

  @override
  Widget build(BuildContext context) => Watch<(String?, double?)>(
        read: (Editor editor) {
          if (editor.view.reading != null) return ('Reading files', null);
          final LiveSession? session = editor.session;
          if (session == null) return (null, null);
          if (session.busy == 'Applying' || session.busy == 'Undoing') return (session.busy, null);
          final LoadProgress? loading = session.loading;
          return loading == null || !loading.running || loading.total < 2 ? (null, null) : ('Reading files', loading.done / loading.total);
        },
        builder: (BuildContext context, Editor editor, (String?, double?) now) => now.$1 == null ? const StyledBox() : WorkProgress(now.$1!, share: now.$2),
      );
}

/// The first stop of the Tab key: it leads past the bars and the list.
class SkipLink extends StatelessWidget {
  const SkipLink({super.key});

  static const BoxStyle _hidden = BoxStyle(position: BoxPosition.absolute, left: Length.px(6), top: Length.px(4), layer: 60, height: Length.px(30), padding: Insets.symmetric(horizontal: Length.px(12)), corners: BoxCorners.all(Length.px(5)), opacity: 0, catchesPointer: false);

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    return StyledBox(
      tag: BoxTag.button,
      onTap: () => EditorScope.of(context).window.moveFocus(const <String>[contentId], 1),
      styles: <BoxStyle>[
        _hidden,
        BoxStyle(
          background: c.accent,
          color: c.onAccent,
          on: <BoxOn>[BoxOn(BoxWhen.focused, BoxStyle(opacity: 1, catchesPointer: true, outline: BoxLine(2, c.ring), outlineGap: 2))],
        ),
      ],
      children: const <Widget>[TextRun('Skip to content')],
    );
  }
}

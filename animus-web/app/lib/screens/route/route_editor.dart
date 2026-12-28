import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/page/setting_index.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../logic/npc/route_usage.dart';
import 'point_form.dart';
import 'route_map.dart';
import 'route_rows.dart';
import 'route_settings.dart';
import 'route_stage.dart';
import 'route_tools.dart';

/// A route that more than one NPC can walk.
final class RouteEditor extends FileEditor {
  const RouteEditor();

  @override
  List<FileTab> tabs(FileContext file) => const <FileTab>[
        FileTab('route', 'Map', fills: true),
      ];

  @override
  List<DockTab> dock(FileContext file) => const <DockTab>[
        DockTab('point', 'Point'),
        DockTab('3d', '3D'),
      ];

  @override
  List<SettingEntry> get settings => _settings;

  static final List<SettingEntry> _settings = routeEntries(r'$', 'route');

  @override
  List<Widget> headerTools(FileContext file) => <Widget>[RouteUsers(file)];

  @override
  Widget body(FileContext file, String tab) => RouteBody(file);

  @override
  Widget dockBody(FileContext file, String dockTab) => dockTab == '3d' ? RouteStage(file) : PickedPoint(file);
}

/// Tools, map, points and settings of a route file.
class RouteBody extends StatelessWidget {
  const RouteBody(this.file, {super.key});

  final FileContext file;

  static const BoxStyle _fill = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minWidth: Length.zero, minHeight: Length.zero);

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[
        _fill
      ], children: <Widget>[
        RouteTools(file),
        WorkSplit(
          label: 'Map',
          rows: true,
          size: file.phone ? 280 : 360,
          min: 180,
          max: 900,
          first: RouteMap(file),
          second: WorkScroll(id: 'route-list', maxWidth: 760, child: StyledBox(children: <Widget>[RouteRows(file), RouteSettings(file, named: file.phone)])),
        ),
      ]);
}

/// "Used by Guard +1", which opens them.
class RouteUsers extends StatelessWidget {
  const RouteUsers(this.file, {super.key});

  final FileContext file;

  @override
  Widget build(BuildContext context) => Watch<String>(
        read: (Editor editor) => routeUsers(editor.store.workspace?.documents ?? const <AnimusDocument>[], file.id).map((AnimusDocument each) => each.id).join('\n'),
        also: file.key,
        builder: (BuildContext context, Editor editor, String now) {
          final List<String> users = now.isEmpty ? const <String>[] : now.split('\n');
          return UsedBy(<(DocumentKind, String)>[for (final String id in users) (DocumentKind.npc, id)], tab: 'movement');
        },
      );
}

/// Who uses the open file, in its header.
class UsedBy extends StatelessWidget {
  const UsedBy(this.users, {this.tab, super.key});

  final List<(DocumentKind, String)> users;

  /// The tab to open there.
  final String? tab;

  @override
  Widget build(BuildContext context) {
    if (users.isEmpty) return const StyledBox();
    final Editor editor = EditorScope.of(context);
    String name((DocumentKind, String) user) => editor.actions.nameOf(user.$1, user.$2);
    void open((DocumentKind, String) user) => editor.actions.open(user.$1, user.$2, tab: tab);
    final String first = 'Used by ${name(users.first)}';
    // On a phone the width is for the name of the file.
    final bool phone = editor.phone;
    final ArcaneGlyph icon = ArcaneIcon.users(size: IconSize.sm);
    if (users.length == 1) {
      return phone ? IconButton(icon: icon, tooltip: first, size: ButtonSize.iconSm, onPressed: () => open(users.first)) : Button.ghost(label: first, size: ButtonSize.sm, onPressed: () => open(users.first));
    }
    final String all = '$first +${users.length - 1}';
    return ArcaneDropdownMenu(
      trigger: phone ? IconButton(icon: icon, tooltip: all, size: ButtonSize.iconSm) : Button.ghost(label: all, size: ButtonSize.sm),
      items: <ArcaneMenuItem>[for (final (DocumentKind, String) user in users) MenuItemAction(label: name(user), onSelect: () => open(user))],
    );
  }
}

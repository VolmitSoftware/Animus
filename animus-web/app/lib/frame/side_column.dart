import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../logic/plural.dart';
import '../screens/cast/cast_panel.dart';
import '../screens/server/server_panel.dart';
import 'editor_scope.dart';
import 'editor_view.dart';
import 'library/library_panel.dart';

/// The column at the left: the NPCs, every other file, and what differs from
/// the server. On a phone it is the page at the address of a list.
class SideColumn extends StatelessWidget {
  const SideColumn({super.key});

  static const BoxStyle _fill = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minHeight: Length.zero, minWidth: Length.zero);

  @override
  Widget build(BuildContext context) => Watch<(SideTab, int)>(
        read: (Editor editor) => (editor.view.side, editor.session?.drafts.length ?? 0),
        builder: (BuildContext context, Editor editor, (SideTab, int) now) => StyledBox(styles: const <BoxStyle>[
          _fill
        ], children: <Widget>[
          WorkBar.header(
            label: 'Lists',
            middle: WorkTabs<SideTab>(
              id: 'side',
              label: 'Lists',
              fills: true,
              height: WorkSize.header,
              selected: now.$1,
              tabs: <WorkTab<SideTab>>[
                for (final SideTab each in SideTab.values)
                  WorkTab<SideTab>(each, each.label, mark: each == SideTab.server && now.$2 > 0 ? WorkCount(now.$2, tone: WorkTone.accent, label: '${countOf(now.$2, 'file')} not applied') : null),
              ],
              // A press on Library again goes back to its kinds.
              onSelected: (SideTab tab) => editor.actions.showSide(tab, list: tab == SideTab.library && now.$1 != SideTab.library ? editor.view.list : null),
            ),
          ),
          WorkTabPanel(
            tabs: 'side',
            label: now.$1.label,
            child: WorkFade(
              show: now.$1,
              fills: true,
              child: switch (now.$1) {
                SideTab.npcs => const CastPanel(),
                SideTab.library => const LibraryPanel(),
                SideTab.server => const ServerPanel(),
              },
            ),
          ),
        ]),
      );
}

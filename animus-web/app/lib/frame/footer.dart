import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../logic/page/connection_words.dart';
import '../logic/page/save_line.dart';
import '../logic/plural.dart';
import '../mcp/program_access.dart';
import '../parts/mono.dart';
import '../state/live_session.dart';
import '../state/server_hub.dart';
import '../state/workspace_repository.dart';
import '../state/workspace_route.dart';
import 'editor_scope.dart';
import 'file/file_editor.dart';

/// The quiet state of the page: which file it is, whether it is kept, how
/// the server stands. Nothing in it asks for an act.
class Footer extends StatelessWidget {
  const Footer({super.key});

  @override
  Widget build(BuildContext context) => Watch<_Facts>(
        read: _read,
        builder: (BuildContext context, Editor editor, _Facts now) => WorkBar.footer(
          label: 'State',
          // The start of a bar keeps its width, and an address may be long.
          middle: StyledBox(styles: const <BoxStyle>[_quiet], children: <Widget>[
            if (now.servers > 0) StyledBox.text(countOf(now.servers, 'server'), tag: BoxTag.span),
            if (now.workspaces > 0) StyledBox.text(countOf(now.workspaces, 'workspace'), tag: BoxTag.span),
            // The state stands first, so a longer address moves nothing.
            if (now.line case final SaveLine line) _State(line, tip: now.kept ? null : 'The browser may clear it when space runs out'),
            if (now.path case final String path when !now.phone) _Address(path),
            if (now.preview case final String preview) FooterButton(preview, onPressed: editor.actions.showServer),
          ]),
          end: <Widget>[
            if (now.link case (final String words, final WorkTone tone)) FooterButton(words, tone: tone, label: 'Connection: $words', onPressed: editor.actions.overview),
            if (now.problems case (final String words, _) when !now.docks) StyledBox.text(words, tag: BoxTag.span),
            if (now.problems case (final String words, final WorkTone tone) when now.docks) FooterButton(words, tone: tone == WorkTone.neutral ? null : tone, onPressed: () => editor.actions.showDock(problemsTab.id)),
            if (now.keys) FooterButton.icon('Shortcuts', ArcaneIcon.keyboard, onPressed: () => editor.view.change(() => editor.view.shortcuts = true)),
            if (now.inside) const ProgramAccess(),
          ],
        ),
      );

  static const BoxStyle _quiet = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, grow: 1, columnGap: Length.px(12), minWidth: Length.zero);

  static _Facts _read(Editor editor) {
    final LiveSession? session = editor.session;
    final bool inside = editor.inWorkspace, start = editor.route is HomeRoute;
    final FileContext? file = editor.place == Place.file && !editor.listFills ? editor.open.context : null;
    final (String, WorkTone)? link = inside && session != null ? serverState(editor.hub.link(session.serverId)) : null;
    return (
      servers: start ? editor.hub.servers.length : 0,
      workspaces: start ? editor.store.workspaces.where((WorkspaceSummary each) => !ServerHub.isServerWorkspace(each.id)).length : 0,
      path: file?.document.path,
      line: inside ? editor.moments.line(session) : null,
      kept: editor.services.keptForGood,
      preview: inside && (session?.preview?.running ?? false) ? previewLine(session!.preview!.expiresAt) : null,
      link: link,
      // Typed code that waits is not in the count.
      problems: file == null || editor.store.hasCodeDraft(file.kind, file.id)
          ? null
          : (
              file.report.line,
              file.report.errors > 0
                  ? WorkTone.problem
                  : file.report.warnings > 0
                      ? WorkTone.warning
                      : WorkTone.neutral
            ),
      docks: editor.phone || editor.docks,
      keys: editor.window.hovers,
      phone: editor.phone,
      inside: inside,
    );
  }
}

typedef _Facts = ({int servers, int workspaces, String? path, SaveLine? line, bool kept, String? preview, (String, WorkTone)? link, (String, WorkTone)? problems, bool docks, bool keys, bool phone, bool inside});

class _Address extends StatelessWidget {
  const _Address(this.path);

  final String path;

  static const BoxStyle _box = BoxStyle(whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true, minWidth: Length.zero, shrink: 1);

  @override
  Widget build(BuildContext context) => StyledBox.text(path, tag: BoxTag.span, title: path, styles: <BoxStyle>[monoOf(WorkColors.of(context)), _box]);
}

/// Told to a screen reader when it changes.
class _State extends StatelessWidget {
  const _State(this.line, {this.tip});

  final SaveLine line;
  final String? tip;

  static const BoxStyle _box = BoxStyle(whiteSpace: WhiteSpace.nowrap, shrink: 0, minWidth: Length.px(124));

  @override
  Widget build(BuildContext context) => StyledBox.text(
        line.text,
        tag: BoxTag.span,
        title: tip,
        semantics: const BoxSemantics(role: BoxRole.status),
        styles: <BoxStyle>[_box, if (line.tone == WorkTone.problem) BoxStyle(color: WorkColors.of(context).problem)],
      );
}

/// Words in the footer that lead somewhere.
class FooterButton extends StatelessWidget {
  const FooterButton(this.words, {this.tone, this.label, required this.onPressed, super.key}) : icon = null;

  const FooterButton.icon(this.words, this.icon, {required this.onPressed, super.key})
      : tone = null,
        label = null;

  final String words;

  /// Draws a dot of this tone before the words.
  final WorkTone? tone;

  /// What a screen reader says in place of [words].
  final String? label;
  final IconData? icon;
  final VoidCallback onPressed;

  static const BoxStyle _box = BoxStyle(
    display: BoxDisplay.inlineFlex,
    align: BoxAlign.center,
    columnGap: Length.px(6),
    height: Length.px(20),
    padding: Insets.symmetric(horizontal: Length.px(6)),
    corners: BoxCorners.all(Length.px(4)),
    whiteSpace: WhiteSpace.nowrap,
    cursor: BoxCursor.pointer,
    shrink: 0,
  );
  static const BoxStyle _dot = BoxStyle(display: BoxDisplay.block, width: Length.px(7), height: Length.px(7), corners: BoxCorners.round);

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    return StyledBox(
      tag: BoxTag.button,
      onTap: onPressed,
      title: icon == null ? null : words,
      semantics: BoxSemantics(label: icon == null ? label : words),
      styles: <BoxStyle>[
        _box,
        BoxStyle(color: c.muted, on: <BoxOn>[
          BoxOn(BoxWhen.hovered, BoxStyle(background: c.hover, color: c.ink)),
          BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(2, c.ring), outlineGap: -2)),
          const BoxOn(BoxWhen.coarsePointer, BoxStyle(height: Length.px(44), minWidth: Length.px(44))),
        ]),
      ],
      children: <Widget>[
        if (tone case final WorkTone tone) StyledBox(tag: BoxTag.span, semantics: BoxSemantics.decoration, styles: <BoxStyle>[_dot, BoxStyle(background: c.inkOf(tone))]),
        if (icon case final IconData icon) Icon.catalogue(icon, size: IconSize.xs) else StyledBox.text(words, tag: BoxTag.span),
      ],
    );
  }
}

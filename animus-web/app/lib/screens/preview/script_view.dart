import 'dart:math' as math;

import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/editor_scope.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/behavior_facts.dart' show samplePlayerUuid;
import '../../logic/offline/stage_event.dart';
import '../../model/document_kind.dart';
import '../../parts/gui/chat_answers.dart';
import '../../parts/gui/chat_line.dart';
import '../../parts/gui/hud_view.dart';
import '../../parts/gui/tried_window.dart' show windowsOf;
import '../../parts/stage/playback.dart';
import '../../parts/stage/stage_frame.dart';
import 'npc_script.dart';
import 'npc_subject.dart';
import 'script_play.dart';

/// The window that a click has open: a menu, a shop or a chest. [json] is null
/// for one that the workspace does not have.
typedef ScriptWindow = ({StageEvent event, DocumentKind kind, String id, JsonMap? json});

ScriptWindow? windowOf(Editor editor, ScriptPlay play) {
  final StageEvent? event = play.open;
  final DocumentKind? kind = switch (event?.values['kind']) {
    'shop' => DocumentKind.shop,
    'menu' => DocumentKind.menu,
    'inventory' => DocumentKind.inventory,
    _ => null,
  };
  if (event == null || kind == null) return null;
  final String id = '${event.values['id']}';
  return (event: event, kind: kind, id: id, json: event.values['window'] as JsonMap? ?? windowsOf(editor)(kind, id));
}

/// The boss bar of [npc] with the titles, bars and the action bar of what a
/// click does.
class ScriptHud extends StatelessWidget {
  const ScriptHud(this.play, this.npc, {super.key});

  final ScriptPlay play;
  final NpcSubject npc;

  @override
  Widget build(BuildContext context) => HudView(events: () => <StageEvent>[?play.barOf(npc), ...?play.now?.events], clock: play.clock, player: samplePlayerUuid, top: StageFrame.coveredTop(PageWindow.of(context)));
}

/// The time line of what a click does, and what the player reads of it.
class ScriptRow extends StatelessWidget {
  const ScriptRow(this.play, {required this.phone, super.key});

  final ScriptPlay play;
  final bool phone;

  /// The lines that stay, and how high one is, so that the picture keeps its
  /// size while they come.
  static const int _most = 3;
  static const double _line = 30, _answers = 38;

  static const BoxStyle _list = BoxStyle(
    display: BoxDisplay.flex,
    direction: FlexDirection.column,
    justify: BoxAlign.end,
    minWidth: Length.zero,
    maxHeight: Length.px(160),
    overflowY: BoxOverflow.auto,
  );

  @override
  Widget build(BuildContext context) {
    final NpcScript script = play.now!;
    final double room = math.min(script.lines.length, _most) * _line + (script.question == null ? 0 : _answers);
    return StyledBox(
      children: <Widget>[
        if (script.length > 0) PlayRow(play.clock, id: 'npc-script'),
        if (room > 0)
          AtTick<(int, bool)>(
            play.clock,
            read: (Playback clock) => (script.lines.where((ScriptLine line) => line.tick <= clock.tick).length, (script.question?.tick ?? double.infinity) <= clock.tick),
            builder: (BuildContext context, (int, bool) now) => StyledBox(
              semantics: const BoxSemantics(role: BoxRole.log, label: 'What happened', live: BoxLive.polite),
              styles: <BoxStyle>[_list, BoxStyle(minHeight: Length.px(room))],
              children: <Widget>[
                for (int at = math.max(0, now.$1 - _most); at < now.$1; at++)
                  ChatLine(key: ValueKey<int>(at), name: script.lines[at].label, words: script.lines[at].words, quiet: !script.lines[at].spoken),
                if (now.$2) ChatAnswers(script.options, stacked: phone, onAnswer: play.answer),
              ],
            ),
          ),
      ],
    );
  }
}

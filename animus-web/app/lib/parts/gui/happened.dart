import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/editor_scope.dart';
import '../../logic/gui/play/event_words.dart';
import '../../logic/offline/stage_event.dart';
import 'chat_line.dart';

/// What the last clicks did, the newest at the foot.
class Happened extends StatelessWidget {
  const Happened(this.events, {this.most = 8, super.key});

  final List<StageEvent> events;

  /// How many lines stay.
  final int most;
  static const BoxStyle _list = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, width: Length.full, minWidth: Length.zero);

  @override
  Widget build(BuildContext context) {
    final Editor editor = EditorScope.of(context);
    final List<(int, EventWords)> lines = <(int, EventWords)>[
      for (final (int at, StageEvent event) in events.indexed)
        if (eventWords(event, editor.actions.nameOf) case final EventWords words) (at, words),
    ];
    return StyledBox(
      semantics: const BoxSemantics(role: BoxRole.log, label: 'What happened', live: BoxLive.polite),
      styles: const <BoxStyle>[_list],
      children: <Widget>[
        for (final (int at, EventWords line) in lines.skip(lines.length > most ? lines.length - most : 0))
          ChatLine(key: ValueKey<int>(at), name: line.label, words: line.words, quiet: !line.spoken),
      ],
    );
  }
}

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/window_item.dart';
import '../../logic/inspect/behavior_facts.dart' show samplePlayerName;
import '../../logic/quest/quest_journal.dart';
import '../../logic/quest/quest_model.dart';
import '../../logic/quest/quest_visit.dart';
import '../../mc/gui/screen/screen_sheet.dart' show ScreenItem;
import '../../model/document_kind.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/gui/chat_answers.dart';
import '../../parts/gui/chat_line.dart';
import '../../parts/gui/chest_window.dart';
import '../../parts/items/item_icon.dart';
import '../../parts/pick/pick_field.dart';
import '../../state/editor_store.dart';
import 'quest_names.dart';

/// A quest as a player goes through it: what the chat says, each objective
/// with a button that does it, and the journal.
class QuestPreview extends StatefulWidget {
  const QuestPreview(this.file, {super.key});

  final FileContext file;

  @override
  State<QuestPreview> createState() => _QuestPreviewState();
}

class _QuestPreviewState extends State<QuestPreview> {
  /// What the player did. It is done again with every edit of the quest.
  List<QuestMove> _moves = const <QuestMove>[QuestMove.accept()];

  /// The tab of the journal that was pressed. Without a press it is the one
  /// with the quest.
  bool? _finishedTab;

  static const Insets _side = Insets.symmetric(horizontal: Length.px(12));
  static const BoxStyle _heading = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(4))),
      _window = BoxStyle(
        padding: _side,
        on: <BoxOn>[BoxOn(BoxWhen.atMost(WorkSize.narrow), BoxStyle(padding: Insets.zero))],
      );
  static const BoxStyle _column = BoxStyle(
    display: BoxDisplay.flex,
    direction: FlexDirection.column,
    rowGap: Length.px(8),
    padding: Insets.symmetric(vertical: Length.px(8)),
    minWidth: Length.zero,
  );
  static const BoxStyle _todo = BoxStyle(
    display: BoxDisplay.flex,
    align: BoxAlign.center,
    columnGap: Length.px(12),
    minHeight: Length.px(32),
    padding: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(2)),
    on: <BoxOn>[BoxOn(BoxWhen.coarsePointer, BoxStyle(minHeight: Length.px(48)))],
  );
  static const BoxStyle _what = BoxStyle(grow: 1, basis: Length.zero, minWidth: Length.zero, wordBreaking: WordBreaking.breakWord);

  static const List<Object?> _answers = <Object?>[
    <String, Object?>{'id': 'accept', 'text': 'Accept'},
    <String, Object?>{'id': 'decline', 'text': 'Decline'},
  ];

  @override
  Widget build(BuildContext context) => Watch<(int,)>(
    // The names of the NPCs.
    read: (Editor editor) => (editor.store.libraryRevisionOf(DocumentKind.npc),),
    also: (widget.file, _moves, _finishedTab),
    builder: (BuildContext context, Editor editor, (int,) now) => _picture(editor, asMap(widget.file.at(r'$'))),
  );

  void _go(QuestMove move, {bool anew = false}) => setState(() {
    _moves = <QuestMove>[if (!anew) ..._moves, move];
    _finishedTab = null;
  });

  Widget _picture(Editor editor, JsonMap quest) {
    final FileContext file = widget.file;
    String nameOf(String id) => npcNameIn(file, id);
    final bool offers = asList(quest['givers']).isNotEmpty;
    final QuestVisit visit = QuestVisit(quest, _moves, nameOf: nameOf, player: samplePlayerName);
    return WorkScroll(
      child: StyledBox(
        children: <Widget>[
          StyledBox(
            tag: BoxTag.section,
            styles: const <BoxStyle>[_column],
            children: <Widget>[
              const StyledBox(styles: <BoxStyle>[_heading], children: <Widget>[WorkHeading('In the chat')]),
              StyledBox(
                semantics: const BoxSemantics(role: BoxRole.list, label: 'Chat', live: BoxLive.polite),
                children: <Widget>[
                  if (!offers) const ChatLine(words: 'No giver: starts by command or behavior', quiet: true),
                  for (final (int at, QuestLine line) in visit.lines.indexed) ...<Widget>[
                    StyledBox(
                      semantics: const BoxSemantics(role: BoxRole.listItem),
                      children: <Widget>[_line(line)],
                    ),
                    // The question is the name of the quest and what the giver says.
                    if (offers && at == 1 && _moves.first is! QuestStageMove) _offer(editor),
                  ],
                ],
              ),
              _next(quest, visit, nameOf),
            ],
          ),
          StyledBox(
            tag: BoxTag.section,
            styles: const <BoxStyle>[_column],
            children: <Widget>[
              const StyledBox(styles: <BoxStyle>[_heading], children: <Widget>[WorkHeading('In /quests')]),
              WorkProperties(children: <Widget>[_shown(quest, visit)]),
              StyledBox(styles: const <BoxStyle>[_window], children: <Widget>[_journal(quest, visit, nameOf)]),
            ],
          ),
        ],
      ),
    );
  }

  Widget _offer(Editor editor) =>
      ChatAnswers(_answers, stacked: editor.phone, onAnswer: (int at) => _go(at == 0 ? const QuestMove.accept() : const QuestMove.decline(), anew: true));

  static Widget _line(QuestLine line) => switch (line.kind) {
    QuestSays.chat => ChatLine(words: line.text),
    QuestSays.actionBar => ChatLine(name: 'Action bar', words: line.text),
    QuestSays.note => ChatLine(words: line.text, quiet: true, icon: line.item == null ? null : _icon(line.item!)),
  };

  static Widget _icon(WindowItem item) {
    final ScreenItem look = ScreenItem.of(item.id, components: item.components);
    return ItemIcon(item.id, glint: look.glint, dye: look.dye);
  }

  /// What the player can do now.
  Widget _next(JsonMap quest, QuestVisit visit, String Function(String id) nameOf) {
    Widget row(String words, String act, VoidCallback? onPressed) => StyledBox(
      styles: const <BoxStyle>[_todo],
      children: <Widget>[
        StyledBox.text(words, styles: const <BoxStyle>[_what]),
        Button.outline(label: act, semanticLabel: '$act: $words', size: ButtonSize.sm, onPressed: onPressed),
      ],
    );
    final List<int> open = visit.open;
    return StyledBox(
      children: switch (visit.point) {
        QuestAtStage(:final int stage) => <Widget>[
          for (final (int at, Object? objective) in asList(asMap(asList(quest['stages'])[stage])['objectives']).indexed)
            row(objectiveLine(asMap(objective), npcName: nameOf), 'Done', open.contains(at) ? () => _go(QuestMove.done(at)) : null),
        ],
        QuestReady() => <Widget>[row('Return to ${nameOf(asString(quest['turnIn']) ?? '')}', 'Done', () => _go(const QuestMove.turnIn()))],
        QuestFinished() => <Widget>[row('Finished', 'Again', () => _go(const QuestMove.accept(), anew: true))],
        null when asList(quest['givers']).isEmpty => <Widget>[row('Not on it', 'Start', () => _go(const QuestMove.accept(), anew: true))],
        null => const <Widget>[],
      },
    );
  }

  Widget _shown(JsonMap quest, QuestVisit visit) {
    final int stages = asList(quest['stages']).length;
    final bool returns = asString(quest['turnIn'])?.isNotEmpty ?? false;
    final int end = stages + 1;
    return WorkProperty(
      label: 'Stage',
      tip: widget.file.advanced
          ? 'Behaviors read the stage with ${questStageExpression(widget.file.id)}: 0 before it starts, 1 to $stages while a stage runs, ${stages + 1} once finished.'
          : null,
      control: ChoiceField<int>(
        label: 'Stage',
        beside: false,
        value: switch (visit.point) {
          QuestAtStage(:final int stage) => stage,
          QuestReady() => stages,
          QuestFinished() => end,
          null => -1,
        },
        options: <Pick<int>>[
          const Pick<int>(-1, 'Not on it'),
          for (int stage = 0; stage < stages; stage++) Pick<int>(stage, '${stage + 1} of $stages'),
          if (returns) Pick<int>(stages, 'Return'),
          Pick<int>(end, 'Finished'),
        ],
        onChanged: (int next) => _go(next < 0 ? const QuestMove.decline() : QuestMove.stage(next), anew: true),
      ),
    );
  }

  Widget _journal(JsonMap quest, QuestVisit visit, String Function(String id) nameOf) {
    final bool done = visit.point is QuestFinished, finished = _finishedTab ?? done;
    return ChestWindow(
      id: 'quest-journal',
      layout: journalWindow(
        visit.point == null || done != finished ? null : journalEntry(quest, point: visit.point!, npcName: nameOf),
        finished: finished,
      ),
      label: 'Quest journal',
      rests: 0,
      onSlot: (int slot) => switch (slot) {
        journalActive => setState(() => _finishedTab = false),
        journalFinished => setState(() => _finishedTab = true),
        _ => null,
      },
    );
  }
}

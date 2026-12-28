import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/npc/click_answers.dart';
import '../../logic/npc/mount_seat.dart';
import '../../logic/npc/npc_paths.dart' show npcLocalIdOf;
import '../../logic/npc/npc_tabs.dart' show shopModuleKey;
import '../../logic/words.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/fold_group.dart';
import '../../state/editor_store.dart' show StoreLibrary;
import '../../state/library.dart';

/// What answers one kind of click, in a few words.
final class ClickLine {
  const ClickLine(this.label, this.words, {this.detail, this.unheard, this.missing});

  final String label, words;

  /// The whole order in a sentence, when more than one thing answers.
  final String? detail;

  /// What never gets the click.
  final String? unheard;

  /// What it opens that the workspace does not have.
  final String? missing;

  @override
  bool operator ==(Object other) => other is ClickLine && other.label == label && other.words == words && other.detail == detail && other.unheard == unheard && other.missing == missing;

  @override
  int get hashCode => Object.hash(label, words, detail, unheard, missing);
}

const Map<String, DocumentKind> _windows = <String, DocumentKind>{'inventory': DocumentKind.inventory, 'menu': DocumentKind.menu, 'shop': DocumentKind.shop};

/// What a click does on the NPC [id] with the values [json].
List<ClickLine> clickLines(Editor editor, String id, JsonMap json) {
  String name(DocumentKind kind, String id) => editor.actions.nameOf(kind, id);
  if (asString(json['clickRedirect']) case final String target when target.isNotEmpty) {
    final LibraryEntry? npc = editor.store.library(DocumentKind.npc).where((LibraryEntry each) => each.summary.uuid == target || each.id == target).firstOrNull;
    return <ClickLine>[ClickLine('Any click', 'Goes to ${npc?.name ?? target}')];
  }
  final List<AnimusDocument> documents = editor.store.workspace?.documents ?? const <AnimusDocument>[];
  final String self = npcLocalIdOf(id);
  final Map<String, JsonMap> behaviors = <String, JsonMap>{
    for (final Object? each in asList(json['behaviors']))
      if (each is String && editor.store.document(DocumentKind.behavior, each)?.json is JsonMap) each: editor.store.document(DocumentKind.behavior, each)!.json! as JsonMap,
  };
  final Set<String> quests = <String>{
    for (final AnimusDocument each in documents)
      if (each.kind == DocumentKind.quest && questAsks(asMap(each.json), self)) name(DocumentKind.quest, each.id),
  };
  ClickLine line(String label, NpcClick click, JsonMap npc) {
    final ClickAnswers answers = clickAnswers(
      npc,
      click,
      behaviors: behaviors,
      behaviorName: (String id) => name(DocumentKind.behavior, id),
      shopName: (String id) => name(DocumentKind.shop, id),
      questNames: quests,
    );
    final StringBuffer words = StringBuffer();
    String? before;
    for (final String each in answers.answering) {
      if (answers.blocked.contains(each)) continue;
      // A quest takes the click only while it has something for the player.
      if (before != null) words.write(quests.contains(before) ? ', else ' : ', then ');
      words.write(each);
      before = each;
    }
    final List<String> unheard = answers.blocked;
    final JsonMap modules = asMap(npc['modules']), window = asMap(asMap(modules['animus:gui'])['open']);
    final String? shop = asString(asMap(modules[shopModuleKey])['shop']);
    final List<String> missing = <String>[
      if (shop != null && editor.store.libraryEntry(DocumentKind.shop, shop) == null) name(DocumentKind.shop, shop),
      if (_windows[asString(window['kind']) ?? 'inventory'] case final DocumentKind kind when editor.store.libraryEntry(kind, asString(window['id']) ?? '') == null) 'the GUI',
    ].where(answers.answering.contains).toList();
    return ClickLine(
      label,
      before == null ? 'Nothing' : capital('$words'),
      detail: answers.line,
      unheard: unheard.isEmpty ? null : '${capital(unheard.join(', '))} never ${unheard.length == 1 ? 'gets' : 'get'} it',
      missing: missing.isEmpty ? null : '${capital(missing.join(' and '))} ${missing.length == 1 ? 'is' : 'are'} not in this workspace',
    );
  }

  final JsonMap modules = asMap(json['modules']), seat = asMap(modules[seatModuleKey]);
  return <ClickLine>[
    line('Right', NpcClick.right, json),
    line('Left', NpcClick.left, json),
    if (seatOn(modules[seatModuleKey]) && asString(seat['click']) == 'sneak-right')
      // Nobody rides while sneaking, and the seat takes this click only.
      line('Sneak right', NpcClick.right, <String, Object?>{
        ...json,
        'modules': <String, Object?>{
          for (final MapEntry<String, Object?> each in modules.entries)
            if (each.key != ridingModuleKey && each.key != mountModuleKey) each.key: each.key == seatModuleKey ? <String, Object?>{...seat, 'click': 'right'} : each.value,
        },
      }),
  ];
}

/// The answers to a click under a figure. In a low dock they fold to their
/// name.
class ClickLines extends StatefulWidget {
  const ClickLines(this.lines, {required this.folds, super.key});

  final List<ClickLine> lines;

  /// There is little height for them.
  final bool folds;

  @override
  State<ClickLines> createState() => _ClickLinesState();
}

class _ClickLinesState extends State<ClickLines> {
  bool _open = false;

  static const BoxStyle _box = BoxStyle(shrink: 0, padding: Insets.only(bottom: Length.px(6)), display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(4), fontSize: Length.px(12), maxHeight: Length.px(180), overflowY: BoxOverflow.auto);
  static const BoxStyle _row = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.start, padding: Insets.symmetric(horizontal: Length.px(8)), columnGap: Length.px(8), minWidth: Length.zero);
  static const BoxStyle _label = BoxStyle(width: Length.px(72), shrink: 0);
  static const BoxStyle _warning = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(5));
  static const BoxStyle _words = BoxStyle(grow: 1, minWidth: Length.zero, wordBreaking: WordBreaking.breakWord);

  Widget _line(WorkColors c, ClickLine line) => StyledBox(tag: BoxTag.div, styles: const <BoxStyle>[
        _row
      ], children: <Widget>[
        StyledBox.text(line.label, styles: <BoxStyle>[_label, BoxStyle(color: c.muted)]),
        StyledBox(styles: const <BoxStyle>[
          _words
        ], children: <Widget>[
          StyledBox.text(line.words, styles: <BoxStyle>[if (line.words == 'Nothing') BoxStyle(color: c.muted)]),
          for (final String warning in <String>[?line.missing, ?line.unheard])
            StyledBox(styles: <BoxStyle>[_warning, BoxStyle(color: c.inkOf(WorkTone.warning))], children: <Widget>[ArcaneIcon.triangleAlert(size: IconSize.sm), TextRun(warning)]),
        ]),
        if (line.detail case final String detail) WorkTip(detail),
      ]);

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    final List<Widget> lines = <Widget>[for (final ClickLine line in widget.lines) _line(c, line)];
    final BoxStyle edge = BoxStyle(border: BoxLines.only(top: BoxLine(1, c.divider)));
    if (widget.folds) {
      return StyledBox(styles: <BoxStyle>[const BoxStyle(shrink: 0), edge], children: <Widget>[
        FoldGroup(label: 'On click', open: _open, onToggle: (bool open) => setState(() => _open = open), builder: () => StyledBox(styles: const <BoxStyle>[_box], children: lines)),
      ]);
    }
    return StyledBox(
      semantics: const BoxSemantics(role: BoxRole.group, label: 'On click'),
      styles: <BoxStyle>[_box, edge],
      children: <Widget>[const WorkHeading('On click', tag: BoxTag.h3), ...lines],
    );
  }
}

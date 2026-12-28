import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/offline/stage_event.dart';
import 'package:animus_editor/mc/gui/screen/hud_screen.dart';
import 'package:animus_editor/mc/gui/screen/hud_state.dart';
import 'package:animus_editor/mc/gui/screen/screen_sheet.dart';
import 'package:test/test.dart';

import '../support/screen_font.dart';

StageEvent event(int tick, String kind, JsonMap values) => StageEvent(tick, '', kind, values);

ScreenSheet drawn(List<StageEvent> events, double tick) {
  final ScreenSheet sheet = ScreenSheet(testFont(), left: 0, top: 0, right: 640, bottom: 360);
  hudScreen(sheet, HudState.of(events, tick));
  return sheet;
}

Iterable<WordsMark> words(ScreenSheet sheet) => sheet.marks.whereType<WordsMark>();

void main() {
  test('a title fades in for ten ticks, stays and fades out, in the places of the client', () {
    final List<StageEvent> events = <StageEvent>[
      event(20, 'title', <String, Object?>{'title': '&6Hi', 'subtitle': 'there', 'fadeIn': 10, 'stay': 70, 'fadeOut': 20}),
    ];
    double? alpha(double tick) => HudState.of(events, tick).title?.alpha;
    expect(<double?>[alpha(19), alpha(20), alpha(25), alpha(30), alpha(100), alpha(110), alpha(120)], <double?>[null, null, .5, 1, 1, .5, null]);
    final List<WordsMark> marks = words(drawn(events, 60)).toList();
    expect(<(String, int, double)>[for (final WordsMark mark in marks) (mark.text, mark.y, mark.scale)], <(String, int, double)>[('Hi', 140, 4), ('there', 190, 2)]);
    expect(marks.first.x, 320 - testFont().width(marks.first.runs) * 2);
    expect(HudState.of(events, 200).moving, isFalse);
  });

  test('an action bar goes after three seconds', () {
    final List<StageEvent> events = <StageEvent>[
      event(0, 'actionbar', <String, Object?>{'text': 'Wait'}),
    ];
    double? alpha(double tick) => HudState.of(events, tick).actionBar?.alpha;
    expect(<double?>[alpha(0), alpha(40), alpha(50), alpha(60)], <double?>[1, 1, .5, null]);
    expect(words(drawn(events, 0)).single.y, 288);
  });

  test('boss bars stand under each other with their notches, as long as they reach', () {
    final List<StageEvent> events = <StageEvent>[
      event(0, 'bossbar', <String, Object?>{'id': 'king', 'title': 'The King', 'progress': .5, 'color': 'red', 'style': 'segmented_6', 'ticks': 100}),
      event(0, 'bossbar', <String, Object?>{'id': 'queen', 'title': 'The Queen'}),
    ];
    final ScreenSheet sheet = drawn(events, 10);
    expect(<(String, int, int?)>[for (final SpriteMark mark in sheet.marks.whereType<SpriteMark>()) (mark.sprite, mark.y, mark.width)], <(String, int, int?)>[
      ('boss_bar/red_background', 12, 182),
      ('boss_bar/notched_6_background', 12, 182),
      ('boss_bar/red_progress', 12, 91),
      ('boss_bar/notched_6_progress', 12, 91),
      ('boss_bar/white_background', 31, 182),
    ]);
    expect(HudState.of(events, 100).bars.map((HudBar bar) => bar.id), <String>['queen']);
    final List<StageEvent> later = <StageEvent>[...events, event(20, 'bossbar', <String, Object?>{'id': 'queen', 'progress': 1}), event(40, 'bossbar', <String, Object?>{'id': 'king', 'remove': true})];
    expect(HudState.of(later, 21).bars.last.progress, .5, reason: 'a bar takes a tenth of a second');
    expect(HudState.of(later, 41).bars.map((HudBar bar) => (bar.id, bar.progress)), <Object>[('queen', 1.0)]);
  });

  test('a sidebar stands at the right with its scores, without shadows', () {
    final List<StageEvent> events = <StageEvent>[
      event(0, 'sidebar', <String, Object?>{'title': '&6Town', 'lines': <Object?>['Coins 12', 'Day 3', 'Rain', 'Mayor']}),
    ];
    final ScreenSheet sheet = drawn(events, 0);
    final List<FillMark> plates = sheet.marks.whereType<FillMark>().toList();
    expect((plates.first.y, plates.last.y + plates.last.height), (146, 192), reason: 'as in the recording at 640 by 360');
    expect(plates.first.x + plates.first.width, 639);
    expect(words(sheet).every((WordsMark mark) => !mark.shadow), isTrue);
    expect(<String>[for (final WordsMark mark in words(sheet)) mark.text], <String>['Town', 'Coins 12', '4', 'Day 3', '3', 'Rain', '2', 'Mayor', '1']);
    expect(HudState.of(<StageEvent>[...events, event(5, 'sidebar', const <String, Object?>{})], 5).board, isNull);
  });

  test('what another player is shown stays out', () {
    final List<StageEvent> events = <StageEvent>[
      event(0, 'title', <String, Object?>{'player': 'b', 'title': 'No'}),
      event(0, 'actionbar', <String, Object?>{'player': 'a', 'text': 'Yes'}),
    ];
    final HudState state = HudState.of(events, 20, player: 'a');
    expect((state.title, state.actionBar?.runs.single.text), (null, 'Yes'));
  });
}

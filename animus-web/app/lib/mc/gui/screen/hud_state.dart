import '../../../logic/gui/gui_json.dart';
import '../../../logic/gui/gui_text.dart';
import '../../../logic/offline/stage_event.dart';
import '../../npc/mc_text.dart';

/// Words that stand on the screen, and how strongly they show.
typedef HudWords = ({List<McTextRun> runs, double alpha});

typedef HudBar = ({String id, List<McTextRun> name, String color, int notches, double progress});

typedef HudBoard = ({List<McTextRun> title, List<List<McTextRun>> lines});

/// What one player sees on the screen itself at one tick: title, action bar,
/// boss bars and sidebar. It follows from the events before that tick.
final class HudState {
  const HudState._({this.title, this.subtitle, this.actionBar, this.bars = const <HudBar>[], this.board, this.moving = false});

  /// [player] keeps out what somebody else was shown.
  factory HudState.of(Iterable<StageEvent> events, double tick, {String? player}) {
    StageEvent? title, action;
    final Map<String, _Bar> bars = <String, _Bar>{};
    HudBoard? board;
    for (final StageEvent event in events) {
      if (event.tick > tick) continue;
      final JsonMap values = event.values;
      if (player != null && (asString(values['player']) ?? player) != player) continue;
      switch (event.kind) {
        case 'title':
          title = event;
        case 'actionbar':
          action = event;
        case 'bossbar':
          final String id = '${values['id']}';
          if (values['remove'] == true) {
            bars.remove(id);
          } else {
            bars[id] = _Bar.after(bars[id], event);
          }
        case 'sidebar':
          final List<String> lines = jsonStrings(values['lines']);
          board = values['title'] == null && lines.isEmpty
              ? null
              : (title: guiTextRuns(asString(values['title']) ?? '', sample: false), lines: <List<McTextRun>>[for (final String line in lines) guiTextRuns(line, sample: false)]);
      }
    }
    final double shown = title == null ? 0 : _fade(tick - title.tick, title.values);
    final double acted = action == null ? 0 : ((_actionTicks - (tick - action.tick)) / _actionFade).clamp(0, 1).toDouble();
    HudWords? words(StageEvent? event, String key, double alpha) {
      final String text = asString(event?.values[key]) ?? '';
      return alpha <= 0 || text.isEmpty ? null : (runs: guiTextRuns(text, sample: false), alpha: alpha);
    }

    final List<_Bar> standing = <_Bar>[
      for (final _Bar bar in bars.values)
        if (bar.until == null || tick < bar.until!) bar,
    ];
    return HudState._(
      title: words(title, 'title', shown),
      subtitle: words(title, 'subtitle', shown),
      actionBar: words(action, 'text', acted),
      bars: <HudBar>[for (final _Bar bar in standing) bar.at(tick)],
      board: board,
      moving: shown > 0 || acted > 0 || title?.tick == tick.floor() || standing.any((_Bar bar) => bar.until != null || tick < bar.since + _barMoves),
    );
  }

  /// The client keeps an action bar for three seconds, the last one fading.
  static const int _actionTicks = 60, _actionFade = 20;

  /// A bar takes a tenth of a second to a new length.
  static const double _barMoves = 2;

  final HudWords? title, subtitle, actionBar;
  final List<HudBar> bars;
  final HudBoard? board;

  /// Whether time alone changes it.
  final bool moving;

  bool get empty => title == null && subtitle == null && actionBar == null && bars.isEmpty && board == null;

  static double _fade(double age, JsonMap values) {
    final double into = asDouble(values['fadeIn']) ?? 10, stay = asDouble(values['stay']) ?? 70, out = asDouble(values['fadeOut']) ?? 20;
    if (age < into) return age / into;
    if (age <= into + stay) return 1;
    return out <= 0 ? 0 : ((into + stay + out - age) / out).clamp(0, 1).toDouble();
  }
}

final class _Bar {
  const _Bar(this.id, this.title, this.color, this.style, this.from, this.to, this.since, this.until);

  /// [before] with what [event] names. A new bar is empty, white and solid.
  factory _Bar.after(_Bar? before, StageEvent event) {
    final JsonMap values = event.values;
    final double now = before?._progress(event.tick.toDouble()) ?? asDouble(values['progress']) ?? 0;
    final int? ticks = asInt(values['ticks']);
    return _Bar(
      '${values['id']}',
      asString(values['title']) ?? before?.title ?? '',
      asString(values['color']) ?? before?.color ?? 'white',
      asString(values['style']) ?? before?.style ?? 'solid',
      now,
      asDouble(values['progress']) ?? before?.to ?? 0,
      event.tick,
      ticks == null ? null : event.tick + ticks,
    );
  }

  final String id, title, color, style;
  final double from, to;
  final int since;
  final int? until;

  double _progress(double tick) => from + (to - from) * ((tick - since) / HudState._barMoves).clamp(0, 1);

  HudBar at(double tick) =>
      (id: id, name: guiTextRuns(title, sample: false), color: color, notches: int.tryParse(style.split('_').last) ?? 0, progress: _progress(tick).clamp(0, 1).toDouble());
}

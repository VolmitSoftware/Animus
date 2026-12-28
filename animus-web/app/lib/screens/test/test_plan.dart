/// What a test puts on its time line, and what of it is there at a tick.
library;

import 'dart:math' as math;

import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_text.dart' show guiPlainText;
import '../../logic/gui/play/event_words.dart';
import '../../logic/inspect/action_groups.dart' show actionLabel;
import '../../logic/inspect/behavior_facts.dart' show samplePlayerUuid;
import '../../logic/inspect/behavior_summary.dart' show nodeSummary;
import '../../logic/offline/document_fixes.dart' show parseJsonPath;
import '../../logic/offline/dry_run.dart';
import '../../logic/offline/stage_event.dart';
import '../../logic/words.dart';
import '../../mc/theatre/event_effects.dart' show effectLength;
import '../../model/display_name.dart' show DocumentNames;
import '../../parts/stage/playback.dart' show PlayMark, PlayTone;

/// Marks that stand closer than these cannot be told apart.
const int _mostMarks = 60;

/// Particles go on by themselves after the last mark.
const int _mostEffect = 40;

/// The node of [behavior] at [path], or an empty one.
JsonMap nodeAt(JsonMap behavior, String path) => switch (parseJsonPath(path)) {
  final List<JsonStep> steps => asMap(readIn(behavior, steps)),
  null => const <String, Object?>{},
};

/// The ticks for which somebody sees [event]. [clip] is how long an animation
/// takes, null for one that is not known.
int seenFor(StageEvent event, {double? Function(String animation)? clip}) {
  final JsonMap values = event.values;
  int ticks(String key, int otherwise) => asInt(values[key]) ?? otherwise;
  return switch (event.kind) {
    'say' => ticks('bubbleTicks', 0),
    'title' => ticks('fadeIn', 10) + ticks('stay', 70) + ticks('fadeOut', 20),
    'actionbar' => 60,
    'bossbar' || 'look' || 'pose' => 4,
    'animate' => math.max(10, math.min(_mostEffect, effectLength(event))),
    'play-animation' => ((clip?.call('${values['animation']}') ?? 0) / math.max(.01, asDouble(values['speed']) ?? 1)).ceil(),
    _ => math.min(_mostEffect, effectLength(event)),
  };
}

/// How long [session] plays: to the end of its last run, and until the last
/// that it left has gone. [settles] is the tick from which on nobody walks.
int playLength(DryRunSession session, {int settles = 0, double? Function(String animation)? clip}) => <int>[
  0,
  settles,
  if (session.runs.isNotEmpty) session.runs.last.ended,
  for (final StageEvent event in session.events) event.tick + seenFor(event, clip: clip),
].reduce(math.max);

/// The sentences, waits and events of [session] in the order of time.
List<PlayMark> playMarks(DryRunSession session, JsonMap behavior, DocumentNames names) {
  String plain(Object? text) => guiPlainText(asString(text) ?? '').trim();
  final List<PlayMark> marks = <PlayMark>[
    for (final DryRunRun run in session.runs) ...<PlayMark>[
      for (final DryRunStep step in run.steps)
        if (nodeAt(behavior, step.path)['type'] == 'wait') PlayMark(step.tick.toDouble(), withoutPoint(step.text), PlayTone.wait),
      for (final StageEvent event in run.events)
        PlayMark(event.tick.toDouble(), switch (event.kind) {
          'say' => plain(event.values['text']),
          'choices' => plain(event.values['prompt']),
          _ => switch (eventWords(event, names)) {
            (:final String label, words: final String words, spoken: _) when words.isNotEmpty => '$label: ${plain(words)}',
            _ => actionLabel('animus:${event.kind}'),
          },
        }, event.kind == 'say' || event.kind == 'choices' ? PlayTone.speech : PlayTone.event),
    ],
  ]..sort((PlayMark a, PlayMark b) => a.tick.compareTo(b.tick));
  if (marks.length <= _mostMarks) return marks;
  final List<PlayMark> main = <PlayMark>[
    for (final PlayMark each in marks)
      if (each.tone != PlayTone.event) each,
  ];
  return (main.isEmpty ? marks : main).take(_mostMarks).toList();
}

/// The run that [tick] is in, by its place.
int runAt(DryRunSession session, double tick) => session.runs.lastIndexWhere((DryRunRun run) => run.started <= tick);

/// The window or menu that the player has open at [tick], and its place among
/// the events of its run. A new run begins without one.
({int run, int at, StageEvent event})? openedAt(DryRunSession session, double tick) {
  final int run = runAt(session, tick);
  if (run < 0) return null;
  final List<StageEvent> events = session.runs[run].events;
  final int at = events.lastIndexWhere(
    (StageEvent event) =>
        event.tick <= tick && (event.kind == 'open-gui' || event.kind == 'open-shop') && event.values['player'] == samplePlayerUuid,
  );
  return at < 0 ? null : (run: run, at: at, event: events[at]);
}

/// The step that runs at [tick]: the last one that has begun.
DryRunStep? stepAt(DryRunSession session, double tick) {
  DryRunStep? last;
  for (final DryRunRun run in session.runs) {
    for (final DryRunStep step in run.steps) {
      if (step.tick <= tick && step.path != r'$.triggers') last = step;
    }
  }
  return last;
}

/// Whether two runs of [behavior] can differ.
bool rolls(Object? behavior) => switch (behavior) {
  final Map<String, Object?> map => map.entries.any((MapEntry<String, Object?> each) => each.key == 'random' && each.value is num || rolls(each.value)),
  final List<Object?> list => list.any(rolls),
  final String text => _draws.hasMatch(text),
  _ => false,
};

final RegExp _draws = RegExp(r'\b(random|random_decimal|chance|pick)\s*\(');

/// How the chat tells of a step. [label] stands before words that the NPC does
/// not say; a [quiet] line is a note, a [wrong] one says what fails. [item] is
/// the id of what changes hands.
typedef StepLine = ({String? label, String words, bool quiet, bool wrong, String? item});

/// The step says it once more at its end.
final RegExp _serverOnly = RegExp(r'[.;] [Ss]erver only[;,]');

/// Stands before what another player reads.
const String _another = 'Another';

/// [said] writes words as the NPC has them in the chat.
StepLine stepLine(DryRunStep step, JsonMap behavior, DocumentNames names, {required String Function(String words) said}) {
  final JsonMap node = nodeAt(behavior, step.path), arguments = asMap(node['arguments']);
  final String? capability = asString(node['capability']);
  StepLine note(String words, {String? item, bool wrong = false}) => (label: null, words: words, quiet: true, wrong: wrong, item: item);
  if (step.speech ?? step.prompt case final String words) {
    if (words.trim().isEmpty) return note(step.speech == null ? 'Empty question' : 'Empty line');
    StepLine told(String label, String words) => (label: label, words: words, quiet: false, wrong: false, item: null);
    final String near = '${numberText(asDouble(arguments['radius']) ?? 16)} blocks';
    final bool other = arguments['player'] is String && arguments['player'] != samplePlayerUuid;
    return switch (capability) {
      'animus:title' => told('Title', words),
      'animus:actionbar' => told('Action bar', words),
      'animus:message' => told(switch (arguments['to']) {
        'all' => 'Everyone',
        'world' => 'World',
        'nearby' => near,
        'console' => 'Console',
        _ => other ? _another : 'Message',
      }, words),
      'animus:say' when arguments['chat'] == false => told('Bubble', words),
      'animus:say' when other => told(_another, said(words)),
      'animus:say' when arguments['audience'] == 'nearby' => told(near, said(words)),
      'animus:choices' when asInt(arguments['lifetimeSeconds']) != null => told('${arguments['lifetimeSeconds']} s', said(words)),
      _ => (label: null, words: said(words), quiet: false, wrong: false, item: null),
    };
  }
  if (step.assumption case final bool holds) return note('${checkWords(step, behavior, names)}: ${holds ? 'yes' : 'no'}');
  final String text = withoutPoint(step.text);
  final String? item = switch (capability) {
    'animus:give-item' || 'animus:take-item' => asString(arguments['item']) ?? asString(asMap(arguments['stack'])['item']),
    'animus:charge' => asString(asMap(asMap(asList(arguments['items']).firstOrNull)['item'])['id']),
    'animus:set-equipment' => asString(arguments['item']),
    _ => null,
  };
  return note(
    step.outcome == DryRunOutcome.serverOnly ? 'On the server only: ${text.split(_serverOnly).first}' : text,
    item: item == null || item.contains('{') ? null : item,
    wrong: step.outcome == DryRunOutcome.problem,
  );
}

/// What a [step] checks or reads, for its switch and its fields.
String checkWords(DryRunStep step, JsonMap behavior, DocumentNames names) {
  final JsonMap node = nodeAt(behavior, step.path);
  final String words = node.isEmpty ? '' : nodeSummary(node, variables: asMap(behavior['variables']), names: names);
  final String bare = words.startsWith('If ') ? words.substring(3) : words;
  return bare.isEmpty ? 'Check' : capital(bare);
}

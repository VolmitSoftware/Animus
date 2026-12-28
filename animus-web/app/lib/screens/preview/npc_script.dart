/// What a click on an NPC does, worked out to its end. Pure Dart.
library;

import 'dart:math' as math;

import '../../logic/gui/gui_json.dart';
import '../../logic/gui/play/event_words.dart';
import '../../logic/gui/play/window_visit.dart' show FindDocument;
import '../../logic/inspect/behavior_facts.dart' show sampleFacts, samplePlayerName;
import '../../logic/motion/body_motion.dart';
import '../../logic/motion/place.dart';
import '../../logic/motion/rig_show.dart';
import '../../logic/motion/speech.dart' show speechLine;
import '../../logic/npc/click_answers.dart';
import '../../logic/npc/hire_window.dart';
import '../../logic/npc/npc_health.dart' show HitOutcome;
import '../../logic/npc/npc_paths.dart' show npcLocalIdOf;
import '../../logic/offline/dry_run.dart';
import '../../logic/offline/stage_event.dart';
import '../../logic/quest/quest_visit.dart';
import '../../logic/rig_sampler.dart' show Rig;
import '../../mc/theatre/known_ways.dart';
import '../../mc/theatre/npc_actor.dart';
import '../../mc/theatre/npc_theatre.dart';
import '../../model/display_name.dart' show DocumentNames;
import '../../model/document_kind.dart';
import '../../parts/stage/playback.dart' show PlayMark;
import '../test/test_plan.dart' as plan;
import 'npc_subject.dart';

/// A behavior that the click started, and what was answered in it.
typedef _Started = ({String behavior, DryRunInputs inputs});

/// A line of what the player reads: as the game writes it, or with a [label]
/// for what is not in the chat.
typedef ScriptLine = ({int tick, String? label, String words, bool spoken});

final class NpcScript {
  NpcScript._(this.npc, this._starts, {required this.find, required this.names, required this.sits, required this._more, required this.hit, this.begins = 0});

  /// Null when nothing answers it. [quests] are those of the workspace by id,
  /// [hit] is what the click does to its health and [health] what the player
  /// reads about that.
  static NpcScript? click(
    NpcSubject npc, {
    required bool attack,
    required FindDocument find,
    required DocumentNames names,
    Map<String, JsonMap> quests = const <String, JsonMap>{},
    HitOutcome hit = HitOutcome.nothing,
    String? health,
    int seed = 7,
  }) {
    if (redirects(npc)) return null;
    final List<_Started> starts = <_Started>[];
    final List<StageEvent> more = <StageEvent>[
      if (hit == HitOutcome.hurt) const StageEvent(0, '', 'animate', <String, Object?>{'animation': 'hurt'}),
      if (hit != HitOutcome.nothing && health != null) StageEvent(0, '', 'actionbar', <String, Object?>{'text': health}),
    ];
    bool sits = false, kept = false;
    steps:
    for (final ClickStep step in _steps(npc, attack: attack, find: find, quests: quests)) {
      switch (step.part) {
        case ClickPart.pause:
          continue steps;
        case ClickPart.behavior:
          kept |= step.consumes;
          for (final Object? raw in asList(find(DocumentKind.behavior, step.id)?['triggers'])) {
            final JsonMap trigger = asMap(raw);
            if (trigger['event'] == 'interaction' && clickStarts(asString(trigger['action']) ?? 'interact', attack ? 'attack' : 'interact')) {
              starts.add((behavior: step.id, inputs: DryRunInputs.start(asString(trigger['id'])).withSeed(seed)));
            }
          }
          continue steps;
        case _ when kept:
          break steps;
        case ClickPart.hire:
          more.add(StageEvent(0, '', 'open-gui', <String, Object?>{'kind': 'inventory', 'id': 'hire', 'window': hireWindow(npc.json)}));
        case ClickPart.quest:
          more.addAll(_offer(npc, quests[step.id]!, names));
        case ClickPart.shop:
          more.add(StageEvent(0, '', 'open-shop', <String, Object?>{'kind': 'shop', 'id': step.id}));
        case ClickPart.gui:
          final JsonMap window = asMap(asMap(asMap(npc.json['modules'])['animus:gui'])['open']);
          more.add(StageEvent(0, '', 'open-gui', <String, Object?>{'kind': asString(window['kind']) ?? 'inventory', 'id': step.id}));
        case ClickPart.ride || ClickPart.seat:
          sits = true;
      }
      break;
    }
    if (starts.isEmpty && more.isEmpty && !sits && hit == HitOutcome.nothing) return null;
    return NpcScript._(npc, starts, find: find, names: names, sits: sits, more: more, hit: hit);
  }

  /// Another NPC gets its clicks.
  static bool redirects(NpcSubject npc) => (asString(npc.json['clickRedirect']) ?? '').isNotEmpty;

  /// Whether a right click does anything to see.
  static bool answers(NpcSubject npc, {required FindDocument find, Map<String, JsonMap> quests = const <String, JsonMap>{}}) =>
      !redirects(npc) && _steps(npc, attack: false, find: find, quests: quests).any((ClickStep step) => step.part != ClickPart.pause);

  static List<ClickStep> _steps(NpcSubject npc, {required bool attack, required FindDocument find, required Map<String, JsonMap> quests}) => clickSteps(
    npc.json,
    attack: attack,
    behaviors: <String, JsonMap>{
      for (final Object? id in asList(npc.json['behaviors']))
        if (id is String)
          if (find(DocumentKind.behavior, id) case final JsonMap json) id: json,
    },
    // A player who is on none of them can only take one here.
    quests: <String>{
      for (final MapEntry<String, JsonMap> each in quests.entries)
        if (asList(each.value['givers']).contains(_local(npc))) each.key,
    },
  );

  static String _local(NpcSubject npc) => asString(npc.json['id']) ?? npcLocalIdOf(npc.id);

  static Iterable<StageEvent> _offer(NpcSubject npc, JsonMap quest, DocumentNames names) => <StageEvent>[
    for (final QuestLine line in QuestVisit(
      <String, Object?>{
        ...quest,
        'givers': <String>[_local(npc)],
      },
      const <QuestMove>[],
      nameOf: (String id) => id == _local(npc) ? asString(npc.json['name']) ?? id : names(DocumentKind.npc, id),
      player: samplePlayerName,
    ).lines)
      if (line.kind == QuestSays.chat) StageEvent(0, '', 'message', <String, Object?>{'text': line.text}),
  ];

  final NpcSubject npc;
  final List<_Started> _starts;
  final FindDocument find;
  final DocumentNames names;

  /// The click puts the player on it.
  final bool sits;
  final HitOutcome hit;

  /// What no behavior does.
  final List<StageEvent> _more;

  /// The tick from which on it is new to the one who watches.
  final int begins;

  late final KnownWays _ways = KnownWays(npc.json, find: find, patrol: npc.route);

  late final List<DryRunSession> _sessions = <DryRunSession>[
    for (final _Started start in _starts) dryRun(find(DocumentKind.behavior, start.behavior) ?? const <String, Object?>{}, start.inputs, plain: true, names: names, around: _ways.around),
  ];

  /// What it says over its head first.
  late final String? bubble = events.where((StageEvent each) => each.kind == 'say' && asInt(each.values['bubbleTicks']) != null).map((StageEvent each) => asString(each.values['text'])).nonNulls.firstOrNull;

  /// Where it is on its way, from its own feet.
  Iterable<Place> get way sync* {
    if (!theatre.goes) return;
    for (int tick = 0; tick <= actor.settles; tick += math.max(1, actor.settles ~/ 40)) {
      yield actor.shownAt(tick.toDouble());
    }
  }

  /// All that is seen, in the order of time.
  late final List<StageEvent> events = () {
    final List<(int, StageEvent)> all = <(int, StageEvent)>[
      for (final (int at, StageEvent event) in <StageEvent>[for (final DryRunSession each in _sessions) ...each.events, ..._more].indexed) (at, event),
    ]..sort(((int, StageEvent) a, (int, StageEvent) b) => a.$2.tick != b.$2.tick ? a.$2.tick - b.$2.tick : a.$1 - b.$1);
    return <StageEvent>[for (final (int _, StageEvent event) in all) event];
  }();

  late final List<ScriptLine> lines = <ScriptLine>[
    for (final StageEvent event in events)
      if (event.kind == 'say' || event.kind == 'choices')
        if (asString(event.values[event.kind == 'say' ? 'text' : 'prompt']) case final String words when words.trim().isNotEmpty && event.values['chat'] != false)
          (tick: event.tick, label: null, words: speechLine(_nameAt(event.tick), words), spoken: true)
        else
          ...const <ScriptLine>[]
      else if (eventWords(event, names) case final EventWords words)
        (tick: event.tick, label: words.label, words: words.words, spoken: words.spoken),
  ];

  String _nameAt(int tick) => asString(theatre.at(tick.toDouble()).definition['name']) ?? 'NPC';

  late final NpcTheatre theatre = () {
    final NpcTheatre theatre = NpcTheatre(npc.json, npc: sampleFacts['npc.uuid']! as String, ways: _ways.way);
    events.forEach(theatre.apply);
    return theatre;
  }();

  late final NpcActor actor = NpcActor(theatre);

  /// Whether it goes somewhere or is turned by an event.
  late final bool turns = theatre.goes || events.any((StageEvent each) => each.kind == 'look' || each.kind == 'pose');

  /// Its rig, while an event gives it an animation.
  late final RigShow? rig = () {
    final Object? json = npc.rig?.json;
    if (json is! JsonMap || theatre.orders.isEmpty) return null;
    try {
      return RigShow(Rig.fromJson(json), npc.clip, orders: theatre.orders, walking: (int tick) => tick > 0 && actor.shownAt(tick.toDouble()) != actor.shownAt(tick - 1.0));
    } on Object {
      // Its own file says what is wrong with it.
      return null;
    }
  }();

  /// Ticks that it stays away after its fall. The server's own delay stands in
  /// words, as nobody waits here for it.
  static const int _away = 30;

  int get length => <int>[
    if (hit == HitOutcome.hurt) BodyMotion.hurtTicks,
    if (hit == HitOutcome.dies) BodyMotion.deathTicks + _away,
    actor.settles,
    for (final DryRunSession each in _sessions) plan.playLength(each, clip: _length),
    for (final StageEvent each in _more) each.tick + plan.seenFor(each),
  ].fold(0, math.max);

  /// Whether there is time to pass or something to read.
  bool get shows => length > 0 || lines.isNotEmpty || question != null;

  double? _length(String animation) => npc.clip(animation)?.durationTicks.toDouble();

  late final List<PlayMark> marks = <PlayMark>[
    for (final (int at, DryRunSession each) in _sessions.indexed) ...plan.playMarks(each, find(DocumentKind.behavior, _starts[at].behavior) ?? const <String, Object?>{}, names),
  ]..sort((PlayMark a, PlayMark b) => a.tick.compareTo(b.tick));

  /// The window that stands open at [tick].
  StageEvent? openAt(double tick) => events.where((StageEvent each) => each.tick <= tick && (each.kind == 'open-gui' || each.kind == 'open-shop')).lastOrNull;

  /// The question that nobody has answered yet.
  DryRunStep? get question => _asked < 0 ? null : _sessions[_asked].unanswered;
  late final int _asked = _sessions.indexWhere((DryRunSession each) => each.unanswered != null);

  /// The answers to [question] as the game writes them.
  List<Object?> get options => asList(
    _sessions[_asked].events.lastWhere((StageEvent each) => each.kind == 'choices' && each.values['id'] == question!.dialogue).values['options'],
  );

  /// Goes on with the answer at [option].
  NpcScript answer(int option) {
    final DryRunStep asked = question!;
    return NpcScript._(
      npc,
      <_Started>[
        for (final (int at, _Started each) in _starts.indexed)
          at == _asked ? (behavior: each.behavior, inputs: each.inputs.withAnswer(asked.dialogue!, asked.options[option].id)) : each,
      ],
      find: find,
      names: names,
      sits: sits,
      more: _more,
      hit: hit,
      begins: _sessions[_asked].runs.last.ended,
    );
  }

  /// Ticks since it began to fall, 0 while it stands.
  double deathAt(double tick) => hit == HitOutcome.dies && tick <= BodyMotion.deathTicks ? tick : 0;

  /// Whether it is away between its death and its return.
  bool goneAt(double tick) => hit == HitOutcome.dies && tick > BodyMotion.deathTicks && tick < BodyMotion.deathTicks + _away;
}

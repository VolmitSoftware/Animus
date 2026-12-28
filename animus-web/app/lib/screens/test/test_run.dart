import '../../frame/editor_scope.dart';
import '../../logic/conversation/conversation_json.dart' show ConversationFits;
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/behavior_words.dart';
import '../../logic/offline/dry_run.dart';
import '../../logic/offline/stage_event.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/gui/tried_window.dart' show windowsOf;
import '../../parts/stage/playback.dart';
import '../conversation/script_outline.dart' show conversationIn;
import '../preview/npc_subject.dart';
import 'running_step.dart';
import 'test_plan.dart';
import 'test_play.dart';

/// One way to start a behavior: a trigger by its id, or its entry routine.
final class TestStart {
  const TestStart(this.behavior, this.trigger, this.label, {this.click = false, this.radius});

  final String behavior;
  final String? trigger;
  final String label;

  /// A right click on the NPC does it.
  final bool click;

  /// How near somebody comes for it, in blocks.
  final double? radius;

  String get key => '$behavior ${trigger ?? ''}';
}

/// The starts of [behaviors] in words, as a player would do them. Two of one
/// behavior that read the same are numbered.
List<TestStart> testStarts(Iterable<AnimusDocument> behaviors) {
  final List<TestStart> found = <TestStart>[];
  for (final AnimusDocument behavior in behaviors) {
    final JsonMap json = asMap(behavior.json);
    final Map<String, JsonMap> triggers = <String, JsonMap>{
      for (final Object? raw in asList(json['triggers']))
        if (asString(asMap(raw)['id']) case final String id) id: asMap(raw),
    };
    final Map<String, int> seen = <String, int>{};
    for (final DryRunStart start in dryRunStarts(json)) {
      final JsonMap trigger = triggers[start.id] ?? const <String, Object?>{};
      final String words = start.id == null ? 'By command' : triggerWords(trigger);
      final int count = seen[words] = (seen[words] ?? 0) + 1;
      final bool click = trigger['event'] == 'interaction' && const <String?>{null, 'interact', 'any'}.contains(trigger['action']);
      found.add(TestStart(behavior.id, start.id, count == 1 ? words : '$words $count', click: click, radius: asDouble(trigger['radius'])));
    }
  }
  return found;
}

/// The test of one file. It stays while another tab of the dock is open, and
/// plays again with every edit of the behavior.
final class TestRun {
  TestRun._(this._editor) {
    clock.addListener(_passed);
  }

  static final Expando<Map<String, TestRun>> _all = Expando<Map<String, TestRun>>('tests');

  /// The test at [place], such as an NPC or a behavior.
  static TestRun of(Editor editor, String place) =>
      (_all[editor] ??= <String, TestRun>{}).putIfAbsent('${editor.store.workspace?.id} $place', () => TestRun._(editor));

  final Editor _editor;

  /// What was picked, by [TestStart.key], and the NPC of the figure.
  String? start, npc;

  /// The behavior that ran, and what a person did in it. Null before.
  String? behavior;
  DryRunInputs? inputs;

  /// Its time. Another one stands here when an edit made it random.
  Playback clock = Playback(length: 0);

  /// Runs when what the page says about it has changed.
  void Function()? changed;

  /// The windows that the player has closed, by [openKey].
  final Set<String> closed = <String>{};

  Object? _for;
  TestPlay? _play;
  (Object, NpcSubject)? _subject;

  /// What it does as the files are now, with [npc] on the stage. It is worked
  /// out once for each change.
  TestPlay play(String? npc) {
    final Object? files = _editor.store.workspace;
    final AnimusDocument? document = behavior == null ? null : _editor.store.shown(DocumentKind.behavior, behavior!);
    final Object now = (document, inputs, _editor.advanced, files, npc);
    if (_play case final TestPlay play when now == _for) return play;
    _for = now;
    return _play = TestPlay(document, inputs, subject: npc == null && document != null && asMap(document.json)['server'] != true ? _nobody : _subjectOf(npc), find: windowsOf(_editor), names: _editor.actions.nameOf, plain: !_editor.advanced);
  }

  /// Stands in for the NPC of a behavior that none runs yet.
  static final NpcSubject _nobody = NpcSubject('npc', const <String, Object?>{'type': 'minecraft:player', 'name': 'NPC'}, null);

  NpcSubject? _subjectOf(String? npc) {
    final AnimusDocument? file = npc == null ? null : _editor.store.shown(DocumentKind.npc, npc);
    if (file == null) return null;
    final Object of = (file, _editor.store.workspace);
    if (_subject case (final Object last, final NpcSubject subject) when last == of) return subject;
    final NpcSubject made = NpcSubject(file.id, asMap(file.json), _editor.store.workspace);
    _subject = (of, made);
    return made;
  }

  DryRunSession? get session => _play?.session;

  /// The last moment shows, and with it all that an edit adds.
  bool get ended => !clock.playing && clock.tick >= (clock.length ?? 0);

  /// The tick that shows.
  double get tick => ended ? (_play?.length ?? 0).toDouble() : clock.tick;

  /// Gives the clock the length of [play].
  void fit(TestPlay play) {
    final bool all = ended;
    if (play.rolls != clock.rolls) {
      clock.dispose();
      clock = Playback(rolls: play.rolls, seed: inputs?.seed ?? 1)..addListener(_passed);
    }
    if (clock.length == play.length && identical(clock.marks, play.marks)) return;
    clock.refit(length: play.length.toDouble(), marks: play.marks);
    if (all) clock.seek(play.length.toDouble());
  }

  /// Whether the clock has the length of [play].
  bool fits(TestPlay play) => play.rolls == clock.rolls && clock.length == play.length && identical(clock.marks, play.marks);

  void run(TestStart from, {required bool still}) {
    behavior = from.behavior;
    _begin(DryRunInputs.start(from.trigger).withSeed(inputs?.seed ?? 7), still: still);
  }

  /// Goes on with [next], whose last run is new.
  void goOn(DryRunInputs next, {required bool still}) => _begin(next, still: still);

  /// All of it is there at once for somebody who wants to see less motion.
  void _begin(DryRunInputs next, {required bool still}) {
    inputs = next;
    final TestPlay now = play(npc);
    fit(now);
    clock.seek(still ? now.length.toDouble() : now.session?.runs.lastOrNull?.started.toDouble() ?? 0);
    if (!still) clock.play(_editor.window);
  }

  /// Holds at the end of [next], such as a turned assumption.
  void put(DryRunInputs next) {
    clock.seek(clock.length ?? 0);
    inputs = next;
    fit(play(npc));
  }

  void _passed() {
    final DryRunInputs? inputs = this.inputs;
    if (inputs != null && clock.rolls && clock.seed != inputs.seed) {
      this.inputs = inputs.withSeed(clock.seed);
      closed.clear();
      clock.refit(length: play(npc).length.toDouble(), marks: play(npc).marks);
      changed?.call();
    }
    final DryRunSession? session = this.session;
    if (session != null && openedAt(session, clock.tick) == null) closed.clear();
    final DryRunStep? step = session == null || ended ? null : stepAt(session, clock.tick);
    RunningStep.of(_editor).now = step == null ? null : (behavior!, step.path);
  }

  static String openKey(({int run, int at, StageEvent event}) opened) => '${opened.run} ${opened.at} ${opened.event.tick} ${opened.event.values['id']}';

  /// Nobody looks at it any more.
  void leave() {
    clock.seen = false;
    changed = null;
    RunningStep.of(_editor).now = null;
  }
}

/// Whether [step] only says that nothing comes after an answer, which ends a
/// conversation as it should.
bool endsTalk(AnimusDocument behavior, DryRunStep step) => step.outcome == DryRunOutcome.problem && step.path == r'$.triggers' && conversationIn(behavior) is ConversationFits;

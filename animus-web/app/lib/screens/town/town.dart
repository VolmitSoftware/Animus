import 'dart:async';

import 'package:block_stage/block_stage.dart' show WalkInput;

import '../../frame/editor_scope.dart' hide Place;
import '../../host/slots.dart' show StagePoint;
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_text.dart' show guiPlainText;
import '../../logic/motion/place.dart';
import '../../model/document_kind.dart';
import '../../parts/stage/playback.dart';
import '../../state/live_session.dart';
import '../../state/workspace_repository.dart';
import '../preview/npc_subject.dart';
import 'town_list.dart';
import 'town_person.dart';
import 'town_place.dart';
import 'town_player.dart';
import 'town_quests.dart' show QuestJob;
import 'town_run.dart';
import 'town_view.dart';

/// What the dock beside the town shows, and on a phone the town itself.
enum TownTab {
  town('Town'),
  properties('Properties'),
  chat('Chat'),
  problems('Problems');

  const TownTab(this.label);

  final String label;
}

/// The town of a workspace for as long as the page is there: the run, its
/// clock, and what the person at the screen did last.
final class Town {
  Town._(this._editor, this.workspaceId) {
    clock.addListener(_passes);
    view.stage
      ..moment = _draws
      ..onReset = _again;
  }

  static final Expando<Map<String, Town>> _all = Expando<Map<String, Town>>('towns');

  /// That of the open workspace; null while none is open.
  static Town? of(Editor editor) => switch (editor.store.workspace?.id) {
    final String id => (_all[editor] ??= <String, Town>{}).putIfAbsent(id, () => Town._(editor, id)),
    null => null,
  };

  final Editor _editor;
  final String workspaceId;
  final Playback clock = Playback();
  late final TownView view = TownView(_editor);

  /// Ticks for which the name of who was pressed stands in the picture, and
  /// milliseconds in which a second press opens the file.
  static const int nameTicks = 40;
  static const int _double = 350;

  TownRun? _run;
  String? _world;
  int _jumps = 0;
  bool _shown = false, _opened = false;

  /// Whose file the dock shows.
  String? picked;
  TownTab _tab = TownTab.properties;

  /// What the person asked for from too far away.
  (TownPerson, bool)? _after;
  (TownPerson, int)? _named;
  final Stopwatch _watch = Stopwatch()..start();
  (TownPerson, int)? _last;
  Object _told = const Object();

  WorkspaceSnapshot? get _files {
    final WorkspaceSnapshot? files = _editor.store.workspace;
    return files?.id == workspaceId ? files : null;
  }

  /// Null while nobody is there: in a workspace without characters, and until
  /// a server has sent the first one.
  TownRun? get run => _run;

  void _begins(WorkspaceSnapshot files) {
    final TownPlan listed = _listed;
    if (listed.first == null || files.document(DocumentKind.npc, listed.first!) == null) {
      _run = null;
      return;
    }
    _run = TownRun(files, world: listed.world, first: listed.first, nameOf: _editor.actions.nameOf, player: _player);
    _after = _named = null;
    view.show(_run!);
  }

  final TownPlayer _player = TownPlayer();

  /// Where everybody of the shown world stands by the list of files.
  TownPlan get _listed => _world == null ? townPlan(_editor) : TownPlan(townSpots(_editor), world: _world);

  /// The server still has to send the one whom the player meets first.
  bool get waits => _run == null && _editor.session != null && _listed.first != null;

  Set<String> _asked = const <String>{};

  /// Asks a server first for those around the player and what they name. All
  /// other files come by themselves.
  void _asks() {
    final LiveSession? session = _editor.session;
    if (session == null) return;
    final TownPlan listed = _listed;
    final Place? middle = _run?.feet ?? (listed.first == null ? null : listed.spotOf(listed.first!)?.place);
    if (middle == null) return;
    final List<DocumentRef> refs = <DocumentRef>[
      for (final TownSpot each in listed.spots)
        if (each.place.flatDistance(middle) <= townViewDistance && _editor.store.document(DocumentKind.npc, each.id) == null)
          DocumentRef(DocumentKind.npc, each.id),
      for (final TownPerson each in _run?.people ?? const <TownPerson>[])
        if (each.distance <= townViewDistance) ...<DocumentRef>[
          ...each.npc.missing,
          for (final String id in jsonStrings(each.npc.json['behaviors']))
            if (_editor.store.document(DocumentKind.behavior, id) == null) DocumentRef(DocumentKind.behavior, id),
        ],
    ];
    final Set<String> keys = <String>{for (final DocumentRef each in refs) each.key};
    if (keys.isEmpty || keys.every(_asked.contains)) return;
    _asked = keys;
    unawaited(session.ensureLoaded(refs));
  }

  TownTab get tab => _editor.phone ? _tab : (_tab == TownTab.town ? TownTab.properties : _tab);
  set tab(TownTab next) {
    _tab = next;
    _editor.changed();
  }

  // --- on the page and off it --------------------------------------------------------

  /// The page shows it.
  bool get here => _shown;

  /// The page shows the town. It goes on from where it was left.
  void enter() {
    if (_shown) return;
    _shown = true;
    if (_editor.phone) _tab = TownTab.town;
    clock.seen = true;
    view.follow();
    _editor.store.addListener(_filesMoved);
    _filesMoved();
    if (!_opened) clock.open(_editor.window, still: _editor.host.page.reducedMotion);
    _opened = true;
    _editor.changed();
  }

  void leave() {
    _shown = false;
    clock.seen = false;
    walks(WalkInput.none);
    view.leave();
    _editor.store.removeListener(_filesMoved);
  }

  /// Files have come, or were edited.
  void _filesMoved() {
    final WorkspaceSnapshot? files = _files;
    if (files == null) return;
    if (_run case final TownRun run when run.people.isNotEmpty) {
      run.update(files);
    } else {
      _begins(files);
    }
    _asks();
    view.stage.touch();
    _tells();
  }

  set world(String next) {
    _world = next;
    _again();
  }

  /// Everybody comes anew, and the player to where he began. He keeps what
  /// "Seen as" gave him.
  void _again() => clock.again(_editor.window);

  // --- from tick to tick -------------------------------------------------------------

  void _passes() {
    final WorkspaceSnapshot? files = _files;
    if (!_shown || files == null) return;
    if (clock.jumps != _jumps) {
      _jumps = clock.jumps;
      _player.anew();
      _begins(files);
    }
    final TownRun? run = this.run;
    if (run == null) return;
    view.meets(run);
    final int to = clock.tick.floor();
    while (run.tick < to) {
      _reaches(run);
      run.step();
      if (run.sent != null) view.meets(run);
    }
    if (run.window != null || run.menu != null) walks(WalkInput.none);
    view.stage.touch();
    _tells();
  }

  bool _draws(double _) {
    final TownRun? run = this.run;
    if (run == null) return false;
    view
      ..meets(run)
      ..draw(run, clock.tick);
    return false;
  }

  /// Tells the page when what it says about the town is new.
  void _tells() {
    final TownRun? run = _run;
    if (run == null) return;
    final Object now = (
      run.lines.length,
      run.lines.lastOrNull,
      run.questions.length,
      run.questions.lastOrNull,
      run.quests.offered,
      run.quests.jobs.map((QuestJob each) => each.line).join('\n'),
      run.window,
      run.stamp,
      run.menu,
      run.problems.length,
      name,
      run.people.length,
    );
    if (now == _told) return;
    _told = now;
    _editor.changed();
  }

  // --- what the person does ------------------------------------------------------------

  bool get _busy => _run?.window != null || _run?.menu != null;

  /// Walks as [input] says. Who rides steers with it.
  void walks(WalkInput input) {
    final TownRun? run = _run;
    if (run == null) return;
    if (!input.idle) _after = null;
    final bool sits = run.seat != null;
    run.steers = sits && !_busy ? (ahead: input.forward, left: input.left) : (ahead: 0, left: 0);
    view.walker.input = sits || _busy ? WalkInput.none : input;
    if (sits && input.sneak) {
      run.leaves();
      _plays();
    }
    view.stage.touch();
  }

  void _plays() {
    if (!clock.playing) clock.play(_editor.window);
  }

  /// Whether a press at [point] meets somebody.
  bool points(StagePoint? point) => point != null && view.personAt(point) != null;

  void press(StagePoint point, {bool attack = false}) => meets(view.personAt(point), attack: attack);

  /// A press on whoever stands before the player.
  void pressAhead({bool attack = false}) {
    if (_run case final TownRun run) meets(view.before(run), attack: attack);
  }

  /// A click on [person], from where the player is or after a walk to him. The
  /// second in a row opens his file.
  void meets(TownPerson? person, {bool attack = false}) {
    _after = null;
    if (person == null || _busy) return;
    final int now = _watch.elapsedMilliseconds;
    final bool again = !attack && _last?.$1 == person && now - _last!.$2 < _double;
    _last = (person, now);
    if (again) return _editor.actions.open(DocumentKind.npc, person.npc.id);
    picked = person.npc.id;
    _named = (person, _run!.tick + nameTicks);
    _after = (person, attack);
    if (!_run!.reaches(person)) view.walkTo(person);
    _plays();
    _reaches(_run!);
    _tells();
    _editor.changed();
  }

  void _reaches(TownRun run) {
    final (TownPerson, bool)? after = _after;
    if (after == null) return;
    final (TownPerson person, bool attack) = after;
    if (run.reaches(person)) {
      _after = null;
      run.press(person, attack: attack);
    } else if (view.walker.wanted == null) {
      _after = null;
    }
  }

  /// Who was pressed last, for a moment.
  String? get name => switch (_named) {
    (final TownPerson person, final int until) when _run != null && _run!.tick < until => guiPlainText(person.name),
    _ => null,
  };

  /// Takes the player to the NPC with the file [id] and shows it in the dock.
  void visit(String id) {
    final TownRun? run = this.run;
    if (run == null) return;
    if (run.personOf(id) == null) {
      final String? world = NpcSubject(id, asMap(_files?.document(DocumentKind.npc, id)?.json), _files).world;
      if (world == null || world == run.world || !run.plan.worlds.contains(world)) return;
      _world = world;
      _begins(_files!);
    }
    picked = id;
    _after = null;
    _run?.visits(id);
    if (_editor.phone) _tab = TownTab.town;
    view.stage.touch();
    _editor.changed();
  }

  /// Runs a press in a window.
  void uses(void Function() work) {
    work();
    _run
      ?..settle()
      ..stamp += 1;
    _tells();
  }

  void closes() {
    _run?.closes();
    _tells();
  }

  /// The answer at [option] to [question], also while the town stands still.
  void answers(TownQuestion question, int option) {
    _run?.answer(question, option);
    _plays();
  }

  /// The digit [at], from 1, answers the last question.
  bool answersAt(int at) {
    final TownQuestion? question = _run?.questions.lastOrNull;
    if (question == null || at < 1 || at > question.options.length) return false;
    answers(question, at - 1);
    return true;
  }

  /// Does what the player would do for a quest.
  void does(void Function(TownRun run) work) {
    if (_run case final TownRun run) work(run);
    _plays();
  }
}

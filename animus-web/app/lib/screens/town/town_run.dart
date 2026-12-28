/// All characters of a workspace together, from tick to tick, with a player
/// who walks among them.
library;

import 'dart:math' as math;

import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_text.dart' show guiPlainText;
import '../../logic/gui/play/event_words.dart';
import '../../logic/gui/play/window_visit.dart';
import '../../logic/gui/shop_viewer.dart';
import '../../logic/motion/look_close.dart';
import '../../logic/motion/place.dart';
import '../../logic/motion/proximity.dart';
import '../../logic/motion/reach.dart';
import '../../logic/motion/speech.dart' show speechLine;
import '../../logic/motion/viewers.dart';
import '../../logic/motion/voxel.dart';
import '../../logic/npc/boss_bar.dart';
import '../../logic/npc/click_answers.dart';
import '../../logic/npc/hire_window.dart';
import '../../logic/npc/mount_seat.dart' show ridePermission, rideSpeed, ridingModuleKey, seatModuleKey, seatPermission;
import '../../logic/npc/npc_health.dart' show HitOutcome;
import '../../logic/offline/dry_run.dart' show sampleContext;
import '../../logic/offline/stage_event.dart';
import '../../mc/theatre/event_effects.dart' show effectLength;
import '../../model/animus_document.dart';
import '../../model/display_name.dart' show DocumentNames;
import '../../model/document_kind.dart';
import '../../state/workspace_repository.dart';
import '../preview/npc_subject.dart';
import 'town_engine.dart';
import 'town_person.dart';
import 'town_place.dart';
import 'town_player.dart';
import 'town_quests.dart';
import 'town_triggers.dart';

/// A line the player reads: as the game writes it, or with a [label] for what
/// is not in the chat.
typedef TownLine = ({int tick, String? label, String words, bool spoken});

/// A question of [npc] that waits for an answer until a tick.
typedef TownQuestion = ({TownPerson npc, String id, List<Object?> options, int until});

/// Something that did not work, and in which file.
typedef TownProblem = ({String npc, String behavior, String words});

/// What an event leaves on the stage for a moment.
typedef TownEffect = ({int id, StageEvent event, Place at, TownPerson? of});

/// Where somebody sits, and whether he steers it.
typedef TownSeat = ({TownPerson on, bool rides});

final class TownRun {
  /// The player begins before the character [first].
  TownRun(this.files, {String? world, String? first, required this.nameOf, TownPlayer? player, this.time = 1000})
    : _wanted = world,
      player = player ?? TownPlayer() {
    this.player.knows(files.documents);
    _plans();
    if (first == null ? plan.start : plan.before(first, away: townStart) ?? plan.start case final TownStand start) {
      feet = start.place;
      yaw = start.yaw;
      _wanted = plan.world;
    }
    for (final TownSpot each in plan.spots) {
      _comes(_subjects[each.id]!);
    }
  }

  /// The ticks of one day, and of the hour at which it begins.
  static const int day = 24000, morning = 6000;

  /// An answer counts as long as the player is no further away, and no later
  /// than this where the choices do not say.
  static const double answerRange = 64;
  static const int answerSeconds = 60;

  static const int _crowd = 100;

  WorkspaceSnapshot files;
  String? _wanted;
  final DocumentNames nameOf;
  final TownPlayer player;
  late final TownEngine engine = TownEngine(this, seed: 7);
  late final TownTriggers triggers = TownTriggers(engine.start);
  late final TownQuests quests = TownQuests(
    _quests,
    player: player,
    memory: engine.memory,
    nameOf: (String npc) => guiPlainText(asString(people.where((TownPerson each) => each.local == npc).firstOrNull?.file['name']) ?? npc),
    tell: (String kind, JsonMap values) => events.add(StageEvent(tick, '', kind, values)),
  );

  late TownPlan plan;
  Map<String, NpcSubject> _subjects = <String, NpcSubject>{};
  final List<TownPerson> people = <TownPerson>[];

  int tick = 0;

  /// The time of the day in ticks, 0 at six in the morning.
  double time;
  bool storm = false;

  /// Whether the weather makes a difference to anybody.
  bool get mindsWeather => people.any((TownPerson each) => each.schedule?.minds ?? false);
  String get world => plan.world;

  // --- the player ----------------------------------------------------------------

  Place feet = Place.zero;
  double yaw = 0, pitch = 0;
  bool sneaks = false;

  /// Forwards and to the left, for somebody he rides.
  ({double ahead, double left}) steers = (ahead: 0, left: 0);
  TownSeat? seat;

  /// Where he has to stand from now on, until the page has put him there.
  TownStand? sent;

  Place get eye => feet + Place(0, sneaks ? 1.27 : 1.62, 0);

  /// What he sees on the screen and reads.
  final List<StageEvent> events = <StageEvent>[];
  final List<TownLine> lines = <TownLine>[];
  int _read = 0;
  static const int _mostLines = 200;

  final List<TownQuestion> questions = <TownQuestion>[];
  final List<TownProblem> problems = <TownProblem>[];
  final List<TownEffect> effects = <TownEffect>[];
  int _effects = 0;

  /// The window over the picture, or the floating menu by its id. [stamp] is
  /// another number once the window shows something else.
  WindowVisit? window;
  int stamp = 0;
  ({String id, JsonMap json})? menu;

  final List<void Function()> _asked = <void Function()>[];
  int? _pressed;
  final Map<String, String> _bars = <String, String>{};

  // --- the files -------------------------------------------------------------------

  JsonMap? find(DocumentKind kind, String id) => switch (files.document(kind, id)?.json) {
    final JsonMap json => json,
    _ => null,
  };

  Map<String, JsonMap> get _quests => <String, JsonMap>{
    for (final AnimusDocument each in files.documents)
      if (each.kind == DocumentKind.quest && each.json is JsonMap) each.id: asMap(each.json),
  };

  void _plans() {
    final Map<String, String> ids = <String, String>{
      for (final AnimusDocument each in files.documents)
        if (each.kind == DocumentKind.npc)
          for (final Object? name in <Object?>[asMap(each.json)['uuid'], asMap(each.json)['id']])
            if (name is String) name: each.id,
    };
    _subjects = <String, NpcSubject>{
      for (final AnimusDocument each in files.documents)
        if (each.kind == DocumentKind.npc && each.json is JsonMap)
          if (NpcSubject(each.id, asMap(each.json), files, npcOf: (String id) => ids[id]) case final NpcSubject npc when npc.json['spawned'] != false)
            each.id: npc,
    };
    plan = TownPlan(
      <TownSpot>[
        for (final NpcSubject each in _subjects.values)
          if (each.home case (final double x, final double y, final double z))
            (id: each.id, world: each.world ?? '', place: Place(x, y, z), yaw: each.look.yawDeg),
      ],
      world: _wanted,
      plain: _plain,
    );
  }

  /// The blocks of a server around the player, for whoever walks there. Where
  /// none are known everybody goes straight on.
  VoxelWorld? get land => _land._around;
  set land(VoxelWorld? next) {
    if (identical(next, land)) return;
    final bool turns = (next == null) != (land == null);
    _land._around = next;
    if (!turns) return;
    for (final TownPerson each in people) {
      each.finds();
    }
  }

  final _Land _land = _Land();
  VoxelWorld? get ways => land == null ? null : _land;

  bool _plain = true;

  /// Whether they stand on a plain, and not on the land of a server.
  set plain(bool value) {
    if (value == _plain) return;
    _plain = value;
    _plans();
    for (final TownPerson each in people) {
      each.lift = plan.liftOf(each.npc.id);
    }
  }

  /// The [files] as an edit left them. Whoever an edit changed begins anew.
  void update(WorkspaceSnapshot files) {
    if (identical(files, this.files)) return;
    final Map<String, NpcSubject> before = _subjects;
    this.files = files;
    player.knows(files.documents);
    quests.quests = _quests;
    _plans();
    for (final TownPerson each in people.toList()) {
      final NpcSubject? next = plan.spotOf(each.npc.id) == null ? null : _subjects[each.npc.id];
      if (next != null && each.stays(before[next.id]!, next)) {
        each.npc = next;
        _bind(each);
      } else {
        _goes(each);
      }
    }
    for (final TownSpot each in plan.spots) {
      if (!people.any((TownPerson person) => person.npc.id == each.id)) _comes(_subjects[each.id]!);
    }
  }

  void _comes(NpcSubject npc) {
    final TownPerson person = TownPerson(this, npc, lift: plan.liftOf(npc.id));
    people.add(person);
    _bind(person, anew: true);
    fires(person, 'spawn');
  }

  void _goes(TownPerson person) {
    people.remove(person);
    triggers.unbind(person.key);
    _bound.remove(person.key);
    engine.drop(person.key);
    questions.removeWhere((TownQuestion each) => each.npc == person);
    if (seat?.on == person) leaves();
  }

  final Map<String, List<JsonMap>> _bound = <String, List<JsonMap>>{};

  void _bind(TownPerson person, {bool anew = false}) {
    final Map<String, JsonMap> behaviors = <String, JsonMap>{
      for (final String id in jsonStrings(person.npc.json['behaviors']))
        if (find(DocumentKind.behavior, id) case final JsonMap json when json['server'] != true) id: json,
    };
    final List<JsonMap>? had = _bound[person.key];
    final List<JsonMap> has = behaviors.values.toList();
    if (!anew && had != null && had.length == has.length && had.indexed.every(((int, JsonMap) each) => identical(each.$2, has[each.$1]))) return;
    if (had != null) engine.drop(person.key);
    _bound[person.key] = has;
    triggers.bind(person.key, behaviors, tick: tick);
  }

  /// By its key, or the id of its file.
  TownPerson? personOf(String? id) {
    if (id == null || id.isEmpty) return null;
    final String key = id.toLowerCase();
    return people.where((TownPerson each) => each.key == key || each.npc.id == id).firstOrNull;
  }

  // --- from tick to tick -----------------------------------------------------------

  void step() {
    tick++;
    time = (time + 1) % day;
    final List<void Function()> asked = _asked.toList();
    _asked.clear();
    for (final void Function() each in asked) {
      each();
    }
    engine.tick();
    quests
      ..adopt()
      ..walked(feet, world);
    // In a crowd those out of sight rest.
    final List<TownPerson> awake = people.length <= _crowd
        ? people.toList()
        : people.where((TownPerson each) => each.place.flatDistance(feet) <= 2 * townViewDistance).toList();
    for (final TownPerson each in awake) {
      if (each.alive) _senses(each);
    }
    triggers.pump(tick);
    _rides();
    for (final TownPerson each in awake) {
      each.step();
      if (each.returns) {
        people.remove(each);
        _comes(each.npc);
      }
    }
    questions.removeWhere((TownQuestion each) => each.until <= tick || !each.npc.alive);
    effects.removeWhere((TownEffect each) => tick - each.event.tick > effectLength(each.event));
    if (window?.passTo(tick) ?? false) stamp++;
    if (tick % 10 == 0) _showBars();
    settle();
  }

  /// Takes in what a press in a window did.
  void settle() {
    if (window?.open == false) window = null;
    for (final StageEvent each in events.skip(_read)) {
      if (eventWords(each, nameOf) case final EventWords words) {
        _line(each.tick, words.words, label: words.label == 'Message' ? null : words.label, spoken: words.spoken);
      }
      if (each.kind == 'teleport' && each.npc.isEmpty) _takes(each);
    }
    // Bars and the sidebar stand until something takes them away.
    final StageEvent? board = events.where((StageEvent each) => each.kind == 'sidebar').lastOrNull;
    events.removeWhere((StageEvent each) => tick - each.tick > 400 && each.kind != 'bossbar' && !identical(each, board));
    _read = events.length;
  }

  void _line(int at, String words, {String? label, required bool spoken}) {
    if (words.trim().isEmpty && label == null) return;
    lines.add((tick: at, label: label, words: words, spoken: spoken));
    if (lines.length > _mostLines) lines.removeAt(0);
  }

  void fires(
    TownPerson person,
    String event, {
    bool Function(JsonMap trigger)? fits,
    JsonMap context = const <String, Object?>{},
    bool byPlayer = false,
    String? entity,
  }) {
    for (final TownTrigger each in triggers.of(person.key, event)) {
      if (fits != null && !fits(each.json)) continue;
      triggers.fire(
        each,
        tick: tick,
        player: byPlayer ? TownPlayer.uuid : null,
        entity: entity,
        context: <String, Object?>{...sampleContext(each.json), ...context},
      );
    }
  }

  void fails(TownTrigger trigger, String words) {
    final TownProblem problem = (npc: personOf(trigger.npc)?.npc.id ?? '', behavior: trigger.behaviorId, words: words);
    problems
      ..remove(problem)
      ..add(problem);
    if (problems.length > 50) problems.removeAt(0);
  }

  // --- who is near whom ------------------------------------------------------------

  static JsonMap _at(Place place) => <String, Object?>{'x': place.x, 'y': place.y, 'z': place.z};
  static JsonMap get _playerSeen => <String, Object?>{'entity': TownPlayer.uuid, 'entity_type': 'minecraft:player', 'entity_name': TownPlayer.name};

  /// Whether the filters of [trigger] take the player as the one it is about.
  bool _admits(JsonMap trigger) =>
      townKeyMatches(asString(trigger['entity']) ?? '*', 'minecraft:player') &&
      townMatches(asString(trigger['named']) ?? '*', TownPlayer.name) &&
      trigger['tag'] == null &&
      trigger['players'] != false &&
      (trigger['permission'] == null || player.permitted('${trigger['permission']}'));

  List<NearCircle> _circles(Iterable<TownTrigger> found) => <NearCircle>[
    for (final TownTrigger each in found) (key: each.key, leaves: each.json['phase'] == 'leave', radius: asDouble(each.json['radius']) ?? 0),
  ];

  void _senses(TownPerson person) {
    final List<TownTrigger> own = triggers.of(person.key, 'proximity').toList(),
        about = triggers.of(person.key, 'entity_proximity').where((TownTrigger each) => _admits(each.json)).toList();
    final bool hidden = !person.shows;
    final (Nearness near, List<String> fired) = person.near.step(
      tick,
      _circles(<TownTrigger>[...own, ...about]),
      npc: person.place,
      player: feet,
      hidden: hidden,
    );
    person.near = near;
    for (final TownTrigger each in <TownTrigger>[...own, ...about]) {
      if (!fired.contains(each.key)) continue;
      final bool sensed = each.event == 'entity_proximity';
      triggers.fire(
        each,
        tick: tick,
        player: TownPlayer.uuid,
        entity: sensed ? TownPlayer.uuid : null,
        context: sensed ? <String, Object?>{..._playerSeen, ..._at(feet), 'phase': each.json['phase'] ?? 'enter'} : const <String, Object?>{},
      );
    }
    if (tick % nearTicks != 0) return;
    final String? touch = hidden ? null : _touch(person);
    if (touch != null && touch != person.touched) {
      fires(
        person,
        'entity_collide',
        byPlayer: true,
        entity: TownPlayer.uuid,
        fits: (JsonMap trigger) => _admits(trigger) && (asString(trigger['contact']) ?? touch) == touch,
        context: <String, Object?>{..._playerSeen, ..._at(feet), 'contact': touch},
      );
    }
    person.touched = touch;
    final List<TownTrigger> meets = triggers.of(person.key, 'npc_proximity').toList();
    if (meets.isEmpty) return;
    for (final TownPerson other in people) {
      if (other == person) continue;
      final List<TownTrigger> wants = meets.where((TownTrigger each) => townMatches(asString(each.json['npc']) ?? '*', other.local)).toList();
      final (Nearness now, List<String> met) = (person.nears[other.key] ?? const Nearness()).step(
        tick,
        _circles(wants),
        npc: person.place,
        player: other.place,
        hidden: !other.alive,
      );
      person.nears[other.key] = now;
      for (final TownTrigger each in wants) {
        if (!met.contains(each.key)) continue;
        triggers.fire(
          each,
          tick: tick,
          entity: other.key,
          context: <String, Object?>{..._at(other.place), 'npc': other.local, 'npc_uuid': other.key, 'phase': each.json['phase'] ?? 'enter'},
        );
      }
    }
  }

  /// Whether the player touches [person], and where.
  String? _touch(TownPerson person) {
    const double half = .3, tall = 1.8, slack = .05;
    final Place at = person.place;
    final double wide = person.wide / 2 + half + slack;
    if ((feet.x - at.x).abs() > wide || (feet.z - at.z).abs() > wide || feet.y > at.y + person.tall + slack || feet.y + tall < at.y) return null;
    return feet.y >= at.y + person.tall - slack ? 'top' : 'side';
  }

  /// The eyes of the others around [person], for one that looks at them.
  Iterable<Place> eyesNear(TownPerson person) => switch (person.attention) {
    final LookClose look when look.npcs =>
      people.where((TownPerson each) => each != person && each.alive && each.place.distance(person.place) <= look.range + 4).map((TownPerson each) => each.eye),
    _ => const <Place>[],
  };

  // --- what behaviors do -------------------------------------------------------------

  static const Set<String> _onScreen = <String>{
    'title', 'actionbar', 'bossbar', 'sidebar', 'message', 'give-item', 'take-item', 'command', 'give-book', //
  };

  /// Whether the player is one of those who notice [event].
  bool _notices(StageEvent event, TownPerson? of) {
    final double? radius = asDouble(event.values['radius']);
    return radius == null || of == null || of.distance <= radius;
  }

  void happens(StageEvent event) {
    final TownPerson? person = personOf(event.npc);
    final JsonMap values = event.values;
    person?.takes(event);
    if (_onScreen.contains(event.kind) && _notices(event, person)) events.add(StageEvent(tick, event.npc, event.kind, values));
    switch (event.kind) {
      case 'say' when person != null:
        _says(person, event);
      case 'choices' when person != null:
        _line(tick, speechLine(person.name, asString(values['prompt']) ?? ''), spoken: true);
        questions
          ..removeWhere((TownQuestion each) => each.npc == person)
          ..add((
            npc: person,
            id: '${values['id']}',
            options: asList(values['options']),
            until: tick + (asInt(values['lifetimeSeconds']) ?? answerSeconds) * 20,
          ));
      case 'open-shop' || 'open-gui':
        _opens(values, person);
      case 'teleport' when values['target'] != 'npc':
        _takes(event);
    }
    if (effectLength(event) > 0 && _notices(event, person)) {
      final Place at = switch (values['at']) {
        [final num x, final num y, final num z] => Place(x.toDouble(), y.toDouble(), z.toDouble()),
        _ when values['atPlayer'] != null || person == null => feet,
        _ => person.place,
      };
      effects.add((id: _effects++, event: StageEvent(tick, event.npc, event.kind, values), at: at, of: values['atPlayer'] == null ? person : null));
    }
  }

  void _says(TownPerson person, StageEvent event) {
    final String words = asString(event.values['text']) ?? '';
    if (event.values['chat'] != false && _notices(event, person)) _line(tick, speechLine(person.name, words), spoken: true);
    final String plain = guiPlainText(words);
    for (final TownPerson each in people) {
      if (each == person || !each.alive) continue;
      final double away = each.place.distance(person.place);
      fires(
        each,
        'npc_speech',
        entity: person.key,
        fits: (JsonMap trigger) =>
            away <= (asDouble(trigger['radius']) ?? 0) &&
            townMatches(asString(trigger['npc']) ?? '*', person.local) &&
            townMatches(asString(trigger['pattern']) ?? '*', plain),
        context: <String, Object?>{'npc': person.local, 'npc_uuid': person.key, 'text': plain},
      );
    }
  }

  /// Takes the player where [event] sends him, in this world.
  void _takes(StageEvent event) {
    final JsonMap values = event.values;
    final String? named = asString(values['world']);
    if (named != null && plan.worlds.contains(named) && named != world) return _line(tick, named, label: 'World', spoken: false);
    final Place? at = switch (values['at']) {
      [final num x, final num y, final num z] => Place(x.toDouble(), y.toDouble(), z.toDouble()),
      _ when values['to'] == 'npc' => personOf(event.npc)?.place,
      _ => null,
    };
    if (at == null) return;
    leaves();
    window?.teleported();
    _stands((place: at, yaw: asDouble(values['yaw']) ?? yaw));
  }

  void _stands(TownStand stand) {
    sent = stand;
    feet = stand.place;
    yaw = stand.yaw;
  }

  /// Takes him before the character [id].
  void visits(String id) {
    final TownPerson? person = personOf(id);
    if (person == null) return;
    leaves();
    if (plan.before(person.npc.id) case final TownStand before when person.place.distance(before.place) < townBefore + 1) return _stands(before);
    final Place way = lookAlong(person.stand().body, 0), at = person.place + Place(way.x, 0, way.z) * townBefore;
    _stands((place: at, yaw: facingFrom(at, person.place)?.yaw ?? yaw));
  }

  void _opens(JsonMap values, TownPerson? person) {
    final String id = '${values['id']}';
    final DocumentKind kind = switch (values['kind']) {
      'shop' => DocumentKind.shop,
      'menu' => DocumentKind.menu,
      'hologram' => DocumentKind.hologram,
      _ => DocumentKind.inventory,
    };
    final JsonMap? json = values['window'] is JsonMap ? asMap(values['window']) : find(kind, id);
    if (json == null) return _line(tick, nameOf(kind, id), label: 'Not here', spoken: false);
    if (kind == DocumentKind.hologram) return;
    window = null;
    menu = null;
    if (kind == DocumentKind.menu) {
      menu = (id: id, json: json);
      return;
    }
    final WindowOpener opener = (player: player.goods, events: events, tick: tick);
    final JsonMap npc = person?.npc.json ?? const <String, Object?>{};
    window = kind == DocumentKind.shop
        ? WindowVisit.shop(
            id,
            json,
            find: find,
            viewer: ShopViewer(refused: player.refused),
            npc: npc,
            rich: player.carries,
            opener: opener,
          )
        : WindowVisit.gui(id, json, find: find, npc: npc, rich: player.carries, opener: opener);
  }

  // --- what the player does ------------------------------------------------------------

  /// Whether a press reaches [person].
  bool reaches(TownPerson person) {
    final Place low = person.place - Place(person.wide / 2, 0, person.wide / 2), high = person.place + Place(person.wide / 2, person.tall, person.wide / 2);
    double beyond(double at, double from, double to) => at < from ? from - at : math.max(0, at - to);
    return Place(beyond(eye.x, low.x, high.x), beyond(eye.y, low.y, high.y), beyond(eye.z, low.z, high.z)).length <= pressReach;
  }

  /// A right click on [person], or a hit.
  void press(TownPerson person, {bool attack = false}) => _asked.add(() => _press(person, attack: attack));

  void _press(TownPerson pressed, {required bool attack}) {
    if (!pressed.alive || pressed.hides || _pressed != null && tick - _pressed! < pressTicks) return;
    _pressed = tick;
    final TownPerson? target = personOf(asString(pressed.npc.json['clickRedirect']));
    final TownPerson person = target != null && target.alive && !target.hides ? target : pressed;
    final JsonMap context = <String, Object?>{'action': attack ? 'attack' : 'interact', 'sneaking': sneaks, 'hand': 'main_hand'};
    if (!attack) person.clicked();
    bool kept = false;
    for (final TownTrigger each in triggers.of(person.key, 'interaction')) {
      if (!clickStarts(asString(each.json['action']) ?? 'interact', attack ? 'attack' : 'interact', sneaking: sneaks)) continue;
      triggers.fire(each, tick: tick, player: TownPlayer.uuid, context: context);
      kept = kept || engine.keeps(each.behaviorId, each.json, person, context);
    }
    if (!kept) _answers(person, attack: attack, own: person == pressed);
    if (attack) _hits(pressed);
  }

  void _answers(TownPerson person, {required bool attack, required bool own}) {
    final List<ClickStep> steps = clickSteps(
      person.npc.json,
      attack: attack,
      behaviors: const <String, JsonMap>{},
      quests: const <String>{''},
      sneaking: sneaks,
      own: own,
    );
    final JsonMap modules = asMap(person.npc.json['modules']);
    bool may(String module, String otherwise) => player.permitted(asString(asMap(modules[module])['permission']) ?? otherwise);
    for (final ClickStep step in steps) {
      switch (step.part) {
        case ClickPart.pause || ClickPart.behavior:
          continue;
        case ClickPart.quest:
          if (!quests.clicked(person.local)) continue;
        case ClickPart.hire:
          _opens(<String, Object?>{'id': 'hire', 'window': hireWindow(person.npc.json)}, person);
        case ClickPart.shop:
          _opens(<String, Object?>{'kind': 'shop', 'id': step.id}, person);
        case ClickPart.gui:
          _opens(<String, Object?>{'kind': asMap(asMap(modules['animus:gui'])['open'])['kind'] ?? 'inventory', 'id': step.id}, person);
        case ClickPart.ride:
          if (!may(ridingModuleKey, ridePermission)) continue;
          seat = (on: person, rides: true);
        case ClickPart.seat:
          if (!may(seatModuleKey, seatPermission)) continue;
          seat = (on: person, rides: false);
      }
      return;
    }
  }

  void _hits(TownPerson person) {
    final HitOutcome outcome = person.hit();
    if (outcome == HitOutcome.nothing) return;
    if (person.health.words(person.name) case final String words) events.add(StageEvent(tick, '', 'actionbar', <String, Object?>{'text': words}));
    fires(person, 'damage', byPlayer: true, context: <String, Object?>{'damage': 1.0, 'attacker': TownPlayer.uuid, 'attacker_type': 'player'});
    if (outcome != HitOutcome.dies) return;
    fires(person, 'death', byPlayer: true, context: <String, Object?>{'killer': TownPlayer.uuid, 'killer_type': 'player'});
    quests.killed(person.local);
    if (seat?.on == person) leaves();
  }

  /// Gives the answer at [option] to [question].
  void answer(TownQuestion question, int option) => _asked.add(() {
    if (!questions.contains(question) || question.npc.distance > answerRange) return;
    questions.remove(question);
    final JsonMap chosen = asMap(question.options[option]);
    _line(tick, asString(chosen['text']) ?? '', label: 'You', spoken: true);
    fires(question.npc, 'dialogue_choice', byPlayer: true, fits: (JsonMap trigger) => trigger['dialogue'] == question.id && trigger['choice'] == chosen['id']);
  });

  void answersQuest({required bool accepts}) => _asked.add(() => quests.answer(accepts: accepts));
  void does(QuestJob job) => _asked.add(() => quests.does(job));

  void closes() {
    window?.close();
    window = null;
    menu = null;
    settle();
  }

  /// Gets off whoever carries him.
  void leaves() {
    final TownSeat? left = seat;
    if (left == null) return;
    seat = null;
    if (left.rides) left.on.free();
    final Place side = lookAlong(yaw + 90, 0), at = left.on.place + Place(side.x, 0, side.z) * (left.on.wide / 2 + .5);
    _stands((place: at, yaw: yaw));
  }

  void _rides() {
    final TownSeat? seat = this.seat;
    if (seat == null) return;
    if (seat.rides) {
      final double speed = asDouble(asMap(asMap(seat.on.npc.json['modules'])[ridingModuleKey])['speed']) ?? rideSpeed;
      final Place ahead = lookAlong(yaw, 0), left = lookAlong(yaw - 90, 0);
      final Place way = Place(ahead.x, 0, ahead.z) * steers.ahead + Place(left.x, 0, left.z) * steers.left;
      seat.on.ride(seat.on.place + (way.length > 1 ? way * (1 / way.length) : way) * (speed / 20));
    }
    feet = seat.on.seatPlace ?? feet;
  }

  void _showBars() {
    final Map<String, String> shown = <String, String>{};
    for (final TownPerson each in people) {
      if (!each.alive || !bossBarShows(each.theatre.file, player.seen, each.distance)) continue;
      final StageEvent? bar = bossBarEvent(each.theatre.file, health: each.health.left, maximum: each.health.most, tick: tick);
      if (bar == null) continue;
      final String id = 'npc ${each.key}';
      shown[id] = '${bar.values}';
      if (_bars[id] != shown[id]) _bar(id, bar.values);
    }
    for (final String each in _bars.keys) {
      if (!shown.containsKey(each)) _bar(each, const <String, Object?>{'remove': true});
    }
    _bars
      ..clear()
      ..addAll(shown);
  }

  void _bar(String id, JsonMap values) {
    events.removeWhere((StageEvent each) => each.kind == 'bossbar' && each.values['id'] == id);
    _bars.remove(id);
    if (values['remove'] == true) return;
    events.insert(0, StageEvent(tick, '', 'bossbar', <String, Object?>{...values, 'id': id}));
  }
}

/// The land as it is known now, for a way that was begun before.
final class _Land implements VoxelWorld {
  VoxelWorld? _around;

  @override
  Voxel? at(int x, int y, int z) => _around?.at(x, y, z);

  @override
  bool loaded(int fromX, int fromZ, int toX, int toZ) => _around?.loaded(fromX, fromZ, toX, toZ) ?? false;
}

/// Who answers a click on an NPC, in the order the server asks them
/// (`ClickOrder`): every behavior with an interaction trigger
/// for that click starts, and one whose trigger has a `consume` check keeps
/// the click while it holds; then the first of hiring, a quest that has
/// something for the player, the shop and the GUI opens; riding, then the
/// seat, get only a plain right-click nothing else took. Pure Dart.
library;

import '../gui/gui_json.dart';
import '../quest/quest_marks.dart';
import '../words.dart';
import 'mount_seat.dart';

/// A plain click: no sneaking, as most players click.
enum NpcClick {
  right('Right-click'),
  left('Left-click');

  const NpcClick(this.label);

  final String label;
}

/// What answers one kind of click on an NPC.
class ClickAnswers {
  const ClickAnswers(this.answering, this.line, {this.conflict = false, this.blocked = const <String>[]});

  /// Everything that answers, in the order the server asks: behaviors by
  /// name, then hiring, quests, the shop, the GUI, riding and the seat.
  final List<String> answering;

  /// One sentence on who gets the click; null when one thing or nothing
  /// answers it.
  final String? line;

  /// Something answers that never gets the click.
  final bool conflict;

  /// Those of [answering] that never get the click.
  final List<String> blocked;
}

/// Who is asked about a click, as `ClickOrder` on the server. The route's
/// pause never takes one; the modules are hiring, quests, the shop and the GUI.
enum ClickTaker { pause, behaviors, modules, ride, seat }

/// Who is asked, in order, until one takes the click. [own] is false when
/// the NPC hands its clicks to another, which then answers all but the ride and
/// the seat.
List<ClickTaker> clickOrder({required bool attack, bool sneaking = false, bool mainHand = true, bool own = true}) => <ClickTaker>[
      if (!attack) ClickTaker.pause,
      ClickTaker.behaviors,
      ClickTaker.modules,
      if (!attack && mainHand && own && !sneaking) ClickTaker.ride,
      if (!attack && mainHand && own) ClickTaker.seat,
    ];

/// Whether an interaction trigger for [action] starts on [pressed]:
/// `interact`, `attack`, `drop` or `swap_hands`.
bool clickStarts(String action, String pressed, {bool sneaking = false}) {
  if (action == 'any') return pressed == 'interact' || pressed == 'attack';
  if (action.startsWith('sneak_')) return sneaking && action == 'sneak_$pressed';
  return action == pressed;
}

/// Whether a click module's `openOn`, right by default, takes a click.
bool clickOpens(Object? openOn, {required bool attack}) => switch (openOn) {
      'both' => true,
      'left' => attack,
      _ => !attack,
    };

/// What a click reaches on an NPC.
enum ClickPart { pause, behavior, hire, quest, shop, gui, ride, seat }

/// One thing a click reaches. [id] names the behavior, quest or shop, or what
/// the GUI module opens; [consumes] when its consume check may keep the click.
typedef ClickStep = ({ClickPart part, String id, bool consumes});

/// Everything a click reaches on [npc], its definition with its trait groups
/// merged in, in the server's order. Pause and behaviors come beside what
/// follows them; from hiring on only the first that has something takes it.
List<ClickStep> clickSteps(
  JsonMap npc, {
  required bool attack,
  required Map<String, JsonMap> behaviors,
  Set<String> quests = const <String>{},
  bool sneaking = false,
  bool own = true,
}) {
  final JsonMap modules = asMap(npc['modules']);
  ClickStep step(ClickPart part, [String id = '', bool consumes = false]) => (part: part, id: id, consumes: consumes);
  Iterable<ClickStep> started() sync* {
    for (final Object? id in asList(npc['behaviors'])) {
      if (id is! String) continue;
      final List<JsonMap> clicks = <JsonMap>[
        for (final Object? trigger in asList(behaviors[id]?['triggers']))
          if (asMap(trigger)['event'] == 'interaction' && clickStarts(asString(asMap(trigger)['action']) ?? 'interact', attack ? 'attack' : 'interact', sneaking: sneaking))
            asMap(trigger),
      ];
      if (clicks.isNotEmpty) yield step(ClickPart.behavior, id, clicks.any((JsonMap trigger) => trigger.containsKey('consume')));
    }
  }

  Iterable<ClickStep> opened() sync* {
    final Object? hire = modules['animus:hire'];
    if (!attack && hire is JsonMap && hire['enabled'] != false) yield step(ClickPart.hire);
    if (!attack) yield* (quests.toList()..sort()).map((String quest) => step(ClickPart.quest, quest));
    final JsonMap shop = asMap(modules['animus:shop']), window = asMap(asMap(modules['animus:gui'])['open']);
    if (asString(shop['shop']) case final String id when id.isNotEmpty && clickOpens(shop['openOn'], attack: attack)) yield step(ClickPart.shop, id);
    if (window.isNotEmpty && clickOpens(window['openOn'], attack: attack)) yield step(ClickPart.gui, asString(window['id']) ?? '');
  }

  return <ClickStep>[
    for (final ClickTaker taker in clickOrder(attack: attack, sneaking: sneaking, own: own))
      ...switch (taker) {
        ClickTaker.pause => <ClickStep>[if (asMap(asMap(modules['animus:navigation'])['pause'])['onClick'] == true) step(ClickPart.pause)],
        ClickTaker.behaviors => started(),
        ClickTaker.modules => opened(),
        ClickTaker.ride => <ClickStep>[if (ridingOn(modules)) step(ClickPart.ride)],
        ClickTaker.seat => <ClickStep>[if (seatTakes(modules[seatModuleKey], sneaking: sneaking)) step(ClickPart.seat)],
      },
  ];
}

/// [names] as a list read aloud: "A", "A and B", "A, B and C".
String _spoken(List<String> names) => names.length < 2 ? names.join() : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';

/// A definite opener: its name, what the line says when it wins, and what
/// it says after a quest's "else".
typedef _Opener = ({String name, String wins, String otherwise});

/// What answers [click] on [npc], its definition with its trait groups
/// merged in. [behaviors] holds the workspace's behaviors by id; a behavior
/// it lacks is left out. [questNames] are the quests that give, take in or
/// have a talk objective at this NPC.
ClickAnswers clickAnswers(
  JsonMap npc,
  NpcClick click, {
  required Map<String, JsonMap> behaviors,
  required String Function(String id) behaviorName,
  required String Function(String id) shopName,
  Set<String> questNames = const <String>{},
}) {
  final List<ClickStep> steps = clickSteps(npc, attack: click == NpcClick.left, behaviors: behaviors, quests: questNames);
  final List<String> starting = <String>[], consuming = <String>[], quests = <String>[];
  final List<_Opener> after = <_Opener>[], later = <_Opener>[];
  for (final ClickStep step in steps) {
    switch (step.part) {
      case ClickPart.pause:
        break;
      case ClickPart.behavior:
        starting.add(behaviorName(step.id));
        if (step.consumes) consuming.add(behaviorName(step.id));
      case ClickPart.hire:
        after.add((name: 'hiring', wins: 'opens hiring', otherwise: 'hiring'));
      case ClickPart.quest:
        quests.add(step.id);
      case ClickPart.shop:
        later.add((name: shopName(step.id), wins: 'opens ${shopName(step.id)}', otherwise: shopName(step.id)));
      case ClickPart.gui:
        later.add((name: 'the GUI', wins: 'opens the GUI', otherwise: 'the GUI'));
      case ClickPart.ride:
        later.add((name: 'riding', wins: 'lets the player ride it', otherwise: 'the player rides it'));
      case ClickPart.seat:
        later.add((name: 'the seat', wins: 'seats the player', otherwise: 'the player sits on it'));
    }
  }
  // Hiring is asked before quests; whatever comes first after them wins.
  final List<_Opener> definite = <_Opener>[...after, ...later];
  final List<String> answering = <String>[
    ...starting,
    ...after.map((_Opener opener) => opener.name),
    ...quests,
    ...later.map((_Opener opener) => opener.name),
  ];
  if (answering.length < 2) return ClickAnswers(answering, null);
  final List<String> parts = <String>[];
  if (starting.isNotEmpty) parts.add('starts ${_spoken(starting)}');
  final List<String> blocked;
  if (after.isNotEmpty) {
    // Hiring takes every right-click before a quest is asked.
    parts.add(after.first.wins);
    blocked = <String>[...quests, ...definite.skip(1).map((_Opener opener) => opener.name)];
  } else if (quests.isNotEmpty) {
    final String quest = quests.length == 1 ? '${quests.single} when it has' : '${quests.join(' or ')} when one has';
    final _Opener? next = definite.firstOrNull;
    parts.add('opens $quest something for the player${next == null ? '' : ', else ${next.otherwise}'}');
    blocked = <String>[for (final _Opener opener in definite.skip(1)) opener.name];
  } else if (definite.isNotEmpty) {
    parts.add(definite.first.wins);
    blocked = <String>[for (final _Opener opener in definite.skip(1)) opener.name];
  } else {
    blocked = const <String>[];
  }
  final StringBuffer line = StringBuffer('${click.label} ${parts.join(', then ')}.');
  if (blocked.isNotEmpty) line.write(' ${capital(_spoken(blocked))} never ${blocked.length == 1 ? 'gets' : 'get'} it.');
  if (consuming.isNotEmpty && answering.length > starting.length) {
    line.write(' ${_spoken(consuming)} ${consuming.length == 1 ? 'keeps' : 'keep'} the click when ${consuming.length == 1 ? 'its' : 'their'} consume check holds.');
  }
  return ClickAnswers(answering, line.toString(), conflict: blocked.isNotEmpty, blocked: blocked);
}

/// Whether [quest] ever answers a click on the NPC with local id [npc]: it
/// gives the quest, takes it in, or has a talk or bring objective there. Where a
/// player is on it decides `questMarks`.
bool questAsks(JsonMap quest, String npc) {
  if (asList(quest['givers']).contains(npc) || quest['turnIn'] == npc) return true;
  for (final Object? stage in asList(quest['stages'])) {
    for (final Object? objective in asList(asMap(stage)['objectives'])) {
      if (asMap(objective)['npc'] == npc && questTalkTypes.contains(asMap(objective)['type'])) return true;
    }
  }
  return false;
}

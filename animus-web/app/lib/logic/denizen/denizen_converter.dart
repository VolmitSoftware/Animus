/// A line-for-line copy of core's `DenizenConverter`: Denizen scripts and flags become Animus behaviors in the
/// `denizen` namespace, chest GUIs and behavior state, with the same staged bytes as the server. Assignment and
/// interact scripts become NPC behaviors; task scripts routines and manual-run behaviors, procedures routines that
/// return a value; world, command and book scripts server behaviors; inventory scripts chest GUIs. Everything that does
/// not convert is listed in the report with its reason. See wiki animus/13-migrating-from-citizens.
library;

import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import '../citizens/behavior_nodes.dart';
import '../data_folder_export.dart';

import '../citizens/citizens_converter.dart' show importOutputHash;
import '../citizens/java_json.dart';
import '../citizens/java_lang.dart';
import '../citizens/snake_yaml.dart';
import '../conversion.dart';
import 'behavior_limits.dart';
import 'denizen_args.dart';
import 'denizen_flags.dart';
import 'denizen_scripts.dart';

part 'denizen_assignments.dart';
part 'denizen_attributes.dart';
part 'denizen_branches.dart';
part 'denizen_calls.dart';
part 'denizen_commands.dart';
part 'denizen_conditions.dart';
part 'denizen_containers.dart';
part 'denizen_data.dart';
part 'denizen_effects.dart';
part 'denizen_events.dart';
part 'denizen_expressions.dart';
part 'denizen_items.dart';
part 'denizen_memory.dart';
part 'denizen_model.dart';
part 'denizen_output.dart';
part 'denizen_procedures.dart';
part 'denizen_tags.dart';
part 'denizen_talk.dart';
part 'denizen_worlds.dart';

const int denizenConverterVersion = 10;

/// Why `on damaged` stays: run as Denizen runs it, player steps would reach whoever hit, and some blasts would not run it.
const String _onDamaged = "Denizen runs it with no player for any entity's hit; an Animus damage trigger gives the run the player who hit and names no attacker for blasts no player or mob caused";

/// The author a converted book gets when its Denizen author is blank.
const String _blankBookAuthor = 'Server';
const String _namespace = 'denizen';
const int denizenMaximumFiles = 512;
const int denizenMaximumPlayers = 10000;
const int _maximumStateKeys = 128;
const int _maximumText = 1024;
const int _defaultRadius = 5;
const String _stateRoot = 'state/behavior-state/';
const String _guiRoot = 'guis/denizen/';
const String _noNpc = 'server behaviors have no NPC';
const String _keyCharacters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
const Set<String> _scriptTypes = <String>{'task', 'procedure', 'command', 'assignment', 'interact', 'world'};
const List<String> _itemKeys = <String>['type', 'material', 'display name', 'lore', 'debug'];

final RegExp _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');
final RegExp _name = RegExp(r'^[a-z0-9][a-z0-9_-]{0,63}$');
final RegExp _javaSpaces = RegExp('[ \t\n\x0B\f\r]+');
final Map<String, RegExp> _patterns = <String, RegExp>{};

/// Java `String.matches`: the whole text matches the pattern.
bool _full(String pattern, String text) => (_patterns[pattern] ??= RegExp('^(?:$pattern)\$')).hasMatch(text);

/// Java `replaceAll("\\s+", " ").trim()` after lowercasing.
String _collapse(String text) => javaTrim(text.toLowerCase().replaceAll(_javaSpaces, ' '));

class DenizenImportException implements Exception {
  const DenizenImportException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// What a Denizen data folder holds: scripts by path under `scripts/`, the Citizens save it binds to, and the flags.
class DenizenInput {
  DenizenInput({Map<String, String>? scripts, this.citizens, this.serverFlags, Map<String, String>? playerFlags, this.notables})
      : scripts = SplayTreeMap<String, String>.of(scripts ?? <String, String>{}),
        playerFlags = SplayTreeMap<String, String>.of(playerFlags ?? <String, String>{});

  final SplayTreeMap<String, String> scripts;
  final String? citizens;
  final String? serverFlags;
  final SplayTreeMap<String, String> playerFlags;

  /// The text of Denizen's notables.yml, whose noted cuboids and ellipsoids area events use.
  final String? notables;
}

/// A converted folder: [files] maps each path under `imports/denizen/<id>/` to its text.
class DenizenPreview {
  const DenizenPreview(this.id, this.files, this.report, this.input);

  final String id;
  final SplayTreeMap<String, String> files;
  final JObject report;
  final DenizenInput input;

  int _count(String key) => (report.get(key)! as JInt).value.toInt();
  int get behaviors => _count('behaviors');
  int get bindings => report.object('bindings')!.length;
  int get preserved => (report.get('preserved')! as JArray).length;
  int get flagsPreserved => (report.object('flags')!.get('preserved')! as JInt).value.toInt();

  int get flagsImported {
    int total = 0;
    for (final JElement count in report.object('flags')!.object('imported')!.members.values) {
      total += (count as JInt).value.toInt();
    }
    return total;
  }

  /// The files to unzip into the data folder: the Denizen folder under `imports/denizen/` and the staged tree.
  Map<String, Uint8List> bundle() => <String, Uint8List>{
        for (final MapEntry<String, String> script in input.scripts.entries) 'imports/denizen/scripts/${script.key}': javaUtf8(script.value),
        if (input.serverFlags != null) 'imports/denizen/server_flags.dat': javaUtf8(input.serverFlags!),
        if (input.notables != null) 'imports/denizen/notables.yml': javaUtf8(input.notables!),
        for (final MapEntry<String, String> player in input.playerFlags.entries) 'imports/denizen/player_flags/${player.key}.dat': javaUtf8(player.value),
        for (final MapEntry<String, String> file in files.entries) 'imports/denizen/$id/${file.key}': javaUtf8(file.value),
      };

  /// `ImportDigest.outputHash` over the staged tree.
  String outputHash() => importOutputHash(<String, Uint8List>{
        for (final MapEntry<String, String> file in files.entries) file.key: javaUtf8(file.value),
      });
}

/// The data-folder bundle as a zip with entries in path order, stamped with [modified] (the export time by default).
Uint8List denizenBundleZip(DenizenPreview preview, {DateTime? modified}) => zipFiles(preview.bundle(), modified: modified);

DenizenPreview convertDenizen(DenizenInput input) => runConversion(denizenSteps(input));

/// [convertDenizen] with a step for each script.
Iterable<ConversionStep<DenizenPreview>> denizenSteps(DenizenInput input) => _Converter().run(input);

class _Converter {
  _Converter() {
    expressions = _Expressions(this);
    commands = _Commands(this, expressions);
  }

  final SplayTreeMap<String, DenizenContainer> containers = SplayTreeMap<String, DenizenContainer>();
  final SplayTreeMap<String, _Interact> interacts = SplayTreeMap<String, _Interact>();
  final SplayTreeMap<String, String> sounds = SplayTreeMap<String, String>();
  final SplayTreeMap<String, _Outcome> outcomes = SplayTreeMap<String, _Outcome>();
  final List<String> issues = <String>[];
  final JArray preserved = JArray();
  final SplayTreeMap<String, String> slugs = SplayTreeMap<String, String>();
  final Set<String> usedSlugs = <String>{};
  final List<_Npc> npcs = <_Npc>[];
  final SplayTreeMap<String, String> guis = SplayTreeMap<String, String>();
  final SplayTreeSet<String> serverBehaviors = SplayTreeSet<String>();

  /// Behaviors with a guard or stop that did not convert, and those lines; never bound or enabled by the import.
  final SplayTreeMap<String, _Doc> heldBehaviors = SplayTreeMap<String, _Doc>();

  /// World behaviors of NPC events, bound to every NPC.
  final SplayTreeSet<String> clickBehaviors = SplayTreeSet<String>();

  /// Literal values scripts and NPC data give each flag, by `scope:name`; filled on first use.
  SplayTreeMap<String, SplayTreeSet<String>>? _flagValues;
  final SplayTreeMap<String, List<String>> guards = SplayTreeMap<String, List<String>>();

  /// Noted areas by lowercase name: notables.yml first, then literal `note ... as:name` lines of scripts.
  final SplayTreeMap<String, _Note> notes = SplayTreeMap<String, _Note>();
  late final _Expressions expressions;
  late final _Commands commands;

  Iterable<ConversionStep<DenizenPreview>> run(DenizenInput input) sync* {
    if (input.scripts.length > denizenMaximumFiles) throw const DenizenImportException('More than $denizenMaximumFiles Denizen script files');
    if (input.playerFlags.length > denizenMaximumPlayers) throw const DenizenImportException('More than $denizenMaximumPlayers Denizen player flag files');
    final JObject sources = JObject();
    for (final MapEntry<String, String> file in input.scripts.entries) {
      sources.addString('scripts/${file.key}', sha256Hex(file.value));
    }
    if (input.citizens != null) sources.addString('citizens', sha256Hex(input.citizens!));
    if (input.serverFlags != null) sources.addString('server_flags.dat', sha256Hex(input.serverFlags!));
    if (input.notables != null) sources.addString('notables.yml', sha256Hex(input.notables!));
    for (final MapEntry<String, String> file in input.playerFlags.entries) {
      sources.addString('player_flags/${file.key}.dat', sha256Hex(file.value));
    }
    final String id = sha256Hex('animus-denizen-v$denizenConverterVersion\n$sources');

    for (final MapEntry<String, String> file in input.scripts.entries) {
      final DenizenParsed parsed = parseDenizenScripts(file.key, file.value);
      issues.addAll(parsed.issues);
      for (final DenizenContainer container in parsed.containers) {
        final String key = container.name.toLowerCase();
        if (containers.containsKey(key)) {
          issues.add('${container.file}:${container.line}: script ${container.name} is defined again; the first definition in ${containers[key]!.file} is used');
          preserve(container.file, container.line, container.name, 'container', container.type, '', 'script name defined twice; Denizen also refuses duplicates');
          continue;
        }
        containers[key] = container;
      }
    }
    for (final DenizenContainer container in containers.values) {
      slug(container.name);
    }
    for (final DenizenContainer container in containers.values) {
      if (container.type == 'interact') interacts[container.name.toLowerCase()] = interact(container);
    }
    if (input.citizens != null) readNpcs(input.citizens!);
    if (input.notables != null) notes.addAll(_notables(yaml(input.notables!), issues));
    for (final DenizenContainer container in containers.values) {
      collectNotes(container.body);
    }

    final SplayTreeMap<String, DenizenFlagValues> playerValues = SplayTreeMap<String, DenizenFlagValues>();
    for (final MapEntry<String, String> file in input.playerFlags.entries) {
      playerValues[file.key] = denizenFlagFile(file.value);
    }
    final DenizenFlagValues? serverValues = input.serverFlags == null ? null : denizenFlagFile(input.serverFlags!);

    final SplayTreeMap<String, String> files = SplayTreeMap<String, String>();
    final SplayTreeMap<String, List<String>> bindings = SplayTreeMap<String, List<String>>();
    final SplayTreeMap<String, List<String>> heldNpcs = SplayTreeMap<String, List<String>>();
    final JObject behaviorStatus = JObject();
    final SplayTreeMap<String, String> documents = SplayTreeMap<String, String>();
    // Values come first: other scripts read data, give items and books and open inventories by name.
    for (final DenizenContainer container in containers.values) {
      switch (container.type) {
        case 'data':
          record(container, container.line, 'container', 'data', container.name, true, '');
        case 'item':
          itemContainer(container);
        case 'book':
          bookContainer(container, documents);
        case 'inventory':
          inventoryContainer(container);
        default:
          break;
      }
    }
    int read = 0;
    for (final DenizenContainer container in containers.values) {
      yield ConversionStep<DenizenPreview>(read++, containers.length);
      switch (container.type) {
        case 'data':
        case 'item':
        case 'book':
        case 'inventory':
          break;
        case 'task':
          task(container, documents);
        case 'procedure':
          procedureContainer(container);
        case 'assignment':
          assignment(container, documents);
        case 'interact':
          interactDocument(interacts[container.name.toLowerCase()]!, documents);
        case 'world':
          world(container, documents);
        case 'command':
          commandContainer(container, documents);
        default:
          preserveContainer(
              container,
              switch (container.type) {
                'format' => "format scripts shape Denizen's own chat output; Animus messages are written out in full",
                'economy' => 'economy scripts provide a Vault economy; Animus has none to provide',
                'enchantment' => 'custom enchantments have no Animus equivalent',
                'map' => 'map scripts draw on map items; Animus has no map renderer',
                _ => 'no Animus equivalent for ${container.type} scripts',
              });
      }
    }
    for (final _Npc npc in npcs) {
      final List<String> bound = <String>[];
      for (final String assignment in npc.assignments) {
        final DenizenContainer? container = containers[assignment];
        if (container == null || container.type != 'assignment') {
          issues.add('${npc.id}: assignment $assignment is not an assignment script here');
          continue;
        }
        final String own = behaviorId('assignment', container);
        if (documents.containsKey(own) && !bound.contains(own)) bound.add(own);
        for (final DenizenContainer listed in interactList(container)) {
          final String other = behaviorId('interact', listed);
          if (documents.containsKey(other) && !bound.contains(other)) bound.add(other);
        }
      }
      for (final String click in clickBehaviors) {
        if (documents.containsKey(click) && !bound.contains(click)) bound.add(click);
      }
      for (final String problem in npc.problems) {
        issues.add('${npc.id}: $problem');
      }
      for (final String behavior in bound) {
        if (heldBehaviors.containsKey(behavior)) heldNpcs.putIfAbsent(behavior, () => <String>[]).add(npc.id);
      }
      bound.removeWhere(heldBehaviors.containsKey);
      if (bound.isNotEmpty) bindings[npc.id] = bound;
    }
    for (final MapEntry<String, String> document in documents.entries) {
      files['behaviors/${document.key.replaceAll(':', '/')}.json'] = document.value;
    }
    for (final MapEntry<String, String> gui in guis.entries) {
      files['$_guiRoot${gui.key}.json'] = gui.value;
    }

    final SplayTreeMap<String, SplayTreeMap<String, JObject>> state = SplayTreeMap<String, SplayTreeMap<String, JObject>>();
    final SplayTreeMap<String, int> imported = SplayTreeMap<String, int>();
    for (final String scope in <String>['global', 'npc', 'player', 'relationship']) {
      imported[scope] = 0;
    }
    int preservedFlags = 0;
    for (final MapEntry<String, DenizenFlagValues> player in playerValues.entries) {
      final String source = 'player_flags/${player.key}.dat';
      if (!_uuid.hasMatch(player.key)) {
        issues.add('$source: the file name is not a lowercase player UUID; its flags are kept');
        preservedFlags += player.value.flags.length;
        for (final DenizenFlag flag in player.value.flags.values) {
          preserve(source, 0, '', 'flag', flag.name, '', 'the file name is not a player UUID');
        }
        continue;
      }
      preservedFlags += importFlags(source, player.value, 'player', null, player.key, state, imported);
    }
    if (serverValues != null) preservedFlags += importFlags('server_flags.dat', serverValues, 'global', null, null, state, imported);
    for (final _Npc npc in npcs) {
      if (npc.flags.isEmpty) continue;
      preservedFlags += importFlags('citizens:${npc.id}', denizenFlagMapping(npc.flags), 'npc', npc.uuid, null, state, imported);
    }
    for (final MapEntry<String, List<String>> guard in guards.entries) {
      final SplayTreeMap<String, JObject> document = state.putIfAbsent(_statePath('npc', guard.key, null), () => SplayTreeMap<String, JObject>());
      for (final String flag in guard.value) {
        if (document.length >= _maximumStateKeys && !document.containsKey(flag)) {
          issues.add('${guard.key}: no room for the guard flag $flag; its on assignment runs again on the next spawn');
          continue;
        }
        document[flag] = JObject()
          ..addString('type', 'boolean')
          ..addBool('value', true);
        imported['npc'] = imported['npc']! + 1;
      }
    }
    for (final MapEntry<String, SplayTreeMap<String, JObject>> document in state.entries) {
      files[document.key] = _stateDocument(document.key, document.value);
    }

    final JObject report = JObject()
      ..addInt('schemaVersion', 1)
      ..addInt('converterVersion', denizenConverterVersion)
      ..addString('importId', id)
      ..addString('notice',
          'Data conversion only. Apply lists the generated behaviors on their NPCs and turns the server behaviors on, except held behaviors, whose guard did not convert.')
      ..add('sources', sources)
      ..addInt('behaviors', documents.length)
      ..add('containers', containerCounts())
      ..add('commands', counts('command', 'converted', 'preserved'))
      ..add('events', counts('event', 'converted', 'preserved'))
      ..add('tags', tagCounts());
    final JObject importedCounts = JObject();
    for (final MapEntry<String, int> count in imported.entries) {
      importedCounts.addInt(count.key, count.value);
    }
    report.add(
        'flags',
        JObject()
          ..add('imported', importedCounts)
          ..addInt('preserved', preservedFlags));
    final JObject bound = JObject();
    for (final MapEntry<String, List<String>> binding in bindings.entries) {
      bound.add(binding.key, JArray(<JElement>[for (final String behavior in binding.value) JString(behavior)]));
    }
    report.add('bindings', bound);
    final JObject npcUuids = JObject();
    for (final _Npc npc in npcs) {
      if (bindings.containsKey(npc.id)) npcUuids.addString(npc.id, npc.uuid);
    }
    report.add('npcUuids', npcUuids);
    for (final String document in documents.keys) {
      behaviorStatus.addString(document, heldBehaviors.containsKey(document) ? 'held' : partial(document) ? 'partial' : 'complete');
    }
    report.add('behaviorStatus', behaviorStatus);
    final JObject heldReport = JObject();
    for (final MapEntry<String, _Doc> held in heldBehaviors.entries) {
      if (!documents.containsKey(held.key)) continue;
      final JObject entry = JObject();
      if (held.value.server) entry.addBool('server', true);
      entry
        ..add('lines', JArray(<JElement>[for (final String line in held.value.held) JString(line)]))
        ..add('npcs', JArray(<JElement>[for (final String npc in heldNpcs[held.key] ?? const <String>[]) JString(npc)]));
      heldReport.add(held.key, entry);
    }
    report.add('heldBehaviors', heldReport);
    report.add(
        'commandBehaviors',
        JArray(<JElement>[
          for (final MapEntry<String, String> document in documents.entries)
            if (document.value.contains('"animus:command"')) JString(document.key),
        ]));
    report.add('serverBehaviors', JArray(<JElement>[for (final String behavior in serverBehaviors) if (documents.containsKey(behavior)) JString(behavior)]));
    report.add('guis', JArray(<JElement>[for (final String gui in guis.keys) JString('$_guiRoot$gui.json')]));
    final JObject soundMap = JObject();
    for (final MapEntry<String, String> sound in sounds.entries) {
      soundMap.addString(sound.key, sound.value);
    }
    report
      ..add('sounds', soundMap)
      ..add('issues', JArray(<JElement>[for (final String issue in issues) JString(issue)]))
      ..add('preserved', preserved);
    final JObject manifest = JObject();
    for (final MapEntry<String, String> file in files.entries) {
      manifest.addString(file.key, sha256Hex(file.value));
    }
    report.add('documents', manifest);
    files['report.json'] = writeJson(report);
    yield ConversionStep<DenizenPreview>(containers.length, containers.length, DenizenPreview(id, files, report, input));
  }

  // ---- Citizens NPCs ----

  /// `CitizensImporter.parseYaml`, whose failures end the import.
  JObject yaml(String text) {
    try {
      return parseCitizensYaml(text);
    } on CitizensImportException catch (invalid) {
      throw DenizenImportException(invalid.message);
    }
  }

  void readNpcs(String text) {
    final JObject root = yaml(text);
    final JElement? npcValue = root.get('npc');
    if (npcValue is! JObject) throw const DenizenImportException(r'$.npc: expected Citizens NPC mapping');
    final SplayTreeMap<int, MapEntry<String, JElement>> ordered = SplayTreeMap<int, MapEntry<String, JElement>>();
    for (final MapEntry<String, JElement> entry in npcValue.entries) {
      if (!_full('0|[1-9][0-9]{0,9}', entry.key) || entry.value is! JObject) continue;
      ordered[int.parse(entry.key)] = entry;
    }
    for (final MapEntry<String, JElement> entry in ordered.values) {
      final String key = entry.key;
      final JObject record = entry.value as JObject;
      final JObject traits = record.object('traits') ?? JObject();
      final String uuid = _scalar(record, 'uuid') ?? nameUuid('animus:citizens:$key');
      final List<String> assignments = <String>[];
      final JElement? assignment = traits.get('assignment');
      if (assignment is JPrimitive) {
        assignments.add(javaTrim(assignment.asString).toLowerCase());
      } else if (assignment is JObject) {
        final JElement? list = assignment.get('assignment_list');
        if (list is JArray) {
          for (final JElement name in list.elements) {
            if (name is JPrimitive) assignments.add(javaTrim(name.asString).toLowerCase());
          }
        }
        final JElement? single = assignment.get('assignment');
        if (single is JPrimitive) assignments.add(javaTrim(single.asString).toLowerCase());
      }
      final JObject triggers = traits.object('triggers') ?? JObject();
      final SplayTreeMap<String, String> flags = SplayTreeMap<String, String>();
      final List<String> problems = <String>[];
      final JElement? denizen = traits.get('denizen_flags');
      if (denizen is JObject && denizen.has('full_flag_data')) {
        final JElement data = denizen.get('full_flag_data')!;
        if (data is JObject) {
          for (final MapEntry<String, JElement> flag in data.entries) {
            if (flag.value is JPrimitive) {
              flags[flag.key] = (flag.value as JPrimitive).asString;
            } else {
              problems.add('NPC flag ${flag.key} is not a single value; kept in citizens:review');
            }
          }
        }
      }
      if (traits.has('denizenflags')) problems.add('old denizenflags data is kept in citizens:review');
      npcs.add(_Npc(key, 'citizens-$key', uuid, _scalar(record, 'name') ?? 'Citizen $key', assignments, triggers, flags, problems));
    }
  }

  static String? _scalar(JObject object, String key) => scalarText(object.get(key));

  /// NPCs whose assignments reach the container: the assignment itself or an assignment listing this interact script.
  List<_Npc> boundNpcs(DenizenContainer container) {
    final String name = container.name.toLowerCase();
    final List<_Npc> bound = <_Npc>[];
    for (final _Npc npc in npcs) {
      for (final String assignment in npc.assignments) {
        final DenizenContainer? script = containers[assignment];
        if (script == null || script.type != 'assignment') continue;
        bool reaches = assignment == name;
        if (!reaches) {
          for (final DenizenContainer listed in interactList(script)) {
            if (listed.name.toLowerCase() == name) reaches = true;
          }
        }
        if (reaches) {
          bound.add(npc);
          break;
        }
      }
    }
    return bound;
  }

  /// The trigger setting of the NPCs reached by the container: enabled when any has it on, otherwise Denizen's defaults.
  bool enabled(DenizenContainer container, String trigger, DenizenSequence? onAssignment) {
    bool known = false;
    for (final _Npc npc in boundNpcs(container)) {
      final JElement? enabled = npc.triggers.get('enabled');
      if (enabled is! JObject) continue;
      known = true;
      final JElement? value = _ignoringCase(enabled, trigger);
      if (value is JPrimitive && value.asString.toLowerCase() == 'true') return true;
    }
    if (known) return false;
    if (onAssignment != null) {
      for (final DenizenItem item in onAssignment.items) {
        final DenizenCommand command = denizenCommand(item.text);
        if (command.name != 'trigger') continue;
        final DenizenArg? name = command.prefixed('name');
        final DenizenArg? state = command.prefixed('state');
        if (name != null && name.value.toLowerCase() == trigger.toLowerCase()) return state == null || state.value.toLowerCase() == 'true';
      }
    }
    return trigger == 'click' || trigger == 'chat';
  }

  /// A number of seconds stored per trigger in the NPCs' triggers trait, from the first NPC that has one.
  double? triggerSetting(DenizenContainer container, String field, String trigger) {
    for (final _Npc npc in boundNpcs(container)) {
      final JElement? section = npc.triggers.get(field);
      if (section is! JObject) continue;
      final JElement? value = _ignoringCase(section, trigger);
      if (value is! JPrimitive) continue;
      try {
        return javaParseDouble(value.asString);
      } on FormatException {
        // not a number: look further
      }
    }
    return null;
  }

  /// Denizen saves trigger names in upper case (`CLICK`); older saves used lower case.
  static JElement? _ignoringCase(JObject object, String key) {
    for (final MapEntry<String, JElement> entry in object.entries) {
      if (entry.key.toLowerCase() == key.toLowerCase()) return entry.value;
    }
    return null;
  }

  int radius(DenizenContainer container, DenizenSequence? onAssignment) {
    final double? stored = triggerSetting(container, 'radius', 'proximity');
    if (stored != null) return _clampRadius(stored);
    if (onAssignment != null) {
      for (final DenizenItem item in onAssignment.items) {
        final DenizenCommand command = denizenCommand(item.text);
        final DenizenArg? name = command.prefixed('name');
        final DenizenArg? radius = command.prefixed('radius');
        if (command.name == 'trigger' && name != null && name.value.toLowerCase() == 'proximity' && radius != null && _full('[0-9]{1,3}', radius.value)) {
          return _clampRadius(javaParseDouble(radius.value));
        }
      }
    }
    return _defaultRadius;
  }

  static int _clampRadius(double radius) {
    final BigInt rounded = javaRound(radius);
    if (rounded < BigInt.one) return 1;
    if (rounded > BigInt.from(64)) return 64;
    return rounded.toInt();
  }

  void cooldown(JObject trigger, DenizenContainer container, String kind) {
    final double? seconds = triggerSetting(container, 'duration', kind);
    if (seconds != null && seconds > 0) {
      final BigInt rounded = javaRound(seconds * 20);
      trigger.addInt('cooldownTicks', rounded > BigInt.from(72000) ? 72000 : rounded.toInt());
    }
  }

  // ---- Names ----

  /// A path segment for a script name: lowercase, other characters as dashes, at most 64 characters, unique.
  String slug(String name) {
    final String key = name.toLowerCase();
    final String? known = slugs[key];
    if (known != null) return known;
    String base = key.replaceAll(RegExp('[^a-z0-9_-]+'), '-').replaceAll(RegExp('^[^a-z0-9]+'), '');
    if (base.length > 60) base = base.substring(0, 60);
    if (base.isEmpty) base = 'script';
    String candidate = base;
    for (int suffix = 2; usedSlugs.contains(candidate); suffix++) {
      candidate = '$base-$suffix';
    }
    usedSlugs.add(candidate);
    slugs[key] = candidate;
    return candidate;
  }

  String behaviorId(String kind, DenizenContainer container) => '$_namespace:$kind/${slug(container.name)}';

  // ---- Variables ----

  /// Declares an execution variable of the document once; `any` holds every value, `integer` loop counters.
  void declare(_Scope scope, String name, String type) => scope.doc.variables.putIfAbsent(name, () => type);

  /// A fresh temporary variable of the document.
  String temporary(_Scope scope) {
    final String name = 't_${++scope.doc.temporaries}';
    declare(scope, name, 'any');
    return name;
  }

  /// A fresh loop counter of the document; each loop has its own, since every routine of a run shares variables.
  String loopIndex(_Scope scope) {
    final String name = 'i_${++scope.doc.loops}';
    declare(scope, name, 'integer');
    return name;
  }

  // ---- Outcomes ----

  void issue(String text) => issues.add(text);

  void outcome(_Scope scope, DenizenItem item, String kind, String name, bool converted, String reason) {
    if (!scope.record) return;
    record(scope.container, item.line, kind, name, item.text, converted, reason);
  }

  void record(DenizenContainer container, int line, String kind, String name, String text, bool converted, String reason) {
    final String key = '${container.file}:${line.toString().padLeft(7, '0')}';
    if (outcomes.containsKey(key)) return;
    outcomes[key] = _Outcome(container.file, line, container.name, kind, name, text, converted, reason);
    if (!converted) preserve(container.file, line, container.name, kind, name, text, reason);
  }

  void preserve(String file, int line, String container, String kind, String name, String text, String reason) {
    final JObject entry = JObject()..addString('source', line > 0 ? '$file:$line' : file);
    if (container.isNotEmpty) entry.addString('container', container);
    entry
      ..addString('kind', kind)
      ..addString('item', name)
      ..addString('reason', reason);
    preserved.add(entry);
  }

  void preserveContainer(DenizenContainer container, String reason) {
    record(container, container.line, 'container', container.type, container.name, false, reason);
    // Only script-running containers hold command lines; lists in data, book or inventory scripts are values.
    if (!_scriptTypes.contains(container.type)) return;
    final _Scope scope = _Scope.of(_Doc(false), true, container, null, -1, const <String, String>{});
    preserveNode(scope, container.body, reason);
  }

  void preserveNode(_Scope scope, DenizenNode node, String reason) {
    if (node is DenizenMapping) {
      for (final DenizenEntry entry in node.entries) {
        preserveNode(scope, entry.value, reason);
      }
    } else if (node is DenizenSequence) {
      for (final DenizenItem item in node.items) {
        commands.preserveTree(scope, item, reason);
      }
    }
  }

  /// What a procedure's routine returns when every determine gives an NPC or a list of NPCs.
  final SplayTreeMap<String, String> _returnKinds = SplayTreeMap<String, String>();
}

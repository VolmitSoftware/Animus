/// Runs a behavior in the page, as the Test tab does.
library;

import 'package:mcp_link/mcp_link.dart';

import '../logic/gui/gui_json.dart';
import '../logic/offline/dry_run.dart';
import '../logic/offline/stage_event.dart';
import '../model/animus_document.dart';
import '../model/document_kind.dart';
import 'workspace_files.dart';

final class TestTool {
  TestTool(this._files);

  /// The start without a trigger: the routine that the behavior names first.
  static const String _entry = 'entry';

  final WorkspaceFiles _files;

  Future<Json> test(ToolCall call) async {
    final AnimusDocument behavior = await _files.documentAt(call.text('path')!);
    if (behavior.kind != DocumentKind.behavior) throw Refusal('${behavior.path} is no behavior.');
    final Object? json = behavior.json;
    if (json is! JsonMap) throw Refusal('${behavior.path} is no valid JSON.');
    final AnimusDocument? npc = call.text('npc') == null ? _wearer(behavior.id) : await _files.documentAt(call.text('npc')!);
    if (npc != null && npc.kind != DocumentKind.npc) throw Refusal('${npc.path} is no NPC.');
    final List<DryRunStart> starts = dryRunStarts(json);
    final DryRunInputs inputs = DryRunInputs(
      events: call.list('events').isEmpty ? <DryRunEvent>[DryRunTrigger(starts.first.id)] : <DryRunEvent>[for (final Object? each in call.list('events')) _event(each! as Json, starts)],
      assumptions: <String, bool>{
        for (final Object? each in call.list('assume'))
          if (each case final Json given) formatPath(stepsTo(json, given['at']! as String)): given['value']! as bool,
      },
      seed: call.whole('seed') ?? 7,
    );
    final DryRunSession run = dryRun(json, inputs, names: _files.editor.actions.nameOf, around: _around(npc));
    final int asked = inputs.events.whereType<DryRunAnswer>().length;
    return <String, Object?>{
      'path': behavior.path,
      'npc': ?npc?.path,
      'starts': <Json>[for (final DryRunStart each in starts) <String, Object?>{'trigger': each.id ?? _entry, 'label': each.label}],
      'runs': <Json>[for (final DryRunRun each in run.runs) _runJson(each)],
      if (run.runs.length < inputs.events.length && asked > 0) 'notAnswered': 'An answer fits only the question that is open at that time.',
      if (run.unanswered case final DryRunStep open) 'open': _question(open),
      'state': run.state,
      'note': ?testPaneNote(behavior, _files.workspace.documents),
    };
  }

  DryRunEvent _event(Json given, List<DryRunStart> starts) {
    final Object? trigger = given['trigger'], dialogue = given['dialogue'], option = given['option'];
    if (dialogue is String && option is String && trigger == null) return DryRunAnswer(dialogue, option);
    if (trigger is! String || dialogue != null || option != null) throw const Refusal('An event is either a trigger, or a dialogue with an option.');
    final DryRunStart? start = starts.where((DryRunStart each) => (each.id ?? _entry) == trigger).firstOrNull;
    if (start == null) throw Refusal('No trigger $trigger. There are ${starts.map((DryRunStart each) => each.id ?? _entry).join(', ')}.');
    return DryRunTrigger(start.id);
  }

  AnimusDocument? _wearer(String behavior) => _files.workspace.documents.where((AnimusDocument each) => each.kind == DocumentKind.npc && asList(asMap(each.json)['behaviors']).contains(behavior)).firstOrNull;

  static Json _question(DryRunStep step) => <String, Object?>{
        'dialogue': step.dialogue,
        'prompt': ?step.prompt,
        'options': <Json>[for (final DryRunOption each in step.options) <String, Object?>{'option': each.id, 'text': each.text}],
      };

  static Json _runJson(DryRunRun run) => <String, Object?>{
        'title': run.title,
        'started': run.started,
        'ended': run.ended,
        'steps': <Json>[
          for (final DryRunStep each in run.steps)
            <String, Object?>{
              'tick': each.tick,
              'at': placeOf(each.path),
              'does': each.text,
              if (each.speech case final String words) 'says': words,
              if (each.outcome == DryRunOutcome.serverOnly) 'needsServer': true,
              if (each.outcome == DryRunOutcome.problem) 'problem': true,
              'assumed': ?each.assumption,
            },
        ],
        'events': <Json>[
          for (final StageEvent each in run.events) <String, Object?>{'tick': each.tick, 'event': each.kind, 'with': each.values},
        ],
      };

  static DryRunAround _around(AnimusDocument? npc) {
    if (npc == null) return const DryRunAround();
    final JsonMap json = asMap(npc.json);
    return DryRunAround(
      npc: _pointOf(json['position']),
      anchors: <String, ({List<double> at, double? yaw})>{
        for (final MapEntry<String, Object?> each in asMap(json['anchors']).entries) each.key: (at: _pointOf(each.value), yaw: null),
      },
    );
  }

  static List<double> _pointOf(Object? place) => <double>[for (final String axis in const <String>['x', 'y', 'z']) asDouble(asMap(place)[axis]) ?? 0];
}

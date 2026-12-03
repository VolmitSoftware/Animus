/// The start page's plain-Dart parts: the ways in, the Continue list (each
/// paired server once, with its workspace, then the workspaces kept in this
/// browser) and the first-steps checklist. Pure Dart.
library;

import '../../services/server/server_profiles.dart';
import '../../state/workspace_repository.dart';
import '../../state/workspace_route.dart';
import '../server/pair_copy.dart' show pairCommand;

/// What a way in does; the start page wires each to its work.
enum StartAction { pair, examples, files, blank, import }

/// A way in as a row of the start page: a label, the step it needs first
/// when there is one, and its buttons, in order.
class StartWay {
  const StartWay(this.action, this.title, this.buttons, {this.line});

  final StartAction action;
  final String title;
  final String? line;
  final List<String> buttons;
}

/// The rows under the first visit's three cards (a blank workspace and
/// Import), or on a [returning] visit every way in, in Simple and Advanced
/// alike.
List<StartWay> startWays({required bool returning}) => <StartWay>[
      if (returning) ...<StartWay>[
        const StartWay(StartAction.pair, 'Server', <String>['Pair a server'], line: 'Run $pairCommand in game, then open its link here.'),
        const StartWay(StartAction.examples, 'Examples', <String>['Open examples']),
        const StartWay(StartAction.files, 'My files', <String>['Open folder', 'Open zip']),
      ],
      const StartWay(StartAction.blank, 'Blank', <String>['Blank workspace']),
      const StartWay(StartAction.import, 'Other plugins', <String>['Import']),
    ];

/// One row of the Continue list: a paired server (with its workspace once it
/// was opened) or a workspace kept in this browser.
class ContinueRow {
  const ContinueRow({this.server, this.workspace, this.orphan = false});

  final ServerProfile? server;
  final WorkspaceSummary? workspace;

  /// A server workspace whose server is no longer paired.
  final bool orphan;

  bool get isServer => server != null;
  String get name => server?.name ?? workspace!.name;
  String get key => server == null ? 'workspace:${workspace!.id}' : 'server:${server!.id}';
}

/// Servers first, each once, then the workspaces that belong to no paired
/// server.
List<ContinueRow> continueRows(List<ServerProfile> servers, List<WorkspaceSummary> workspaces) {
  final Set<String> paired = <String>{for (final ServerProfile server in servers) server.id};
  return <ContinueRow>[
    for (final ServerProfile server in servers)
      ContinueRow(server: server, workspace: workspaces.where((WorkspaceSummary each) => each.serverId == server.id).firstOrNull),
    for (final WorkspaceSummary workspace in workspaces)
      if (workspace.serverId == null || !paired.contains(workspace.serverId)) ContinueRow(workspace: workspace, orphan: workspace.serverId != null),
  ];
}

/// "1169 files" for a workspace, nothing for a server not opened yet.
String documentsLine(int count) => count == 1 ? '1 file' : '$count files';

/// One step of the first-steps checklist; [href] makes its label a link.
class FirstStep {
  const FirstStep(this.label, {required this.done, this.href});

  final String label;
  final bool done;
  final String? href;
}

/// The checklist on Home: pick an NPC (a link to the NPC list of
/// [workspaceId]), change something and, on a server, apply. Each step ticks
/// itself from what the workspace shows.
List<FirstStep> firstSteps({required bool openedNpc, required bool changed, bool? applied, String? workspaceId}) => <FirstStep>[
      FirstStep('Pick an NPC', done: openedNpc, href: workspaceId == null ? null : NpcListRoute(workspaceId).format()),
      FirstStep('Change something', done: changed),
      if (applied != null) FirstStep('Apply', done: applied),
    ];

/// The localStorage key that hides the checklist for good.
const String firstStepsHiddenKey = 'animus.firstSteps.hidden';

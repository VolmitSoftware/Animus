/// A server connection's state and what to do about it, in words.
library;

import 'package:arcane_ui/workbench.dart' show WorkTone;

import '../../services/server/connection_status.dart';
import '../words.dart';
import 'save_line.dart' show clock;

/// The one word for how a server stands, with its tone. A server that stays
/// away keeps its word while each round tries it again.
(String, WorkTone) serverState(ConnectionStatus status) => switch (status.phase) {
      ConnectionPhase.online => ('Online', WorkTone.success),
      ConnectionPhase.connecting when status.attempt == 0 => ('Checking', WorkTone.accent),
      ConnectionPhase.connecting || ConnectionPhase.reconnecting => ('Not reachable', WorkTone.warning),
      ConnectionPhase.offline when status.probed => ('Not reachable', WorkTone.warning),
      ConnectionPhase.offline => ('Disconnected', WorkTone.neutral),
      ConnectionPhase.needsPairing => ('Pairing ended', WorkTone.problem),
      ConnectionPhase.refused => ('Refused', WorkTone.problem),
    };

/// What a page says of the server [name] in place of its files.
String awayLine(String name, ConnectionStatus status) => switch (status.phase) {
      ConnectionPhase.refused => '$name refused the connection',
      ConnectionPhase.offline when !status.probed => '$name is disconnected',
      _ => '$name is not reachable',
    };

/// Why the server is not online and when the next try is. Empty where the word
/// of [serverState] says it all.
String stateReason(ConnectionStatus status) => switch (status.phase) {
      ConnectionPhase.online || ConnectionPhase.needsPairing => '',
      _ => <String>[?status.message, if (status.retryAt case final DateTime at) 'Next try at ${clock(at, seconds: true)}.'].join(' '),
    };

/// A server platform as its makers spell it: "Paper", "NeoForge".
String platformName(String platform) => switch (platform.toLowerCase()) {
      'neoforge' => 'NeoForge',
      'craftbukkit' => 'CraftBukkit',
      _ => capital(platform),
    };

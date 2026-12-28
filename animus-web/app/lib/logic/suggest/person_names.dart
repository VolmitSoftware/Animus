/// Players and NPCs named for a person: the names a picker of UUIDs shows.
library;

import 'completion_sources.dart';

/// Whose UUID a picker writes: a player's or an NPC's.
enum PersonKind { player, npc }

/// The names a [kind] picker offers, by UUID.
Map<String, String> personNames(CompletionSources sources, PersonKind kind) => kind == PersonKind.player ? sources.players : sources.npcs;

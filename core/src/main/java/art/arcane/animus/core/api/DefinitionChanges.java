package art.arcane.animus.core.api;

import art.arcane.animus.core.npc.NpcDefinition;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.Map;

/**
 * What changed between two published definition snapshots, each list in id order. A definition that kept its id but not
 * its UUID is a different NPC: removed and created. One whose content changed with its id and UUID is replaced.
 *
 * @param created definitions with an id the first snapshot lacks
 * @param removed definitions whose id the second snapshot lacks
 * @param replaced definitions whose content changed
 */
record DefinitionChanges(List<NpcDefinition> created, List<NpcDefinition> removed, List<Replaced> replaced) {
    static final DefinitionChanges NONE = new DefinitionChanges(List.of(), List.of(), List.of());

    /** One definition before and after a change. */
    record Replaced(NpcDefinition before, NpcDefinition after) {}

    DefinitionChanges {
        created = List.copyOf(created); removed = List.copyOf(removed); replaced = List.copyOf(replaced);
    }

    boolean empty() { return created.isEmpty() && removed.isEmpty() && replaced.isEmpty(); }

    /** Definitions are compared by identity first, so a snapshot that reuses unchanged definitions costs one lookup each. */
    static DefinitionChanges between(Map<String, NpcDefinition> before, Map<String, NpcDefinition> after) {
        if (before == after) return NONE;
        List<NpcDefinition> created = new ArrayList<>(), removed = new ArrayList<>();
        List<Replaced> replaced = new ArrayList<>();
        for (NpcDefinition next : after.values()) {
            NpcDefinition previous = before.get(next.id());
            if (previous == next) continue;
            if (previous == null) created.add(next);
            else if (!previous.uuid().equals(next.uuid())) { removed.add(previous); created.add(next); }
            else if (!previous.serialize().equals(next.serialize())) replaced.add(new Replaced(previous, next));
        }
        for (NpcDefinition previous : before.values()) if (!after.containsKey(previous.id())) removed.add(previous);
        Comparator<NpcDefinition> byId = Comparator.comparing(NpcDefinition::id);
        created.sort(byId);
        removed.sort(byId);
        replaced.sort(Comparator.comparing((Replaced change) -> change.after().id()));
        return new DefinitionChanges(created, removed, replaced);
    }
}

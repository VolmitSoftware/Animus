package art.arcane.animus.core.command;

import static org.junit.jupiter.api.Assertions.assertEquals;

import art.arcane.animus.core.npc.NpcDefinition;
import art.arcane.animus.core.owner.OwnerPermissions;
import java.io.IOException;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import org.junit.jupiter.api.Test;

/** A combat command sets a player's NPC on a chosen target only while its owner holds animus.owned.players, as a behavior would. */
class CombatAimTest {
    private static final UUID ALEX = UUID.fromString("0000000a-0000-4000-8000-0000000000a1");

    private static NpcDefinition npc(String owner) throws IOException {
        return NpcDefinition.parse("""
                {"schemaVersion":2,"revision":1,"uuid":"00000000-0000-0000-0000-000000000001","id":"stall","group":"","name":"Stall",
                 "type":"minecraft:player","spawned":true,"position":{"world":"world","x":0,"y":64,"z":0,"yaw":0,"pitch":0}%s}
                """.formatted(owner));
    }

    private static OwnerPermissions holding(Set<String> nodes) {
        return new OwnerPermissions() {
            @Override public Answer has(UUID player, String node) { return nodes.contains(node) ? Answer.YES : Answer.NO; }
            @Override public Answer cached(UUID player, String node) { return has(player, node); }
        };
    }

    @Test void aPlayersNpcAimsOnlyWhileItsOwnerHoldsTheNode() throws IOException {
        NpcDefinition owned = npc(",\"owner\":\"" + ALEX + "\"");
        assertEquals(Optional.of("stall is owned by a player, so it cannot attack a chosen target (combat command) unless its owner holds animus.owned.players"),
                WorldCommands.aimRefused(owned, holding(Set.of())));
        assertEquals(Optional.empty(), WorldCommands.aimRefused(owned, holding(Set.of(PermissionNodes.OWNED_PLAYERS))));
        assertEquals(Optional.empty(), WorldCommands.aimRefused(npc(""), holding(Set.of())), "a server NPC needs nothing");
    }
}

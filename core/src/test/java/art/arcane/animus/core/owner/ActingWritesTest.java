package art.arcane.animus.core.owner;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

import art.arcane.animus.core.AnimusRuntime;
import art.arcane.animus.core.Platform;
import art.arcane.animus.core.RuntimeEnvironment;
import art.arcane.animus.core.admin.Administration;
import java.io.IOException;
import java.nio.file.Path;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

/** File work a player starts reaches only their own NPCs, unless animus.npc.others lets them reach every NPC. */
class ActingWritesTest {
    static final UUID ALEX = OwnedNpcAttackTest.ALEX, SAM = UUID.fromString("0000000b-0000-4000-8000-0000000000b2");
    @TempDir Path root;
    private AnimusRuntime runtime;
    private Administration admin;

    @BeforeEach void start() throws IOException {
        runtime = new AnimusRuntime(new RuntimeEnvironment(Platform.BUKKIT, "26.3", root));
        runtime.start();
        admin = new Administration(runtime);
        admin.create("stall", "minecraft:player", "world", 1, 64, 2, "", "Stall", Optional.of(ALEX));
        admin.create("mayor", "minecraft:player", "world", 9, 64, 2, "", "Mayor");
    }

    @AfterEach void stop() { runtime.close(); }

    private String rename(ActingPlayer.Actor actor, String id, String name) throws IOException { return ActingPlayer.call(Optional.of(actor), () -> admin.rename(id, name)); }

    @Test void aPlayerWithoutTheNodeChangesOnlyTheirOwn() throws IOException {
        ActingPlayer.Actor sam = new ActingPlayer.Actor(SAM, false, false, false);
        assertEquals("mayor is not yours; you can change only NPCs you own", assertThrows(IOException.class, () -> rename(sam, "mayor", "Sam's")).getMessage());
        assertThrows(IOException.class, () -> rename(sam, "stall", "Sam's"));
        rename(new ActingPlayer.Actor(ALEX, false, false, false), "stall", "Alex's stall");
    }

    @Test void aBehaviorReachingOthersThroughATraitGroupOrTheServerListIsNotTheirs() throws IOException {
        write("behaviors/town/greet.json", say("town:greet", "Hello"));
        write("behaviors/town/hello.json", say("town:hello", "Hello"));
        write("groups/greeters.json", "{\"schemaVersion\":2,\"revision\":1,\"id\":\"greeters\",\"values\":{\"behaviors\":[\"town:greet\"]}}");
        runtime.npcs().reload();
        admin.edit("mayor", "{\"groups\":[\"greeters\"]}");
        write("server-behaviors.json", "{\"schemaVersion\":1,\"behaviors\":[\"town:hello\"]}");
        ActingPlayer.Actor alex = new ActingPlayer.Actor(ALEX, false, false, false);
        assertEquals("behaviors/town/greet.json is used by mayor, which is not yours; only an admin can change it",
                assertThrows(IOException.class, () -> ActingPlayer.call(Optional.of(alex), () -> write("behaviors/town/greet.json", say("town:greet", "Bye")))).getMessage());
        assertEquals("behaviors/town/hello.json is a server behavior; only an admin can change it",
                assertThrows(IOException.class, () -> ActingPlayer.call(Optional.of(alex), () -> write("behaviors/town/hello.json", say("town:hello", "Bye")))).getMessage());
        ActingPlayer.call(Optional.of(alex), () -> write("behaviors/alex/greet.json", say("alex:greet", "Hi")));
    }

    @Test void aNameAPlayerTypesFillsNoPlaceholder() throws IOException {
        rename(new ActingPlayer.Actor(ALEX, false, false, false), "stall", "%player_name%'s stall");
        assertEquals("％player_name％'s stall", runtime.npcs().find("stall").orElseThrow().json().get("name").getAsString());
        rename(new ActingPlayer.Actor(SAM, true, true, true), "mayor", "Mayor of %server_name%");
        assertEquals("Mayor of %server_name%", runtime.npcs().find("mayor").orElseThrow().json().get("name").getAsString(), "an admin's placeholder stays");
        assertEquals("Only an admin can put placeholders in an NPC's name or hologram", assertThrows(IOException.class, () -> ActingPlayer.call(Optional.of(new ActingPlayer.Actor(ALEX, false, false, false)),
                () -> admin.edit("stall", "{\"hologram\":{\"lines\":[\"%vault_eco_balance%\"]}}"))).getMessage());
        assertEquals("Only an admin can put placeholders in an NPC's name or hologram", assertThrows(IOException.class, () -> ActingPlayer.call(Optional.of(new ActingPlayer.Actor(ALEX, false, false, false)),
                () -> write("groups/signs.json", "{\"schemaVersion\":2,\"revision\":1,\"id\":\"signs\",\"values\":{\"hologram\":{\"lines\":[\"%vault_eco_balance%\"]}}}"))).getMessage(),
                "nor through a trait group");
    }

    private String write(String path, String content) throws IOException {
        return runtime.documents().commit(List.of(new art.arcane.animus.core.storage.DocumentStore.Change(path, runtime.documents().hash(path), content)));
    }

    private static String say(String id, String text) {
        return "{\"schemaVersion\":1,\"id\":\"" + id + "\",\"entry\":\"main\",\"routines\":{\"main\":{\"type\":\"action\",\"capability\":\"animus:say\",\"arguments\":{\"text\":\"" + text + "\"}}},"
                + "\"triggers\":[{\"id\":\"click\",\"event\":\"interaction\",\"routine\":\"main\"}]}";
    }

    @Test void staffWithTheNodeChangeEveryNpcButNotItsOwner() throws IOException {
        ActingPlayer.Actor sam = new ActingPlayer.Actor(SAM, false, true, false);
        rename(sam, "mayor", "Mayor Sam");
        rename(sam, "stall", "Market stall");
        assertEquals(Optional.of(ALEX), runtime.npcs().find("stall").orElseThrow().owner(), "the owner stays");
        assertEquals(NpcOwnership.OWNER_REFUSAL, assertThrows(IOException.class, () -> ActingPlayer.call(Optional.of(sam), () -> admin.edit("stall", "{\"owner\":null}"))).getMessage());
    }
}

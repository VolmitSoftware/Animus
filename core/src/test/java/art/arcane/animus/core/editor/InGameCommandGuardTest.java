package art.arcane.animus.core.editor;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

import art.arcane.animus.core.owner.ActingPlayer;
import art.arcane.animus.core.storage.DocumentStore;
import java.io.IOException;
import java.nio.file.Path;
import java.util.List;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

/** A behavior a player saves in game needs animus.editor.commands wherever the web editor's save needs apply:commands. */
class InGameCommandGuardTest {
    private static final UUID ALEX = UUID.fromString("0000000a-0000-4000-8000-0000000000a1");
    @TempDir Path root;
    private DocumentStore store;

    @BeforeEach void open() throws IOException {
        store = new DocumentStore(root);
        store.check(new InGameCommandGuard(() -> Set.of("animus:give-money"), () -> Set.of("legacy:raw")));
    }

    @AfterEach void close() throws IOException { store.close(); }

    private String save(boolean commands, String path, String id, String routine) throws IOException {
        return ActingPlayer.call(Optional.of(new ActingPlayer.Actor(ALEX, true, true, commands)), () -> write(path, behavior(id, routine)));
    }

    private String write(String path, String content) throws IOException { return store.commit(List.of(new DocumentStore.Change(path, store.hash(path), content))); }

    private static String behavior(String id, String routine) {
        return "{\"schemaVersion\":1,\"id\":\"" + id + "\",\"entry\":\"main\",\"routines\":{\"main\":" + routine + "},\"triggers\":[{\"id\":\"click\",\"event\":\"interaction\",\"routine\":\"main\"}]}";
    }

    private static String action(String capability, String arguments) { return "{\"type\":\"action\",\"capability\":\"" + capability + "\",\"arguments\":" + arguments + "}"; }

    @Test void aCommandOrValueBehaviorNeedsTheNodeEvenForAnAdmin() throws IOException {
        String command = action("animus:command", "{\"command\":\"say hi\"}");
        assertEquals("Behavior town:reward runs commands; changing it needs animus.editor.commands or the console",
                assertThrows(IOException.class, () -> save(false, "behaviors/town/reward.json", "town:reward", command)).getMessage());
        assertEquals("Behavior town:pay runs commands; changing it needs animus.editor.commands or the console",
                assertThrows(IOException.class, () -> save(false, "behaviors/town/pay.json", "town:pay", action("animus:give-money", "{\"amount\":5}"))).getMessage());
        assertEquals("Behavior town:gift creates items; changing it needs animus.editor.commands or the console",
                assertThrows(IOException.class, () -> save(false, "packs/shop/behaviors/town/gift.json", "town:gift", action("animus:give-item", "{\"item\":\"minecraft:diamond\"}"))).getMessage());
        assertEquals("Behavior town:finish pays a quest's rewards; changing it needs animus.editor.commands or the console",
                assertThrows(IOException.class, () -> save(false, "behaviors/town/finish.json", "town:finish", action("animus:set-quest-state", "{\"name\":\"hunt\",\"value\":9}"))).getMessage());
        assertEquals("Behavior legacy:greet shares flags with a behavior that has a raw text grant; changing it needs animus.editor.commands or the console",
                assertThrows(IOException.class, () -> save(false, "behaviors/legacy/greet.json", "legacy:greet", action("animus:say", "{\"text\":\"Hi\"}"))).getMessage());
        save(true, "behaviors/town/reward.json", "town:reward", command);
    }

    @Test void plainBehaviorsAndTheConsoleNeedNothing() throws IOException {
        save(false, "behaviors/town/greet.json", "town:greet", action("animus:say", "{\"text\":\"Hi\"}"));
        write("behaviors/town/reward.json", behavior("town:reward", action("animus:command", "{\"command\":\"say hi\"}")));
    }
}

package art.arcane.animus.core.runtime;

import art.arcane.animus.core.AnimusRuntime;
import art.arcane.animus.core.Platform;
import art.arcane.animus.core.RuntimeEnvironment;
import art.arcane.animus.core.text.Placeholders;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.atomic.AtomicBoolean;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * A failure in one viewer's turn or packet callback costs that viewer its session, not the runtime. A failure the
 * runtime cannot pin on a viewer or NPC suspends it, and it binds again on its own after a backoff.
 */
class TickContainmentTest {
    private static final UUID NPC = UUID.fromString("8f0c2c52-6f0e-4f43-a3a3-9d1f8f8a0c11");
    @TempDir Path directory;

    @Test
    void aFailureInOneViewersTurnDropsThatViewerAndTheOthersKeepTheirNpcs() throws IOException {
        ViewerWatchRaceTest.Player other = new ViewerWatchRaceTest.Player(UUID.randomUUID(), "Other");
        AtomicBoolean broken = new AtomicBoolean();
        ViewerWatchRaceTest.Harness harness = harness((ViewerWatchRaceTest.Harness h) -> {
            h.online.add(other);
            h.runtime.placeholders(new Placeholders() {
                @Override public String fill(UUID viewer, String text) {
                    if (broken.get() && viewer.equals(other.id())) throw new IllegalStateException("placeholder plugin broke");
                    return text;
                }
                @Override public boolean active() { return true; }
            });
        });
        harness.spawnNpc();
        harness.tick(6);
        assertEquals(2, harness.transport.spawned.get(), "both viewers see the NPC");

        broken.set(true);
        harness.service.bubble("race-npc", "Hello", 40);
        harness.tick(4);

        assertTrue(harness.service.available(), harness.service.status());
        assertEquals(0, harness.transport.closed.get(), "the transport stays open");
        assertTrue(harness.service.status().contains("placeholder plugin broke"), harness.service.status());
        assertTrue(harness.warnings.stream().anyMatch((String line) -> line.contains("placeholder plugin broke") && line.contains("\tat ")), harness.warnings.toString());
        assertTrue(harness.service.state(NPC).isPresent(), "the NPC stays active");
    }

    @Test
    void aFailingPacketCallbackDropsItsViewerAndTheViewerComesBackAfterARefresh() throws IOException {
        ViewerWatchRaceTest.Harness harness = harness((ViewerWatchRaceTest.Harness h) -> {});
        harness.tick(3);
        harness.transport.holdSpawns = true;
        harness.spawnNpc();
        harness.tick(3);
        assertEquals(1, harness.transport.held.size(), "the spawn waits on the network");

        AtomicBoolean armed = new AtomicBoolean(true);
        harness.sent = (Integer x, Integer z) -> {
            if (armed.getAndSet(false)) throw new IllegalStateException("chunk tracker broke");
            return true;
        };
        harness.transport.holdSpawns = false;
        harness.transport.held.forEach((CompletableFuture<Void> pending) -> pending.complete(null));
        harness.transport.held.clear();
        harness.tick(2);

        assertTrue(harness.service.available(), harness.service.status());
        assertEquals(0, harness.transport.closed.get());
        assertTrue(harness.service.status().contains("chunk tracker broke"), harness.service.status());

        int spawned = harness.transport.spawned.get();
        harness.service.refresh();
        harness.tick(6);
        assertTrue(harness.transport.spawned.get() > spawned, "a refresh shows the viewer its NPC again");
    }

    @Test
    void aSharedFailureSuspendsTheRuntimeAndItBindsAgainAfterABackoff() throws IOException {
        ViewerWatchRaceTest.Harness harness = harness((ViewerWatchRaceTest.Harness h) -> {});
        harness.spawnNpc();
        harness.tick(6);
        assertEquals(1, harness.transport.spawned.get());

        harness.online.add(null);
        harness.service.refresh();
        harness.tick(1);

        assertFalse(harness.service.available(), harness.service.status());
        assertTrue(harness.service.status().contains("restarting"), harness.service.status());
        assertEquals(1, harness.transport.closed.get(), "the transport closes while the runtime is down");
        assertTrue(harness.warnings.stream().anyMatch((String line) -> line.contains("NullPointerException") && line.contains("\tat ")), harness.warnings.toString());

        harness.online.remove(null);
        harness.tick(PersistedNpcService.RESTART_TICKS + 1);
        assertTrue(harness.service.available(), harness.service.status());
        harness.tick(6);
        assertEquals(2, harness.transport.spawned.get(), "the viewer sees the NPC again after the restart");
        assertTrue(harness.service.state(NPC).isPresent());
    }

    private ViewerWatchRaceTest.Harness harness(java.util.function.Consumer<ViewerWatchRaceTest.Harness> before) throws IOException {
        Path npcs = directory.resolve("npcs/test");
        Files.createDirectories(npcs);
        AnimusRuntime runtime = new AnimusRuntime(new RuntimeEnvironment(Platform.BUKKIT, "26.3", directory));
        runtime.start();
        ViewerWatchRaceTest.Harness harness = new ViewerWatchRaceTest.Harness(runtime, npcs);
        before.accept(harness);
        harness.service = new PersistedNpcService<>(harness.host, runtime, Runnable::run, PersistedNpcService.Settings.DEFAULT);
        assertTrue(harness.service.available(), harness.service.status());
        return harness;
    }
}

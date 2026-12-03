package art.arcane.animus.core.runtime;

import art.arcane.animus.core.AnimusRuntime;
import art.arcane.animus.core.Platform;
import art.arcane.animus.core.RuntimeEnvironment;
import art.arcane.animus.core.navigation.VoxelSnapshot.Cell;
import art.arcane.animus.core.storage.JsonDocuments;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.UUID;
import java.util.concurrent.Executor;
import java.util.concurrent.RejectedExecutionException;
import java.util.concurrent.atomic.AtomicBoolean;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** A skin or route read the full I/O queue refused runs on a later tick instead of failing until a reload. */
class QueuedReadRetryTest {
    private static final UUID NPC = UUID.fromString("8f0c2c52-6f0e-4f43-a3a3-9d1f8f8a0c21");
    @TempDir Path directory;
    private final AtomicBoolean full = new AtomicBoolean();

    @Test
    void aSkinReadRefusedByAFullQueueRunsOnceTheQueueHasRoom() throws IOException {
        String body = "{\"textureRaw\":\"dGV4dHVyZQ==\",\"signature\":\"c2lnbmF0dXJl\"}\n";
        String hash = JsonDocuments.hash(body);
        Files.createDirectories(directory.resolve("skins"));
        Files.writeString(directory.resolve("skins/" + hash + ".json"), body);
        ViewerWatchRaceTest.Harness harness = harness(", \"skin\": \"" + hash + "\"");

        full.set(true);
        harness.runtime.npcs().reload();
        harness.service.refresh();
        harness.tick(3);
        assertFalse(harness.service.state(NPC).isPresent(), "the read could not start");

        full.set(false);
        harness.tick(4);
        assertTrue(harness.service.state(NPC).isPresent(), harness.service.inspect("reader"));
    }

    @Test
    void aRouteReadRefusedByAFullQueueRunsOnceTheQueueHasRoom() throws IOException {
        Files.createDirectories(directory.resolve("routes"));
        Files.writeString(directory.resolve("routes/patrol.json"), """
                {"schemaVersion": 1, "waitTicks": 0, "points": [{"x": 2.5, "y": 64, "z": 6.5}, {"x": 6.5, "y": 64, "z": 6.5}]}
                """);
        ViewerWatchRaceTest.Harness harness = harness(", \"modules\": {\"animus:navigation\": {\"enabled\": true, \"route\": \"patrol\"}}");

        full.set(true);
        harness.runtime.npcs().reload();
        harness.service.refresh();
        harness.tick(3);
        assertTrue(harness.service.state(NPC).isPresent());

        full.set(false);
        harness.tick(4);
        String status = harness.service.navigationStatus("reader");
        assertFalse(status.contains("route-error"), status);
        assertFalse(status.contains("loading reusable route"), status);
    }

    private ViewerWatchRaceTest.Harness harness(String extra) throws IOException {
        Path npcs = directory.resolve("npcs/test");
        Files.createDirectories(npcs);
        AnimusRuntime runtime = new AnimusRuntime(new RuntimeEnvironment(Platform.BUKKIT, "26.3", directory));
        runtime.start();
        ViewerWatchRaceTest.Harness harness = new ViewerWatchRaceTest.Harness(runtime, npcs);
        harness.terrain = (int x, int y, int z) -> y < 64 ? Cell.SOLID : Cell.AIR;
        Executor io = (Runnable task) -> {
            if (full.get()) throw new RejectedExecutionException("I/O queue is full");
            task.run();
        };
        harness.service = new PersistedNpcService<>(harness.host, runtime, io, PersistedNpcService.Settings.DEFAULT);
        Files.writeString(npcs.resolve("reader.json"), """
                {"schemaVersion": 2, "revision": 1, "uuid": "%s", "id": "reader", "group": "test",
                 "name": "Reader", "type": "minecraft:player", "spawned": true,
                 "position": {"world": "world", "x": 2.5, "y": 64, "z": 2.5, "yaw": 0, "pitch": 0}%s}
                """.formatted(NPC, extra));
        return harness;
    }
}

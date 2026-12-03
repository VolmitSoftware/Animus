package art.arcane.animus.core.runtime;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

import art.arcane.animus.core.AnimusRuntime;
import art.arcane.animus.core.Platform;
import art.arcane.animus.core.RuntimeEnvironment;
import art.arcane.animus.core.navigation.MovementProfile;
import art.arcane.animus.core.navigation.VoxelSnapshot.Cell;
import art.arcane.animus.core.virtual.Vec3;
import art.arcane.animus.core.virtual.WorldPosition;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

/** A route that waits its turn behind more routes than one tick serves still walks at its own speed. */
class RouteTurnCatchUpTest {
    private static final UUID FIRST = UUID.fromString("6c1f0c52-6f0e-4f43-a3a3-9d1f8f8a0c21"), SECOND = UUID.fromString("6c1f0c52-6f0e-4f43-a3a3-9d1f8f8a0c22");
    @TempDir Path directory;

    @Test void aStepCoversTheTicksSinceTheRoutesLastTurnUpToOneBlock() {
        assertEquals(0.2, RouteRules.stepDistance(0.2, 1), 1e-9);
        assertEquals(0.4, RouteRules.stepDistance(0.2, 2), 1e-9);
        assertEquals(1, RouteRules.stepDistance(0.2, 40), 1e-9, "a long wait never jumps more than a block");
        assertEquals(1.5, RouteRules.stepDistance(1.5, 3), 1e-9, "a step already longer than a block is never shortened");
    }

    @Test void twoWalkersSharingOneRouteTurnEachKeepTheirSpeed() throws IOException {
        Files.writeString(directory.resolve("config.toml"), "[navigation]\nroutesPerTick = 1\n");
        Path npcs = directory.resolve("npcs/test");
        Files.createDirectories(npcs);
        AnimusRuntime runtime = new AnimusRuntime(new RuntimeEnvironment(Platform.BUKKIT, "26.3", directory));
        runtime.start();
        assertEquals(1, runtime.navigationSettings().routesPerTick());
        ViewerWatchRaceTest.Harness harness = new ViewerWatchRaceTest.Harness(runtime, npcs);
        harness.terrain = (int x, int y, int z) -> y < 64 ? Cell.SOLID : Cell.AIR;
        harness.service = new PersistedNpcService<>(harness.host, runtime, Runnable::run, PersistedNpcService.Settings.DEFAULT);
        write(npcs, "first", FIRST, 2.5);
        write(npcs, "second", SECOND, 6.5);
        runtime.npcs().reload();
        harness.service.refresh();
        harness.tick(5);
        harness.service.navigate("first", new WorldPosition("world", new Vec3(40.5, 64, 2.5)), MovementProfile.Mode.WALK, 4);
        harness.service.navigate("second", new WorldPosition("world", new Vec3(40.5, 64, 6.5)), MovementProfile.Mode.WALK, 4);
        until(harness, "first");
        until(harness, "second");
        harness.tick(2);
        double start = x(harness, FIRST);
        harness.tick(40);
        double walked = x(harness, FIRST) - start;
        assertTrue(walked > 7, "forty ticks at four blocks a second cover eight blocks with half the turns: " + walked);
    }

    private static void write(Path npcs, String id, UUID uuid, double z) throws IOException {
        Files.writeString(npcs.resolve(id + ".json"), """
                {"schemaVersion": 2, "revision": 1, "uuid": "%s", "id": "%s", "group": "test", "name": "Walker", "type": "minecraft:villager", "spawned": true,
                 "position": {"world": "world", "x": 2.5, "y": 64, "z": %s, "yaw": 0, "pitch": 0}}
                """.formatted(uuid, id, z));
    }
    private static double x(ViewerWatchRaceTest.Harness harness, UUID npc) { return harness.service.state(npc).orElseThrow().position().point().x(); }
    private static void until(ViewerWatchRaceTest.Harness harness, String npc) {
        long deadline = System.nanoTime() + 20_000_000_000L;
        while (System.nanoTime() < deadline) {
            if (harness.service.navigationStatus(npc).contains(": moving;")) return;
            if (harness.service.navigationStatus(npc).contains("planning")) {
                try { Thread.sleep(2); } catch (InterruptedException interrupted) { Thread.currentThread().interrupt(); }
            }
            harness.tick(1);
        }
        fail("no walk: " + harness.service.navigationStatus(npc));
    }
}

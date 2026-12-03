package art.arcane.animus.core.runtime;

import art.arcane.animus.core.AnimusRuntime;
import art.arcane.animus.core.Platform;
import art.arcane.animus.core.RuntimeEnvironment;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import static org.junit.jupiter.api.Assertions.assertEquals;

/** A player kept out by {@code [npcs] maximumViewers} is logged once, and again only after the cap cleared in between. */
class ViewerCapTest {
    @TempDir Path directory;

    @Test
    void aPlayerTheViewerCapKeepsOutIsLoggedOnceUntilTheCapClears() throws IOException {
        Path npcs = directory.resolve("npcs/test");
        Files.createDirectories(npcs);
        AnimusRuntime runtime = new AnimusRuntime(new RuntimeEnvironment(Platform.BUKKIT, "26.3", directory));
        runtime.start();
        ViewerWatchRaceTest.Harness harness = new ViewerWatchRaceTest.Harness(runtime, npcs);
        ViewerWatchRaceTest.Player other = new ViewerWatchRaceTest.Player(UUID.randomUUID(), "Other");
        harness.online.add(other);
        PersistedNpcService.Settings defaults = PersistedNpcService.Settings.DEFAULT;
        PersistedNpcService.Settings one = new PersistedNpcService.Settings(defaults.enabled(), defaults.viewDistance(), defaults.maximumVisible(), 1,
                defaults.updatesPerTick(), defaults.packetsPerTick(), defaults.pendingSpawnsPerViewer(), defaults.lookUpdatesPerTick(),
                defaults.simulationPerTick(), defaults.queuePerViewer(), defaults.degradedIntervalTicks());
        harness.service = new PersistedNpcService<>(harness.host, runtime, Runnable::run, one);

        harness.tick(60);
        assertEquals(1, capWarnings(harness).size(), harness.warnings.toString());

        harness.online.remove(harness.player);
        harness.service.quit(harness.player);
        harness.tick(30);
        assertEquals(1, capWarnings(harness).size(), "the other player took the free place; nobody waits");

        harness.online.add(harness.player);
        harness.service.joined(harness.player);
        harness.tick(30);
        assertEquals(2, capWarnings(harness).size(), harness.warnings.toString());
    }

    private static List<String> capWarnings(ViewerWatchRaceTest.Harness harness) {
        return harness.warnings.stream().filter((String line) -> line.contains("maximumViewers")).toList();
    }
}

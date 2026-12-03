package art.arcane.animus.core.runtime;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

import art.arcane.animus.core.AnimusRuntime;
import art.arcane.animus.core.Platform;
import art.arcane.animus.core.RuntimeEnvironment;
import art.arcane.animus.core.combat.CombatEngine;
import art.arcane.animus.core.combat.CombatLoadout;
import art.arcane.animus.core.combat.CombatSettings;
import art.arcane.animus.core.combat.CombatTarget;
import art.arcane.animus.core.combat.CombatWorld;
import art.arcane.animus.core.combat.ProtectionAdapter;
import art.arcane.animus.core.combat.RangedWeapon;
import art.arcane.animus.core.combat.TargetKind;
import art.arcane.animus.core.combat.TargetRef;
import art.arcane.animus.core.combat.VanillaMelee;
import art.arcane.animus.core.config.CombatBudgets;
import art.arcane.animus.core.navigation.VoxelSnapshot.Cell;
import art.arcane.animus.core.virtual.Vec3;
import art.arcane.animus.core.virtual.WorldPosition;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Optional;
import java.util.Random;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

/** A hit that knocks a patrolling NPC aside and starts no fight leaves the patrol going once the push is over. */
class CombatPatrolResumeTest {
    private static final UUID NPC = UUID.fromString("8f0c2c52-6f0e-4f43-a3a3-9d1f8f8a0c11");
    private static final String ID = "walker";
    private static final TargetRef ALEX = new TargetRef(TargetKind.PLAYER, new UUID(7, 3));

    @TempDir Path directory;

    private static RuntimeCombatWorld<ViewerWatchRaceTest.Player, Object> world(ViewerWatchRaceTest.Harness harness) {
        return new RuntimeCombatWorld<>(harness.service, harness.host) {
            @Override public boolean playersNear(WorldPosition center, double radius) { return true; }
            @Override public Optional<CombatTarget> real(TargetRef ref) { return Optional.empty(); }
            @Override public List<CombatTarget> nearbyReal(WorldPosition center, double radius, int limit) { return List.of(); }
            @Override public Visibility lineOfSight(String world, Vec3 from, Vec3 to) { return Visibility.CLEAR; }
            @Override public DamageOutcome damageReal(UUID attacker, CombatTarget target, double amount, DamageKind kind, double reach, double knockback, boolean victimDrops) {
                return new DamageOutcome(DamageStatus.APPLIED, amount, false);
            }
            @Override public boolean applyEffect(UUID attacker, CombatTarget target, CombatSettings.Effect effect) { return false; }
            @Override public boolean permitted(TargetRef player, String node) { return false; }
            @Override public void tell(UUID player, String speaker, String message) { }
            @Override public Optional<UUID> launchHelper(UUID owner, WorldPosition from, Vec3 velocity, RangedWeapon weapon) { return Optional.empty(); }
            @Override public Optional<Vec3> helperPosition(UUID helper) { return Optional.empty(); }
            @Override public void removeHelper(UUID helper) { }
            @Override public Optional<WorldPosition> resolve(CombatSettings.Location location) { return Optional.empty(); }
            @Override public void drop(WorldPosition at, List<Drop> items, int experience) { }
        };
    }

    private ViewerWatchRaceTest.Harness harness(String modules) throws IOException {
        Path npcs = directory.resolve("npcs/test");
        Files.createDirectories(npcs);
        AnimusRuntime runtime = new AnimusRuntime(new RuntimeEnvironment(Platform.BUKKIT, "26.3", directory));
        runtime.start();
        ViewerWatchRaceTest.Harness harness = new ViewerWatchRaceTest.Harness(runtime, npcs);
        harness.terrain = (int x, int y, int z) -> y < 64 ? Cell.SOLID : Cell.AIR;
        harness.service = new PersistedNpcService<>(harness.host, runtime, Runnable::run, PersistedNpcService.Settings.DEFAULT);
        Files.writeString(npcs.resolve(ID + ".json"), """
                {"schemaVersion": 2, "revision": 1, "uuid": "%s", "id": "%s", "group": "test", "name": "Walker", "type": "minecraft:villager", "spawned": true,
                 "position": {"world": "world", "x": 2.5, "y": 64, "z": 2.5, "yaw": 0, "pitch": 0}, "modules": %s}
                """.formatted(NPC, ID, modules));
        runtime.npcs().reload();
        harness.service.refresh();
        return harness;
    }

    private static void until(ViewerWatchRaceTest.Harness harness, CombatEngine engine, int limit, String status) {
        long deadline = System.nanoTime() + 20_000_000_000L;
        for (int tick = 0; tick < limit; tick++) {
            if (harness.service.navigationStatus(ID).contains(status)) return;
            if (harness.service.navigationStatus(ID).contains(": planning;") && System.nanoTime() < deadline) {
                try { Thread.sleep(2); } catch (InterruptedException interrupted) { Thread.currentThread().interrupt(); }
                tick--;
            }
            engine.tick(); harness.tick(1);
        }
        fail("no " + status + " within " + limit + " ticks: " + harness.service.navigationStatus(ID));
    }

    @Test void aPassivePatrolKnockedAsideWalksOnOnceThePushSettles() throws IOException {
        ViewerWatchRaceTest.Harness harness = harness("""
                {"animus:health": {"killable": true, "maximumHealth": 100},
                 "animus:navigation": {"enabled": true, "speed": 2, "waitTicks": 0, "loop": true, "points": [{"x": 20, "y": 64, "z": 2}, {"x": 2, "y": 64, "z": 2}]}}
                """);
        RuntimeCombatWorld<ViewerWatchRaceTest.Player, Object> world = world(harness);
        CombatEngine engine = new CombatEngine(CombatBudgets.DEFAULT, world, ProtectionAdapter.NONE, new Random(7), (String line) -> {});
        assertTrue(engine.register(NPC, ID, CombatSettings.active(harness.runtime.npcs().snapshot().get(ID)).orElseThrow(), CombatLoadout.NONE));
        until(harness, engine, 400, ": moving;");

        Vec3 before = world.npc(NPC).orElseThrow().position().point();
        WorldPosition from = new WorldPosition("world", new Vec3(before.x(), 64, before.z() - 2));
        CombatEngine.PlayerHit hit = engine.playerAttack(NPC, ALEX, from, VanillaMelee.Swing.standing(1), VanillaMelee.Weapon.EMPTY);
        assertEquals(CombatWorld.DamageStatus.APPLIED, hit.outcome().status());
        assertFalse(before.equals(world.npc(NPC).orElseThrow().position().point()), "the hit pushes the walker aside");
        assertFalse(harness.service.routing(ID), "the push cuts the patrol short: " + harness.service.navigationStatus(ID));

        until(harness, engine, 200, ": moving;");
        assertTrue(harness.service.routing(ID), harness.service.navigationStatus(ID));
    }

    @Test void anAdministratorStopIsNotUndoneByALaterPush() throws IOException {
        ViewerWatchRaceTest.Harness harness = harness("""
                {"animus:health": {"killable": true, "maximumHealth": 100},
                 "animus:navigation": {"enabled": true, "speed": 2, "waitTicks": 0, "loop": true, "points": [{"x": 20, "y": 64, "z": 2}, {"x": 2, "y": 64, "z": 2}]}}
                """);
        RuntimeCombatWorld<ViewerWatchRaceTest.Player, Object> world = world(harness);
        CombatEngine engine = new CombatEngine(CombatBudgets.DEFAULT, world, ProtectionAdapter.NONE, new Random(7), (String line) -> {});
        assertTrue(engine.register(NPC, ID, CombatSettings.active(harness.runtime.npcs().snapshot().get(ID)).orElseThrow(), CombatLoadout.NONE));
        until(harness, engine, 400, ": moving;");
        assertTrue(harness.service.stopNavigation(ID));

        Vec3 before = world.npc(NPC).orElseThrow().position().point();
        engine.playerAttack(NPC, ALEX, new WorldPosition("world", new Vec3(before.x(), 64, before.z() - 2)), VanillaMelee.Swing.standing(1), VanillaMelee.Weapon.EMPTY);
        for (int tick = 0; tick < 60; tick++) { engine.tick(); harness.tick(1); }
        assertFalse(harness.service.routing(ID), "a stopped patrol stays stopped: " + harness.service.navigationStatus(ID));
    }
}

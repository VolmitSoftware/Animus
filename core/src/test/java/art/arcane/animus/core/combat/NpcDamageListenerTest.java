package art.arcane.animus.core.combat;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import art.arcane.animus.core.config.CombatBudgets;
import java.util.ArrayList;
import java.util.List;
import java.util.Random;
import java.util.UUID;
import java.util.function.DoubleUnaryOperator;
import org.junit.jupiter.api.Test;

/** Every hit on an NPC passes the platform's damage listeners last: a refusal leaves the NPC as it was, a change sets its loss. */
class NpcDamageListenerTest {
    /** Records what the listeners see and answers with {@link #answer}. */
    private static final class Listening extends MockCombatWorld {
        final List<String> heard = new ArrayList<>();
        DoubleUnaryOperator answer = (double amount) -> amount;
        @Override public double damaging(UUID npc, TargetRef attacker, DamageCause cause, double amount) {
            heard.add(cause + " " + (attacker == null ? "none" : attacker.kind().name()));
            return answer.applyAsDouble(amount);
        }
    }

    private final Listening world = new Listening();
    private final CombatEngine engine = new CombatEngine(CombatBudgets.DEFAULT, world, ProtectionAdapter.NONE, new Random(3), (String line) -> {});

    private UUID killable(String health, double maximum) {
        UUID npc = world.npc(0, 0, maximum);
        CombatSettings settings = CombatSettings.parse(HealthSettingsTest.definition("{\"animus:health\":" + health + "}", null)).orElseThrow();
        assertTrue(engine.register(npc, "villager", settings, CombatLoadout.NONE));
        return npc;
    }
    private double health(UUID npc) { return world.npc(npc).orElseThrow().health(); }
    private CombatWorld.DamageOutcome punch(UUID npc, double amount) {
        return CombatTesting.hit(engine, npc, new TargetRef(TargetKind.PLAYER, world.player("Alice", 1, 0)), MockCombatWorld.at(-1, 64, 0), amount);
    }

    @Test void aRefusedKillingBlowLeavesHealthKnockbackAndDropsAlone() {
        UUID npc = killable("{\"killable\":true,\"invulnerableTicks\":0,\"death\":{\"experience\":4,\"drops\":[{\"item\":{\"id\":\"minecraft:emerald\"}}]}}", 4);
        world.answer = (double amount) -> 0;
        assertEquals(CombatWorld.DamageStatus.CANCELLED, punch(npc, 10).status());
        assertEquals(4, health(npc));
        assertNull(world.knocked.get(npc), "no knockback");
        assertEquals(List.of(), world.drops);
        assertEquals(0, world.experience);
        assertEquals(List.of(), world.credits);
        assertNotEquals(CombatState.DEAD, engine.status(npc).orElseThrow().state());
        assertEquals(List.of("MELEE PLAYER"), world.heard);
    }

    @Test void theAmountAListenerSetsIsWhatTheNpcLoses() {
        UUID npc = killable("{\"killable\":true,\"invulnerableTicks\":0}", 20);
        world.answer = (double amount) -> 1.5;
        assertEquals(CombatWorld.DamageStatus.APPLIED, punch(npc, 6).status());
        assertEquals(18.5, health(npc), 1e-9);
        assertEquals(.4, world.knocked.get(npc), 1e-9, "an allowed hit still knocks back");
    }

    @Test void theEnvironmentReachesTheListenersWithNoAttacker() {
        UUID npc = killable("{\"killable\":true,\"invulnerableTicks\":0,\"sources\":[\"fall\",\"lava\"]}", 20);
        assertEquals(CombatWorld.DamageStatus.APPLIED, engine.environment(npc, HealthSettings.DamageSource.FALL, 3).status());
        assertEquals(17, health(npc), 1e-9);
        world.answer = (double amount) -> 0;
        assertEquals(CombatWorld.DamageStatus.CANCELLED, engine.environment(npc, HealthSettings.DamageSource.LAVA, 4).status());
        assertEquals(17, health(npc), 1e-9);
        assertEquals(List.of("FALL none", "LAVA none"), world.heard);
    }

    @Test void aHitTheNpcIgnoresNeverReachesTheListeners() {
        UUID npc = killable("{\"killable\":true,\"sources\":[\"mobs\"]}", 20);
        assertEquals(CombatWorld.DamageStatus.NO_CHANGE, punch(npc, 5).status());
        assertEquals(List.of(), world.heard);
    }
}

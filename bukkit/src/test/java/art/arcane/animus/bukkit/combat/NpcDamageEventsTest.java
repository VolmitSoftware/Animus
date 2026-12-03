package art.arcane.animus.bukkit.combat;

import static org.junit.jupiter.api.Assertions.assertEquals;

import art.arcane.animus.bukkit.event.VirtualNpcDamagedEvent;
import art.arcane.animus.core.combat.CombatWorld;
import art.arcane.animus.core.combat.TargetKind;
import art.arcane.animus.core.combat.TargetRef;
import java.lang.reflect.Method;
import java.lang.reflect.Proxy;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import java.util.function.Consumer;
import org.bukkit.event.Event;
import org.bukkit.event.EventPriority;
import org.bukkit.event.Listener;
import org.bukkit.plugin.Plugin;
import org.bukkit.plugin.PluginManager;
import org.bukkit.plugin.RegisteredListener;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;

/** The damaged event carries the hit as the engine sees it, and what listeners decide is what the NPC loses. */
class NpcDamageEventsTest {
    private interface Answer { Object of(String method, Object[] args); }
    private static <T> T proxy(Class<T> type, Answer answer) {
        return type.cast(Proxy.newProxyInstance(type.getClassLoader(), new Class<?>[] {type}, (Object self, Method method, Object[] args) -> {
            if (method.getName().equals("equals")) return self == args[0];
            if (method.getName().equals("hashCode")) return System.identityHashCode(self);
            if (method.getName().equals("toString")) return type.getSimpleName();
            return answer.of(method.getName(), args);
        }));
    }

    private final List<String> heard = new ArrayList<>();
    private Consumer<VirtualNpcDamagedEvent> listener = (VirtualNpcDamagedEvent event) -> {};
    private final RegisteredListener registered = new RegisteredListener(new Listener() {}, (Listener ignored, Event event) -> {},
            EventPriority.NORMAL, proxy(Plugin.class, (String method, Object[] args) -> method.equals("isEnabled") ? true : null), false);
    private final PluginManager plugins = proxy(PluginManager.class, (String method, Object[] args) -> {
        if (method.equals("callEvent") && args[0] instanceof VirtualNpcDamagedEvent event) {
            heard.add(event.getNpcKey() + " " + event.getCause() + " " + event.getAttackerType().orElse("none") + " " + event.getDamage());
            listener.accept(event);
        }
        return null;
    });

    @AfterEach void unregister() { VirtualNpcDamagedEvent.getHandlerList().unregister(registered); }

    @Test void withoutListenersNoEventIsMade() {
        assertEquals(4, NpcDamageEvents.damaging(plugins, UUID.randomUUID(), "guard", null, CombatWorld.DamageCause.FALL, 4));
        assertEquals(List.of(), heard);
    }

    @Test void listenersSeeTheHitAndDecideWhatLands() {
        VirtualNpcDamagedEvent.getHandlerList().register(registered);
        UUID npc = UUID.randomUUID(), player = UUID.randomUUID();
        TargetRef attacker = new TargetRef(TargetKind.PLAYER, player);
        assertEquals(6, NpcDamageEvents.damaging(plugins, npc, "guard", attacker, CombatWorld.DamageCause.MELEE, 6));
        listener = (VirtualNpcDamagedEvent event) -> event.setDamage(2.5);
        assertEquals(2.5, NpcDamageEvents.damaging(plugins, npc, "guard", new TargetRef(TargetKind.MOB, UUID.randomUUID()), CombatWorld.DamageCause.PROJECTILE, 6));
        listener = (VirtualNpcDamagedEvent event) -> event.setCancelled(true);
        assertEquals(0, NpcDamageEvents.damaging(plugins, npc, "guard", null, CombatWorld.DamageCause.LAVA, 3));
        assertEquals(List.of("guard MELEE player 6.0", "guard PROJECTILE mob 6.0", "guard LAVA none 3.0"), heard);
    }

    @Test void theAttackerTravelsWithItsKind() {
        VirtualNpcDamagedEvent.getHandlerList().register(registered);
        UUID other = UUID.randomUUID();
        List<Optional<UUID>> attackers = new ArrayList<>();
        listener = (VirtualNpcDamagedEvent event) -> attackers.add(event.getAttacker());
        NpcDamageEvents.damaging(plugins, UUID.randomUUID(), "guard", new TargetRef(TargetKind.NPC, other), CombatWorld.DamageCause.EFFECT, 1);
        NpcDamageEvents.damaging(plugins, UUID.randomUUID(), "guard", null, CombatWorld.DamageCause.EXPLOSION, 1);
        assertEquals(List.of(Optional.of(other), Optional.<UUID>empty()), attackers);
        assertEquals(List.of("guard EFFECT npc 1.0", "guard EXPLOSION none 1.0"), heard);
    }
}

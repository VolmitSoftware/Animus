package art.arcane.animus.bukkit.combat;

import art.arcane.animus.bukkit.event.VirtualNpcDamagedEvent;
import art.arcane.animus.core.combat.CombatWorld;
import art.arcane.animus.core.combat.TargetRef;
import java.util.Locale;
import java.util.Optional;
import java.util.UUID;
import org.bukkit.plugin.PluginManager;

/** Raises {@link VirtualNpcDamagedEvent} for every hit an NPC takes, on the NPC's owner. */
public final class NpcDamageEvents {
    private NpcDamageEvents() {}

    /** The health the hit takes after the listeners, or 0 when one cancelled it. {@code attacker} is null for the environment. */
    public static double damaging(PluginManager plugins, UUID npc, String key, TargetRef attacker, CombatWorld.DamageCause cause, double amount) {
        if (!(amount > 0) || VirtualNpcDamagedEvent.getHandlerList().getRegisteredListeners().length == 0) return amount;
        Optional<TargetRef> by = Optional.ofNullable(attacker);
        VirtualNpcDamagedEvent event = new VirtualNpcDamagedEvent(npc, key, cause(cause), by.map(TargetRef::id),
                by.map((TargetRef ref) -> ref.kind().name().toLowerCase(Locale.ROOT)), amount);
        plugins.callEvent(event);
        return event.isCancelled() ? 0 : event.getDamage();
    }

    static VirtualNpcDamagedEvent.Cause cause(CombatWorld.DamageCause cause) {
        return switch (cause) {
            case MELEE -> VirtualNpcDamagedEvent.Cause.MELEE;
            case PROJECTILE -> VirtualNpcDamagedEvent.Cause.PROJECTILE;
            case EFFECT -> VirtualNpcDamagedEvent.Cause.EFFECT;
            case EXPLOSION -> VirtualNpcDamagedEvent.Cause.EXPLOSION;
            case FIRE -> VirtualNpcDamagedEvent.Cause.FIRE;
            case LAVA -> VirtualNpcDamagedEvent.Cause.LAVA;
            case FALL -> VirtualNpcDamagedEvent.Cause.FALL;
        };
    }
}

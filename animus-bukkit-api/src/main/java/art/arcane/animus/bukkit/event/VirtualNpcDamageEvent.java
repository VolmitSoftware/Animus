package art.arcane.animus.bukkit.event;

import java.util.Objects;
import java.util.UUID;
import org.bukkit.entity.LivingEntity;
import org.bukkit.event.Cancellable;
import org.bukkit.event.Event;
import org.bukkit.event.HandlerList;

/**
 * Before an NPC damages a real player or mob, on the thread that owns that entity. The Bukkit damage that follows names no
 * attacker entity, since none stands behind an NPC. For damage an NPC takes, see {@link VirtualNpcDamagedEvent}.
 */
public final class VirtualNpcDamageEvent extends Event implements Cancellable {
    private static final HandlerList HANDLERS = new HandlerList();
    private final UUID npcId;
    private final String npcKey;
    private final LivingEntity target;
    private double damage;
    private boolean cancelled;
    /**
     * For code built against 1.3, without the NPC id: {@link #getNpcKey} answers an empty string.
     *
     * @param npcId the NPC's UUID
     * @param target the entity it hits
     * @param damage the damage, above 0 and at most 100
     */
    public VirtualNpcDamageEvent(UUID npcId, LivingEntity target, double damage) { this(npcId, "", target, damage); }
    /**
     * The event for one hit by an NPC.
     *
     * @param npcId the NPC's UUID
     * @param npcKey the NPC's id
     * @param target the entity it hits
     * @param damage the damage, above 0 and at most 100
     * @since 1.4
     */
    public VirtualNpcDamageEvent(UUID npcId, String npcKey, LivingEntity target, double damage) {
        this.npcId = Objects.requireNonNull(npcId); this.npcKey = Objects.requireNonNull(npcKey); this.target = Objects.requireNonNull(target); setDamage(damage);
    }
    /** {@return the NPC's UUID} */
    public UUID getNpcId() { return npcId; }
    /** {@return the NPC id used in commands and file names, such as {@code guard}; empty when the event was made without it} */
    public String getNpcKey() { return npcKey; }
    /** {@return the entity the NPC hits; on Folia, owned by this thread} */
    public LivingEntity getTarget() { return target; }
    /** {@return the damage, above 0 and at most 100} */
    public double getDamage() { return damage; }
    /**
     * Changes the damage. Cancel the event to deal none.
     *
     * @param damage above 0 and at most 100
     */
    public void setDamage(double damage) {
        if (!Double.isFinite(damage) || damage <= 0 || damage > 100) throw new IllegalArgumentException("Damage must be (0,100]");
        this.damage = damage;
    }
    @Override public boolean isCancelled() { return cancelled; }
    @Override public void setCancelled(boolean cancelled) { this.cancelled = cancelled; }
    @Override public HandlerList getHandlers() { return HANDLERS; }
    /** {@return the handlers of this event} */
    public static HandlerList getHandlerList() { return HANDLERS; }
}

package art.arcane.animus.bukkit.event;

import java.util.Objects;
import java.util.UUID;
import org.bukkit.entity.Mob;
import org.bukkit.event.Cancellable;
import org.bukkit.event.Event;
import org.bukkit.event.HandlerList;

/**
 * Before a real mob's melee hit reaches an NPC: a mob a plugin set on the NPC, or one that hit the NPC's stand-in body. Fired
 * on the mob's thread, before the NPC's defense; {@link VirtualNpcDamagedEvent} still fires after it, on the NPC's thread.
 */
public final class VirtualNpcDamagedByMobEvent extends Event implements Cancellable {
    private static final HandlerList HANDLERS = new HandlerList();
    private final UUID npcId;
    private final String npcKey;
    private final Mob mob;
    private double damage;
    private boolean cancelled;
    /**
     * For code built against 1.3, without the NPC id: {@link #getNpcKey} answers an empty string.
     *
     * @param npcId the NPC's UUID
     * @param mob the mob that hits
     * @param damage the damage, above 0 and at most 100
     */
    public VirtualNpcDamagedByMobEvent(UUID npcId, Mob mob, double damage) { this(npcId, "", mob, damage); }
    /**
     * The event for one mob hit.
     *
     * @param npcId the NPC's UUID
     * @param npcKey the NPC's id
     * @param mob the mob that hits
     * @param damage the damage, above 0 and at most 100
     * @since 1.4
     */
    public VirtualNpcDamagedByMobEvent(UUID npcId, String npcKey, Mob mob, double damage) {
        this.npcId = Objects.requireNonNull(npcId); this.npcKey = Objects.requireNonNull(npcKey); this.mob = Objects.requireNonNull(mob); setDamage(damage);
    }
    /** {@return the NPC's UUID} */
    public UUID getNpcId() { return npcId; }
    /** {@return the NPC id used in commands and file names, such as {@code guard}; empty when the event was made without it} */
    public String getNpcKey() { return npcKey; }
    /** {@return the mob that hits the NPC} */
    public Mob getMob() { return mob; }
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

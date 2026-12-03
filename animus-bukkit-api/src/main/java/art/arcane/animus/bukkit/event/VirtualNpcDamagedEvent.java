package art.arcane.animus.bukkit.event;

import java.util.Objects;
import java.util.Optional;
import java.util.UUID;
import org.bukkit.event.Cancellable;
import org.bukkit.event.Event;
import org.bukkit.event.HandlerList;

/**
 * An NPC is about to lose health, whatever hurt it: a player's or mob's hit, another NPC's attack, a projectile, a potion's
 * instant damage, an explosion, fire, lava or a fall. It fires after protection plugins, the NPC's {@code animus:health}
 * sources, invulnerability and armor have had their say, so {@link #getDamage} is the health the hit takes, and only for
 * NPCs that can be hurt. Cancelling it leaves the NPC's health, knockback, death and drops as if the hit never landed.
 * <p>
 * Fired synchronously on the thread that owns the NPC: the main thread, or on Folia the NPC's region thread, which may not
 * own the attacker. Use the attacker's UUID to schedule work on its own thread. Narrower events fire earlier for some
 * causes: {@link VirtualNpcDamagedByMobEvent} for a mob's melee hit, on the mob's thread, and
 * {@link VirtualNpcInteractionEvent} for a player's attack click.
 *
 * @since 1.4
 */
public final class VirtualNpcDamagedEvent extends Event implements Cancellable {
    /** What dealt the damage. {@code EFFECT} is a potion's instant damage, thrown or from a cloud. */
    public enum Cause {
        /** A player's, mob's or NPC's melee hit. */
        MELEE,
        /** An arrow, trident or other projectile. */
        PROJECTILE,
        /** A potion's instant damage. */
        EFFECT,
        /** An explosion. */
        EXPLOSION,
        /** Fire or burning. */
        FIRE,
        /** Lava. */
        LAVA,
        /** A fall. */
        FALL
    }
    private static final HandlerList HANDLERS = new HandlerList();
    private final UUID npcId;
    private final String npcKey;
    private final Cause cause;
    private final Optional<UUID> attacker;
    private final Optional<String> attackerType;
    private double damage;
    private boolean cancelled;

    /**
     * The event for one hit on an NPC.
     *
     * @param npcId the NPC's UUID
     * @param npcKey the NPC's id
     * @param cause what dealt the damage
     * @param attacker the player, mob or NPC behind the hit; empty for fire, lava, a fall or an explosion nobody caused
     * @param attackerType {@code player}, {@code mob} or {@code npc}, present exactly when {@code attacker} is
     * @param damage health the hit takes, above 0
     */
    public VirtualNpcDamagedEvent(UUID npcId, String npcKey, Cause cause, Optional<UUID> attacker, Optional<String> attackerType, double damage) {
        this.npcId = Objects.requireNonNull(npcId); this.npcKey = Objects.requireNonNull(npcKey); this.cause = Objects.requireNonNull(cause);
        this.attacker = Objects.requireNonNull(attacker); this.attackerType = Objects.requireNonNull(attackerType);
        if (attacker.isPresent() != attackerType.isPresent()) throw new IllegalArgumentException("An attacker needs its type");
        setDamage(damage);
    }
    /** {@return the NPC's UUID} */
    public UUID getNpcId() { return npcId; }
    /** {@return the NPC id used in commands and file names, such as {@code guard}} */
    public String getNpcKey() { return npcKey; }
    /** {@return what dealt the damage} */
    public Cause getCause() { return cause; }
    /** {@return the UUID of the player, mob or NPC behind the hit; for a projectile, its shooter} */
    public Optional<UUID> getAttacker() { return attacker; }
    /** {@return {@code player}, {@code mob} or {@code npc}, when there is an attacker} */
    public Optional<String> getAttackerType() { return attackerType; }
    /** {@return health the hit takes, above 0} */
    public double getDamage() { return damage; }
    /**
     * Changes the health the hit takes. Cancel the event to deal none.
     *
     * @param damage finite and above 0
     */
    public void setDamage(double damage) {
        if (!Double.isFinite(damage) || damage <= 0) throw new IllegalArgumentException("Damage must be finite and above 0");
        this.damage = damage;
    }
    @Override public boolean isCancelled() { return cancelled; }
    @Override public void setCancelled(boolean cancelled) { this.cancelled = cancelled; }
    @Override public HandlerList getHandlers() { return HANDLERS; }
    /** {@return the handlers of this event} */
    public static HandlerList getHandlerList() { return HANDLERS; }
}

package art.arcane.animus.bukkit.event;

import java.util.Objects;
import java.util.UUID;
import org.bukkit.entity.Player;
import org.bukkit.event.Cancellable;
import org.bukkit.event.Event;
import org.bukkit.event.HandlerList;

/**
 * Fired after authoritative virtual hit validation; no Bukkit NPC entity is fabricated.
 * On Folia this synchronous event runs on the viewer's region thread, not a global owner.
 * Listeners must separately verify ownership of any other entities or terrain they access.
 */
public final class VirtualNpcInteractionEvent extends Event implements Cancellable {
    /** A right click ({@code INTERACT}) or a left click ({@code ATTACK}). */
    public enum Action {
        /** A right click. */
        INTERACT,
        /** A left click or hit. */
        ATTACK
    }
    private static final HandlerList HANDLERS = new HandlerList();
    private final Player viewer;
    private final UUID npcId;
    private final String npcKey;
    private final Action action;
    private final double distance;
    private final boolean preview;
    private boolean cancelled;

    /**
     * For code built against 1.3, without the NPC id: {@link #getNpcKey} answers an empty string.
     *
     * @param viewer the player who clicked
     * @param npcId the NPC's UUID
     * @param action the click
     * @param distance how far the hit was from the player, in blocks
     * @param preview true for a preview body
     */
    public VirtualNpcInteractionEvent(Player viewer, UUID npcId, Action action, double distance, boolean preview) {
        this(viewer, npcId, "", action, distance, preview);
    }
    /**
     * The event for one click.
     *
     * @param viewer the player who clicked
     * @param npcId the NPC's UUID
     * @param npcKey the NPC's id
     * @param action the click
     * @param distance how far the hit was from the player, in blocks
     * @param preview true for a preview body
     * @since 1.4
     */
    public VirtualNpcInteractionEvent(Player viewer, UUID npcId, String npcKey, Action action, double distance, boolean preview) {
        this.viewer = Objects.requireNonNull(viewer);
        this.npcId = Objects.requireNonNull(npcId);
        this.npcKey = Objects.requireNonNull(npcKey);
        this.action = Objects.requireNonNull(action);
        if (!Double.isFinite(distance) || distance < 0) throw new IllegalArgumentException("Invalid hit distance");
        this.distance = distance;
        this.preview = preview;
    }
    /** {@return the player who clicked} */
    public Player getViewer() { return viewer; }
    /** {@return the NPC's UUID} */
    public UUID getNpcId() { return npcId; }
    /** {@return the NPC id used in commands and file names, such as {@code guard}; empty for a preview body} */
    public String getNpcKey() { return npcKey; }
    /** {@return the click} */
    public Action getAction() { return action; }
    /** {@return how far the hit was from the player, in blocks} */
    public double getDistance() { return distance; }
    /** {@return whether a preview body was clicked; such a click must not run real commands, damage or other world changes} */
    public boolean isPreview() { return preview; }
    @Override public boolean isCancelled() { return cancelled; }
    @Override public void setCancelled(boolean cancelled) { this.cancelled = cancelled; }
    @Override public HandlerList getHandlers() { return HANDLERS; }
    /** {@return the handlers of this event} */
    public static HandlerList getHandlerList() { return HANDLERS; }
}

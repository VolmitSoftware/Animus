package art.arcane.animus.bukkit.event;

import java.util.Objects;
import java.util.UUID;
import org.bukkit.event.Event;
import org.bukkit.event.HandlerList;

/**
 * A saved or temporary NPC definition was created: in game, by a plugin or Java module, from the web editor, by an import, or restored with {@code /animus undo}.
 * <p>
 * Fired on the main thread, or the global region thread on Folia, in the server tick after the change was saved. Several
 * changes to one NPC within a tick arrive as one event. Startup fires none. A definition whose id stays but whose UUID
 * changes arrives as a remove of the old UUID and a create of the new one.
 *
 * @since 1.4
 */
public final class VirtualNpcCreateEvent extends Event {
    private static final HandlerList HANDLERS = new HandlerList();
    private final UUID npcId;
    private final String npcKey;

    /**
     * The event for one created NPC.
     *
     * @param npcId the NPC's UUID
     * @param npcKey the NPC's id
     */
    public VirtualNpcCreateEvent(UUID npcId, String npcKey) {
        this.npcId = Objects.requireNonNull(npcId); this.npcKey = Objects.requireNonNull(npcKey);
    }
    /** {@return the NPC's UUID} */
    public UUID getNpcId() { return npcId; }
    /** {@return the NPC id used in commands and file names, such as {@code guard}} */
    public String getNpcKey() { return npcKey; }
    @Override public HandlerList getHandlers() { return HANDLERS; }
    /** {@return the handlers of this event} */
    public static HandlerList getHandlerList() { return HANDLERS; }
}

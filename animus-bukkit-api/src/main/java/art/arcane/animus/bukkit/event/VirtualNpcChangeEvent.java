package art.arcane.animus.bukkit.event;

import java.util.Objects;
import java.util.UUID;
import org.bukkit.event.Event;
import org.bukkit.event.HandlerList;

/**
 * A saved or temporary NPC definition was replaced by one with different content, with the same id and UUID: an edit, a command, the web editor, a module data update, a reload that read a changed file, or a death that a permadeath NPC records.
 * <p>
 * Fired on the main thread, or the global region thread on Folia, in the server tick after the change was saved. Several
 * changes to one NPC within a tick arrive as one event. Startup fires none. A definition whose id stays but whose UUID
 * changes arrives as a remove of the old UUID and a create of the new one.
 *
 * @since 1.4
 */
public final class VirtualNpcChangeEvent extends Event {
    private static final HandlerList HANDLERS = new HandlerList();
    private final UUID npcId;
    private final String npcKey;

    /**
     * The event for one changed NPC.
     *
     * @param npcId the NPC's UUID
     * @param npcKey the NPC's id
     */
    public VirtualNpcChangeEvent(UUID npcId, String npcKey) {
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

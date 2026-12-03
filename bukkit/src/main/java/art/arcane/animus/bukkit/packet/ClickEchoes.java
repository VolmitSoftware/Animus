package art.arcane.animus.bukkit.packet;

/**
 * What a client sends in the tick it clicks an NPC, after the click: the use of the held item, which it sends because no
 * entity of its own took the click, and the arm swing, which the server reads as a click on air. Both belong to the
 * click until the client's tick ends. Used on the connection's event loop only.
 */
final class ClickEchoes {
    /** At most one tick, should the end of the client's tick not arrive. */
    static final long WINDOW_NANOS = 50_000_000L;
    private boolean armed;
    private long since;

    /** A click on an NPC was taken at {@code now}. */
    void clicked(long now) { armed = true; since = now; }

    /** The client's tick ended. */
    void tickEnded() { armed = false; }

    /** Whether an item use or arm swing read at {@code now} follows a click in the same tick. */
    boolean echo(long now) {
        if (armed && now - since > WINDOW_NANOS) armed = false;
        return armed;
    }
}

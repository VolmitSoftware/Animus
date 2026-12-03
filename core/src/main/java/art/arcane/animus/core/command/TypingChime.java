package art.arcane.animus.core.command;

import java.util.Map;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;

/** The typing chime, at most once per {@link #GAP_NANOS} for each player, though completion asks on every key. Thread-safe. */
final class TypingChime {
    static final long GAP_NANOS = 100_000_000L;
    private static final int PRUNE_AT = 256;
    private final Map<UUID, Long> rung = new ConcurrentHashMap<>();

    /** Whether the player hears the chime for a request at {@code now}. */
    boolean ring(UUID player, long now) {
        boolean[] rings = {false};
        rung.compute(player, (UUID id, Long last) -> {
            if (last != null && now - last < GAP_NANOS) return last;
            rings[0] = true;
            return now;
        });
        if (rings[0] && rung.size() > PRUNE_AT) rung.values().removeIf((Long at) -> now - at >= GAP_NANOS);
        return rings[0];
    }
}

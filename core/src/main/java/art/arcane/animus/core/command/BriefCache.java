package art.arcane.animus.core.command;

import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.function.LongSupplier;
import java.util.function.Supplier;

/**
 * Completion values that cost a folder listing or a pass over every NPC, kept for {@link #KEEP_NANOS}, since completion
 * asks on every key. Thread-safe; two readers at once may both load.
 */
final class BriefCache {
    static final long KEEP_NANOS = 2_000_000_000L;
    private record Kept(long at, List<String> values) {}
    private final Map<String, Kept> kept = new ConcurrentHashMap<>();
    private final LongSupplier clock;

    BriefCache(LongSupplier clock) { this.clock = clock; }

    /** The values {@code load} gave for {@code key} in the last {@link #KEEP_NANOS}, or loads them now. */
    List<String> get(String key, Supplier<List<String>> load) {
        long now = clock.getAsLong();
        Kept found = kept.get(key);
        if (found != null && now - found.at() < KEEP_NANOS) return found.values();
        List<String> values = load.get();
        kept.put(key, new Kept(now, values));
        return values;
    }
}

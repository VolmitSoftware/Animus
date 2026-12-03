package art.arcane.animus.core.command;

import java.util.List;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;
import java.util.function.Supplier;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

/** A burst of completion requests reads a folder once; the next burst reads it again. */
class BriefCacheTest {
    @Test void aBurstReadsOnceAndALaterRequestReadsAgain() {
        AtomicLong now = new AtomicLong();
        AtomicInteger reads = new AtomicInteger();
        Supplier<List<String>> read = () -> List.of("read " + reads.incrementAndGet());
        BriefCache cache = new BriefCache(now::get);
        assertEquals(List.of("read 1"), cache.get("inbox", read));
        now.set(BriefCache.KEEP_NANOS - 1);
        assertEquals(List.of("read 1"), cache.get("inbox", read));
        now.set(BriefCache.KEEP_NANOS);
        assertEquals(List.of("read 2"), cache.get("inbox", read));
    }

    @Test void eachKindIsKeptApart() {
        BriefCache cache = new BriefCache(() -> 0L);
        assertEquals(List.of("a.yml"), cache.get("inbox", () -> List.of("a.yml")));
        assertEquals(List.of("guards"), cache.get("tag", () -> List.of("guards")));
    }
}

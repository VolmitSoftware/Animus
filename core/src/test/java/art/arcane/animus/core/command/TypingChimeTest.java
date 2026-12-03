package art.arcane.animus.core.command;

import java.util.UUID;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

/** Completion asks on every key; the chime rings once per gap for each player. */
class TypingChimeTest {
    private static final UUID ALEX = new UUID(0, 1), SAM = new UUID(0, 2);

    @Test void fastTypingRingsOncePerGap() {
        TypingChime chime = new TypingChime();
        assertTrue(chime.ring(ALEX, 0));
        assertFalse(chime.ring(ALEX, TypingChime.GAP_NANOS - 1));
        assertTrue(chime.ring(ALEX, TypingChime.GAP_NANOS));
    }

    @Test void eachPlayerHasTheirOwnGap() {
        TypingChime chime = new TypingChime();
        assertTrue(chime.ring(ALEX, 0));
        assertTrue(chime.ring(SAM, 1));
    }

    @Test void manyPlayersLeaveNoGrowingRecord() {
        TypingChime chime = new TypingChime();
        for (int player = 0; player < 10_000; player++) assertTrue(chime.ring(new UUID(1, player), player * TypingChime.GAP_NANOS));
        assertTrue(chime.ring(ALEX, 10_000 * TypingChime.GAP_NANOS));
        assertFalse(chime.ring(ALEX, 10_000 * TypingChime.GAP_NANOS + 1));
    }
}

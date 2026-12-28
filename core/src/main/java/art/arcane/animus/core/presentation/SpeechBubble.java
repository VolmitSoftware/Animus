package art.arcane.animus.core.presentation;

import java.util.Objects;

/** What an NPC says over its head and the tick it stops on. A new bubble takes the place of the one shown. */
public record SpeechBubble(String text, long until) {
    /** A bubble is one line over the body, so it holds only the start of a long text. */
    public static final int MAXIMUM_TEXT = 256;

    public SpeechBubble { Objects.requireNonNull(text); }

    public static String cut(String text) { return text.length() > MAXIMUM_TEXT ? text.substring(0, MAXIMUM_TEXT) : text; }

    /** {@code text} from {@code tick} on for {@code ticks}, at least one. */
    public static SpeechBubble said(String text, int ticks, long tick) { return new SpeechBubble(text, tick + Math.max(1, ticks)); }

    public boolean over(long tick) { return until <= tick; }
}

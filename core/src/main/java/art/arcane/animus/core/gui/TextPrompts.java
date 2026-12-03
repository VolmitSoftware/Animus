package art.arcane.animus.core.gui;

import art.arcane.animus.core.text.Palette;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.TimeUnit;
import java.util.function.Consumer;
import java.util.function.LongSupplier;

/**
 * The text prompts waiting on a platform, one per player, shared by the Bukkit and mod hosts. Each prompt is answered
 * exactly once: with the typed line, or empty when the player typed {@value #CANCEL}, closed the input, left, died or
 * opened another prompt. The answer runs through the owner given at the start, so it reaches the player's own thread.
 * A chat prompt lapses after {@link #CHAT_NANOS}: the next line is chat again and the prompt is answered empty.
 */
public final class TextPrompts {
    /** Typing this word, in any case, cancels the prompt. */
    public static final String CANCEL = "cancel";
    /** How long a chat prompt keeps the player's next line out of chat. */
    public static final long CHAT_NANOS = TimeUnit.MINUTES.toNanos(2);
    private static final String CONFIRM = Palette.TEXT + "Click to confirm", ESCAPE = Palette.GREY + "Esc to cancel";
    /** How an anvil prompt is answered, said on screen as it opens. */
    public static final String HOW = "Click the paper to confirm, Esc to cancel";

    /** The lore of an anvil's result paper: how to answer, then the prompt's hint when it has one. RichText source. */
    public static List<String> lore(ScreenHost.Prompt prompt) {
        return prompt.hint().isBlank() ? List.of(CONFIRM, ESCAPE) : List.of(CONFIRM, ESCAPE, Palette.GREY + prompt.hint());
    }

    /** The line an anvil prompt sends as it opens, so how to answer it shows without hovering the paper. RichText source. */
    public static String opened(ScreenHost.Prompt prompt) { return Palette.GREY + prompt.label() + ": " + Character.toLowerCase(HOW.charAt(0)) + HOW.substring(1); }

    /** What the chat fallback says: what to type, the current text when there is one, and how to cancel, then the hint. RichText source. */
    public static List<String> chat(ScreenHost.Prompt prompt) {
        String now = prompt.initial().isBlank() ? "" : " (now " + prompt.initial() + ")";
        String ask = Palette.GREY + "Type " + prompt.label() + now + " in chat, or type " + CANCEL;
        return prompt.hint().isBlank() ? List.of(ask) : List.of(ask, Palette.GREY + prompt.hint());
    }

    /** How the player answers: an anvil window, or a chat line when the anvil could not be opened. */
    public enum Input { ANVIL, CHAT }

    /** One waiting prompt. {@code window} is the platform's anvil, or null for chat. */
    public record Waiting(ScreenHost.Prompt prompt, Input input, Object window, Consumer<Runnable> owner) {
        public Waiting { Objects.requireNonNull(prompt); Objects.requireNonNull(input); Objects.requireNonNull(owner); }
    }

    private record Started(Waiting waiting, long at) {}

    private final Map<UUID, Started> waiting = new ConcurrentHashMap<>();
    private final LongSupplier nanos;

    public TextPrompts() { this(System::nanoTime); }

    TextPrompts(LongSupplier nanos) { this.nanos = Objects.requireNonNull(nanos); }

    /** Starts a prompt for the player; one already waiting is answered empty first. Returns that previous prompt. */
    public Optional<Waiting> start(UUID player, Waiting next) {
        Started previous = waiting.put(player, new Started(Objects.requireNonNull(next), nanos.getAsLong()));
        if (previous != null) answer(previous, Optional.empty());
        return Optional.ofNullable(previous).map(Started::waiting);
    }

    public Optional<Waiting> waiting(UUID player) { return Optional.ofNullable(waiting.get(player)).map(Started::waiting); }

    /** Whether {@code window} is the anvil of the player's waiting prompt. */
    public boolean owns(UUID player, Object window) {
        Started current = waiting.get(player);
        return current != null && current.waiting().window() != null && current.waiting().window().equals(window);
    }

    /**
     * The player answered. The line is trimmed; {@value #CANCEL} answers empty. False when no prompt was waiting, so
     * the platform lets the line through.
     */
    public boolean typed(UUID player, String line) {
        Started current = waiting.remove(player);
        if (current == null) return false;
        answer(current, line(line));
        return true;
    }

    /**
     * A chat line. True when it answered the player's chat prompt, so the platform must not broadcast it; false for
     * ordinary chat, an anvil prompt, or a chat prompt older than {@link #CHAT_NANOS}, which this answers empty.
     */
    public boolean chatted(UUID player, String line) {
        Started current = waiting.get(player);
        if (current == null || current.waiting().input() != Input.CHAT || !waiting.remove(player, current)) return false;
        boolean lapsed = nanos.getAsLong() - current.at() > CHAT_NANOS;
        answer(current, lapsed ? Optional.empty() : line(line));
        return !lapsed;
    }

    /** The player closed the input, left or died. False when no prompt was waiting. */
    public boolean cancel(UUID player) {
        Started current = waiting.remove(player);
        if (current == null) return false;
        answer(current, Optional.empty());
        return true;
    }

    /**
     * The anvil {@code window} closed. Cancels only the prompt that window belongs to, so the close of an anvil a newer
     * prompt replaced does nothing. False when it was not the waiting prompt's window.
     */
    public boolean closed(UUID player, Object window) {
        Started current = waiting.get(player);
        if (current == null || current.waiting().window() == null || !current.waiting().window().equals(window) || !waiting.remove(player, current)) return false;
        answer(current, Optional.empty());
        return true;
    }

    private static Optional<String> line(String line) {
        String text = line.strip();
        return text.toLowerCase(Locale.ROOT).equals(CANCEL) ? Optional.empty() : Optional.of(text);
    }

    private static void answer(Started current, Optional<String> answer) {
        current.waiting().owner().accept(() -> current.waiting().prompt().answer().accept(answer));
    }

    /** Shutdown: forgets every prompt without answering, since no owner thread runs any more. Returns who was waiting. */
    public List<UUID> clear() {
        List<UUID> players = new ArrayList<>(waiting.keySet());
        waiting.clear();
        return players;
    }
}

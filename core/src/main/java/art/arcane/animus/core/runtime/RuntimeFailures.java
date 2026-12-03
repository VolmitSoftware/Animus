package art.arcane.animus.core.runtime;

import art.arcane.animus.core.presentation.BodyTransport;
import java.io.PrintWriter;
import java.io.StringWriter;
import java.util.Objects;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.TimeUnit;
import java.util.function.Consumer;
import java.util.function.LongSupplier;

/**
 * The runtime's last error for {@code status}, and a WARN line the first time each operation fails with each cause.
 * The context (viewer, NPC) is in the line but not in the key, so one cause across many viewers logs once. At most
 * {@link #MAX_CAUSES} causes log per {@link #QUIET_NANOS}; then every cause may log again. Safe from any thread.
 */
public final class RuntimeFailures {
    static final int MAX_CAUSES = 256;
    static final long QUIET_NANOS = TimeUnit.HOURS.toNanos(1);
    private final Consumer<String> warn;
    private final LongSupplier clock;
    private final Set<String> reported = ConcurrentHashMap.newKeySet();
    private volatile boolean saturated;
    private volatile long period;
    private volatile String last;

    public RuntimeFailures(Consumer<String> warn) { this(warn, System::nanoTime); }

    RuntimeFailures(Consumer<String> warn, LongSupplier clock) {
        this.warn = Objects.requireNonNull(warn);
        this.clock = Objects.requireNonNull(clock);
        period = clock.getAsLong();
    }

    /** The last recorded error, or null. */
    public String last() { return last; }

    public void record(String operation, String context, Throwable failure) { record(operation, context, PersistedNpcService.concise(failure)); }

    public void record(String operation, String context, String error) {
        last = error;
        if (first(operation, error)) warn.accept(line(operation, context, error));
    }

    /** A failure that stopped an NPC, a viewer or the runtime: recorded as {@link #record} does, and logged with its stack trace. */
    public void fault(String operation, String context, Throwable failure) {
        String error = PersistedNpcService.concise(failure);
        last = error;
        if (!first(operation, error)) return;
        StringWriter trace = new StringWriter();
        failure.printStackTrace(new PrintWriter(trace));
        warn.accept(line(operation, context, error) + System.lineSeparator() + trace.toString().stripTrailing());
    }

    /**
     * A viewer the transport could not watch because its connection closed. It is not a runtime error, so status keeps
     * its last error, but the first time each reason happens the line names the player and the reason.
     */
    public void watchEnded(String player, Throwable failure) {
        String reason = PersistedNpcService.concise(failure);
        if (first("watch", reason))
            warn.accept("NPC runtime stopped showing NPCs to " + player + ": " + reason + "; they show again when the player rejoins, respawns or changes world");
    }

    private static String line(String operation, String context, String error) {
        return "NPC runtime " + operation + " failed" + (context == null || context.isEmpty() ? "" : " (" + context + ")") + ": " + error;
    }

    private boolean first(String operation, String cause) {
        long now = clock.getAsLong();
        if (now - period >= QUIET_NANOS) { period = now; reported.clear(); saturated = false; }
        String key = operation + "|" + cause;
        if (reported.contains(key)) return false;
        if (reported.size() >= MAX_CAUSES) {
            if (!saturated) { saturated = true; warn.accept("NPC runtime: " + MAX_CAUSES + " different failures logged this hour; new ones show only in status until the hour ends"); }
            return false;
        }
        return reported.add(key);
    }

    /** True when the failure only says the viewer's transport watch has ended: its work is dropped, not an error. */
    public static boolean viewerGone(Throwable failure) {
        for (Throwable cause = failure; cause != null; cause = cause.getCause())
            if (cause instanceof BodyTransport.ViewerUnwatched) return true;
        return false;
    }
}

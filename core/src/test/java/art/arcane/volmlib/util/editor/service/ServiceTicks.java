package art.arcane.volmlib.util.editor.service;

import java.io.IOException;

/** Runs by hand what {@link EditorService} runs on its timers, for tests that move the clock themselves. */
public final class ServiceTicks {
    private ServiceTicks() {}

    public static void frame(EditorStreams streams) { streams.tick(); }

    public static void second(EditorGate<?> gate) throws IOException { gate.housekeeping(); }

    public static void recheck(EditorGate<?> gate) { gate.recheckAdmins(); }
}

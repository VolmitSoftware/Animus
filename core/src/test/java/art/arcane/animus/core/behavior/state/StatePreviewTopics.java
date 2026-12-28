package art.arcane.animus.core.behavior.state;

import art.arcane.animus.core.behavior.BehaviorFlags;
import art.arcane.animus.core.behavior.BehaviorProgram.Lifetime;
import art.arcane.animus.core.behavior.BehaviorProgram.Scope;
import art.arcane.animus.core.behavior.BehaviorProgram.ScopedVariable;
import art.arcane.animus.core.behavior.BehaviorProgram.Type;
import art.arcane.animus.core.behavior.BehaviorProgram.Value;
import art.arcane.animus.core.behavior.BehaviorState.Subject;
import art.arcane.animus.core.behavior.BehaviorValues;
import art.arcane.animus.core.editor.PreviewCases;
import art.arcane.animus.core.storage.DocumentStore;
import com.google.gson.JsonPrimitive;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Optional;
import java.util.OptionalLong;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicLong;
import java.util.stream.Stream;
import static art.arcane.animus.core.editor.PreviewCases.map;

/** The cases of {@code state}: whose value a scope names, and when a value ends. */
public final class StatePreviewTopics {
    private StatePreviewTopics() {}

    private static final String GUIDE = "00000000-0000-4000-9000-000000000001", GUARD = "00000000-0000-4000-9000-000000000002",
            STEVE = "00000000-0000-4000-8000-000000000001", ALEX = "00000000-0000-4000-8000-000000000003", BEHAVIOR = "town:greet", OWNER = BehaviorFlags.FLAGS + "town";
    private static final Value NOTHING = BehaviorValues.read(new JsonPrimitive("nothing"));

    public static PreviewCases state() {
        PreviewCases cases = new PreviewCases();
        for (Scope scope : Scope.values()) {
            List<Object> steps = new ArrayList<>(List.of(write(scope, GUIDE, STEVE, 1, null)));
            for (String npc : List.of(GUIDE, GUARD)) for (String player : List.of(STEVE, ALEX)) steps.add(map("do", "read", "scope", scope, "npc", npc, "player", player));
            play(cases, "a value of " + scope.name().toLowerCase(Locale.ROOT), steps);
        }
        for (int left : new int[]{-1, 0, 1, 1000}) play(cases, "a value that ends in " + left + " ms", List.of(write(Scope.NPC, GUIDE, STEVE, 1, null), write(Scope.NPC, GUIDE, STEVE, 2, left), read(), later(1), read(), later(998), read(), later(1), read(), later(1), read()));
        play(cases, "a value written again without an end", List.of(write(Scope.NPC, GUIDE, STEVE, 1, 50), read(), write(Scope.NPC, GUIDE, STEVE, 2, null), read(), later(60), read()));
        play(cases, "a value written again with a later end", List.of(write(Scope.NPC, GUIDE, STEVE, 1, 50), write(Scope.NPC, GUIDE, STEVE, 1, 90), later(60), read(), later(30), read()));
        return cases;
    }

    private static Map<String, Object> write(Scope scope, String npc, String player, int value, Integer ends) { return map("do", "write", "scope", scope, "npc", npc, "player", player, "value", value, "ends", ends); }
    private static Map<String, Object> read() { return map("do", "read", "scope", Scope.NPC, "npc", GUIDE, "player", STEVE); }
    private static Map<String, Object> later(int millis) { return map("do", "later", "millis", millis); }

    private static void play(PreviewCases cases, String name, List<Object> steps) {
        AtomicLong now = new AtomicLong(1_000_000);
        try {
            Path root = Files.createTempDirectory("animus-state");
            List<Object> seen = new ArrayList<>();
            try {
                BehaviorStateStore store = BehaviorStateStore.open(new DocumentStore(root), BehaviorStateStore.Limits.defaults(), now::get, now::get);
                for (Object each : steps) {
                    Map<?, ?> step = (Map<?, ?>) each;
                    if (step.get("do").equals("later")) { now.addAndGet((int) step.get("millis")); continue; }
                    Subject subject = new Subject(OWNER, UUID.fromString((String) step.get("npc")), Optional.of(UUID.fromString((String) step.get("player"))));
                    ScopedVariable variable = new ScopedVariable((Scope) step.get("scope"), Lifetime.TRANSIENT);
                    if (step.get("do").equals("write")) {
                        Integer ends = (Integer) step.get("ends");
                        store.write(subject, Map.of("met", BehaviorValues.read(new JsonPrimitive((int) step.get("value")))), Map.of("met", variable), ends == null ? Map.of() : Map.of("met", now.get() + ends));
                        continue;
                    }
                    Value found = store.read(subject, "met", variable, NOTHING, Type.ANY);
                    OptionalLong ends = store.expiry(subject, "met", variable);
                    seen.add(map("value", found == NOTHING ? null : BehaviorValues.json(found), "ends", ends.isPresent() ? ends.getAsLong() : null, "there", found != NOTHING));
                }
            } finally {
                try (Stream<Path> files = Files.walk(root)) { for (Path file : files.sorted(Comparator.reverseOrder()).toList()) Files.delete(file); }
            }
            cases.add(name, map("now", 1_000_000, "behavior", BEHAVIOR, "steps", steps), map("seen", seen));
        } catch (IOException failure) { throw new UncheckedIOException(failure); }
    }
}

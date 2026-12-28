package art.arcane.animus.core.behavior;

import art.arcane.animus.api.Outcome;
import art.arcane.animus.core.behavior.BehaviorProgram.ScopedVariable;
import art.arcane.animus.core.behavior.BehaviorProgram.Type;
import art.arcane.animus.core.behavior.BehaviorProgram.Value;
import art.arcane.animus.core.editor.PreviewCases;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.TreeMap;
import java.util.UUID;

/** Behavior state of one preview case, under {@code <behavior>/<owner>/<name>}, which the editor keeps the same way. */
public final class PreviewMemory implements BehaviorState {
    public static final long NOW = 1_000_000L;
    private final Map<String, Value> values = new TreeMap<>();
    private final Map<String, Long> expiries = new TreeMap<>();

    public PreviewMemory(Map<String, Object> stored) { stored.forEach((String key, Object value) -> values.put(key, BehaviorValues.read(PreviewCases.json(value)))); }

    /** What is stored now, or null for nothing. */
    public Map<String, Object> json() {
        Map<String, Object> json = new LinkedHashMap<>();
        values.forEach((String key, Value value) -> json.put(key, BehaviorValues.json(value)));
        return json.isEmpty() ? null : json;
    }
    public Map<String, Long> expiries() { return expiries.isEmpty() ? null : expiries; }

    private static String key(Subject subject, String name, ScopedVariable declaration) {
        String player = "player:" + subject.player().map(UUID::toString).orElse(""), npc = "npc:" + subject.npc();
        return subject.behavior() + "/" + switch (declaration.scope()) { case GLOBAL -> "global"; case PLAYER -> player; case NPC -> npc; case RELATIONSHIP -> npc + "+" + player; } + "/" + name;
    }

    @Override public synchronized Value read(Subject subject, String variable, ScopedVariable declaration, Value initial) { return read(subject, variable, declaration, initial, initial.type()); }
    @Override public synchronized Value read(Subject subject, String variable, ScopedVariable declaration, Value initial, Type declared) {
        Value stored = values.get(key(subject, variable, declaration));
        if (stored == null) return initial;
        if (declared != Type.ANY && stored.type() != declared) throw new Rejected(Outcome.Status.CONFLICT, "behavior-state-type-mismatch", "$.variables." + variable + ".type", "Other type");
        return stored;
    }
    @Override public void write(Subject subject, Map<String, Value> writes, Map<String, ScopedVariable> declarations) { write(subject, writes, declarations, Map.of()); }
    /** An expiry that has passed removes the key, as in the store. */
    @Override public synchronized void write(Subject subject, Map<String, Value> writes, Map<String, ScopedVariable> declarations, Map<String, Long> expiresAtMillis) {
        writes.forEach((String name, Value value) -> {
            String key = key(subject, name, declarations.get(name));
            Long expires = expiresAtMillis.get(name);
            values.remove(key);
            expiries.remove(key);
            if (expires != null && expires <= NOW) return;
            values.put(key, value);
            if (expires != null) expiries.put(key, expires);
        });
    }
}

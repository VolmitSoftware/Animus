package art.arcane.animus.core.editor;

import art.arcane.animus.core.virtual.Vec3;
import com.google.gson.JsonArray;
import com.google.gson.JsonElement;
import com.google.gson.JsonNull;
import com.google.gson.JsonObject;
import com.google.gson.JsonPrimitive;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.OptionalDouble;
import java.util.OptionalInt;
import java.util.function.Supplier;

/**
 * The cases of one preview topic: what goes into a calculation the web editor repeats, and what the plugin makes of it.
 * Numbers keep nine decimals; the editor compares to four.
 */
public final class PreviewCases {
    private static final double TOLERANCE = 1e-8;
    private final Map<String, JsonObject> cases = new LinkedHashMap<>();

    /** {@code out} is asked for here, so a case that fails says {@code fails} instead of ending the file. */
    public PreviewCases add(String name, Object in, Supplier<Object> out) {
        Object result;
        try { result = out.get(); }
        catch (IllegalArgumentException | IllegalStateException refused) { result = Map.of("fails", true); }
        return add(name, in, result);
    }

    public PreviewCases add(String name, Object in, Object out) {
        JsonObject entry = new JsonObject();
        entry.addProperty("name", name);
        entry.add("in", json(in));
        entry.add("out", json(out));
        if (cases.put(name, entry) != null) throw new IllegalStateException("Two cases are called " + name);
        return this;
    }

    public int size() { return cases.size(); }

    /** Keys and values in turn, in this order; a null value leaves its key out. */
    public static Map<String, Object> map(Object... entries) {
        Map<String, Object> map = new LinkedHashMap<>();
        for (int at = 0; at < entries.length; at += 2) if (entries[at + 1] != null) map.put((String) entries[at], entries[at + 1]);
        return map;
    }

    public static JsonElement json(Object value) {
        return switch (value) {
            case null -> JsonNull.INSTANCE;
            case JsonElement element -> element;
            case Optional<?> optional -> json(optional.orElse(null));
            case OptionalInt optional -> optional.isPresent() ? new JsonPrimitive(optional.getAsInt()) : JsonNull.INSTANCE;
            case OptionalDouble optional -> optional.isPresent() ? json(optional.getAsDouble()) : JsonNull.INSTANCE;
            case Double number -> number(number);
            case Float number -> number(number.doubleValue());
            case Number number -> new JsonPrimitive(number);
            case Boolean flag -> new JsonPrimitive(flag);
            case Vec3 point -> json(List.of(point.x(), point.y(), point.z()));
            case Enum<?> constant -> new JsonPrimitive(constant.name().toLowerCase(java.util.Locale.ROOT));
            case double[] numbers -> { JsonArray array = new JsonArray(); for (double number : numbers) array.add(number(number)); yield array; }
            case int[] numbers -> { JsonArray array = new JsonArray(); for (int number : numbers) array.add(number); yield array; }
            case Iterable<?> items -> { JsonArray array = new JsonArray(); for (Object item : items) array.add(json(item)); yield array; }
            case Map<?, ?> entries -> {
                JsonObject object = new JsonObject();
                entries.forEach((Object key, Object entry) -> object.add(String.valueOf(key), json(entry)));
                yield object;
            }
            default -> new JsonPrimitive(value.toString());
        };
    }

    private static JsonElement number(double value) {
        if (!Double.isFinite(value)) return JsonNull.INSTANCE;
        if (value == Math.rint(value) && Math.abs(value) < 1e15) return new JsonPrimitive((long) value);
        double rounded = Math.abs(value) < 1e5 ? Math.rint(value * 1e9) / 1e9 : value;
        return rounded == Math.rint(rounded) && Math.abs(rounded) < 1e15 ? new JsonPrimitive((long) rounded) : new JsonPrimitive(rounded);
    }

    /** One case a line, so a changed case is one changed line. */
    public String text() {
        StringBuilder out = new StringBuilder("{\n  \"cases\": [\n");
        List<JsonObject> entries = new ArrayList<>(cases.values());
        for (int at = 0; at < entries.size(); at++) out.append("    ").append(entries.get(at)).append(at + 1 < entries.size() ? ",\n" : "\n");
        return out.append("  ]\n}\n").toString();
    }

    /** The cases that differ from {@code written}, by name; empty when the file says what the plugin does. */
    public List<String> differences(JsonObject written) {
        List<String> differences = new ArrayList<>();
        Map<String, JsonObject> found = new LinkedHashMap<>();
        for (JsonElement entry : written.getAsJsonArray("cases")) found.put(entry.getAsJsonObject().get("name").getAsString(), entry.getAsJsonObject());
        cases.forEach((String name, JsonObject entry) -> {
            JsonObject other = found.remove(name);
            if (other == null) differences.add(name + ": not in the file");
            else if (!same(entry, other)) differences.add(name + ": now " + entry.get("out") + ", in the file " + other.get("out"));
        });
        found.keySet().forEach((String name) -> differences.add(name + ": only in the file"));
        return differences;
    }

    private static boolean same(JsonElement left, JsonElement right) {
        if (left.isJsonObject() && right.isJsonObject()) {
            JsonObject a = left.getAsJsonObject(), b = right.getAsJsonObject();
            return a.keySet().equals(b.keySet()) && a.keySet().stream().allMatch((String key) -> same(a.get(key), b.get(key)));
        }
        if (left.isJsonArray() && right.isJsonArray()) {
            JsonArray a = left.getAsJsonArray(), b = right.getAsJsonArray();
            if (a.size() != b.size()) return false;
            for (int at = 0; at < a.size(); at++) if (!same(a.get(at), b.get(at))) return false;
            return true;
        }
        if (left.isJsonPrimitive() && right.isJsonPrimitive() && left.getAsJsonPrimitive().isNumber() && right.getAsJsonPrimitive().isNumber()) {
            double a = left.getAsDouble(), b = right.getAsDouble();
            return a == b || Math.abs(a - b) <= TOLERANCE * Math.max(1, Math.max(Math.abs(a), Math.abs(b)));
        }
        return left.equals(right);
    }
}

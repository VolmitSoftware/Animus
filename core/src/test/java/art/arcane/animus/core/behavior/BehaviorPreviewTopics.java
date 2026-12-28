package art.arcane.animus.core.behavior;

import art.arcane.animus.core.behavior.BehaviorProgram.Type;
import art.arcane.animus.core.behavior.BehaviorProgram.Value;
import art.arcane.animus.core.editor.ListedRandom;
import art.arcane.animus.core.editor.PreviewCases;
import art.arcane.animus.core.gui.GuiExpression;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.OptionalLong;
import java.util.UUID;
import java.util.random.RandomGenerator;
import java.util.stream.IntStream;

import static art.arcane.animus.core.editor.PreviewCases.map;

/** Preview cases of behavior expressions, templates and value conversions. */
public final class BehaviorPreviewTopics {
    private BehaviorPreviewTopics() {}

    private static final String STEVE = "00000000-0000-4000-8000-000000000001", STEVEN = "00000000-0000-4000-8000-000000000002",
            ALEX = "00000000-0000-4000-8000-000000000003", NOWHERE = "00000000-0000-4000-8000-00000000000a", GUIDE = "00000000-0000-4000-9000-000000000001";
    private static final Map<String, Object> VARIABLES = map("count", 2, "price", 2.5, "word", "Hello", "done", false,
            "names", List.of("Ann", "Bo", "Cy"), "numbers", List.of(3, 1, 2), "none", List.of(), "mixed", List.of(1, "a", true),
            "item", map("name", "Sword", "stats", map("dmg", 7, "tags", List.of("sharp"))), "empty_map", Map.of(),
            "area", map("world", "world", "shape", "cuboid", "bounds", List.of(10, 60, 10, 2.5, 70, -3)),
            "ball", map("world", "world", "shape", "ellipsoid", "bounds", List.of(0, 64, 0, 4, 2, 4)), "sentence", "a,b,,c",
            "egg", map("world", "world", "shape", "ellipsoid", "bounds", List.of(10, 66, -10, 3, 2, 1)),
            "crowd", IntStream.range(0, BehaviorExpression.MAX_PLAYERS + 1).mapToObj((int at) -> STEVE.substring(0, 33) + (100 + at)).toList(), "full", entries(BehaviorValues.MAX_ITEMS), "nearly", entries(BehaviorValues.MAX_ITEMS - 1));
    private static final Map<String, Object> WORLD = map(
            "player", STEVE, "npc", GUIDE, "now", 1767268800000L,
            "players", map(STEVE, map("name", "Steve", "health", 18.5, "level", 3, "op", false, "world", "world", "location", "1.50,64.00,2.00,world"),
                    STEVEN, map("name", "Steven", "location", "4,64,6,minecraft:overworld"), ALEX, map("name", "Alex", "location", "1,64,2,world_nether"),
                    NOWHERE, map("name", "Nowhere")),
            "npcs", map(GUIDE, map("name", "Guide", "spawned", true, "location", "0.00,64.00,0.00,world", "behaviors", List.of("town:greet"))),
            "server", map("online_players", 4, "players", List.of(NOWHERE, STEVEN, ALEX, STEVE), "tick", 1200),
            "worlds", map("minecraft:overworld", "world", "overworld", "world", "minecraft:the_nether", "world_nether"),
            "flags", map("player/visits", 3, "npc/mood", "happy", "global/list", List.of(1, 2)), "quests", map("player/bread", 2),
            "playerFlags", map(ALEX + "/visits", 9), "npcFlags", map(GUIDE + "/seen", true),
            "expiries", map("player/visits", 1767268860000L), "playerExpiries", map(ALEX + "/visits", 5000));
    private static final Map<String, Object> TIED = tied(List.of(STEVE, STEVEN, ALEX, NOWHERE)), TIED_BACK = tied(List.of(NOWHERE, ALEX, STEVEN, STEVE));
    private static final Map<String, Object> CONTEXT = map("message", "hi there", "args", List.of("a", "b"), "first", true, "slots", map("one", 1));

    public static PreviewCases expressions() {
        PreviewCases cases = new PreviewCases();
        for (String source : BehaviorExpressionSources.PLAIN) expression(cases, source, null);
        for (String source : BehaviorExpressionSources.FACTS) expression(cases, source, WORLD);
        for (String source : BehaviorExpressionSources.LIMITS) expression(cases, source, null);
        for (String name : List.of("be", "er", "a", "BERT", "erb", "e")) {
            add(cases, "player_named('" + name + "') among names of one length", map("expression", "player_named('" + name + "')"), TIED, new ListedRandom());
            add(cases, "player_named('" + name + "') the other way round", map("expression", "player_named('" + name + "')"), TIED_BACK, new ListedRandom());
        }
        BehaviorExpressionSources.RANDOM.forEach((String source, Double[] draws) -> drawn(cases, source, draws));
        for (String source : BehaviorExpressionSources.TEMPLATES) template(cases, source);
        for (String source : BehaviorExpressionSources.WORK) work(cases, source);
        for (Type type : Type.values()) for (Map.Entry<String, Object> value : BehaviorExpressionSources.VALUES.entrySet()) convert(cases, value.getKey(), value.getValue(), type);
        return cases;
    }

    /** A server whose players have names of one length. */
    private static Map<String, Object> tied(List<String> players) {
        return map("players", map(STEVE, map("name", "Bert"), STEVEN, map("name", "Anja"), ALEX, map("name", "Berd"), NOWHERE, map("name", "erbe")), "server", map("players", players));
    }

    private static Map<String, Object> entries(int count) {
        Map<String, Object> entries = new LinkedHashMap<>();
        for (int at = 0; at < count; at++) entries.put("k" + at, at);
        return entries;
    }

    private static void expression(PreviewCases cases, String source, Map<String, Object> world) { add(cases, world == null ? source : source + " on a server", map("expression", source), world, new ListedRandom()); }
    private static void drawn(PreviewCases cases, String source, Double[] draws) { add(cases, source + " drawing " + List.of(draws), map("expression", source, "draws", List.of(draws)), null, new ListedRandom(draws)); }
    private static void template(PreviewCases cases, String source) { add(cases, "template: " + source, map("template", source), source.contains("player.") ? WORLD : null, new ListedRandom()); }

    private static void add(PreviewCases cases, String name, Map<String, Object> in, Map<String, Object> world, RandomGenerator random) {
        Object out = result(in, world, random);
        cases.add(name.length() > 200 ? name.substring(0, 40) + "... " + name.length() + " characters" : name, in, out);
    }

    /** Adds to {@code in} what the source reads, and answers with what it gives. */
    private static Map<String, Object> result(Map<String, Object> in, Map<String, Object> world, RandomGenerator random) {
        String source = String.valueOf(in.getOrDefault("expression", in.get("template")));
        Map<String, Object> variables = new LinkedHashMap<>();
        VARIABLES.forEach((String variable, Object value) -> { if (source.matches("(?s).*\\b" + variable + "\\b.*")) variables.put(variable, value); });
        if (!variables.isEmpty()) in.put("variables", variables);
        if (source.contains("context.")) in.put("context", CONTEXT);
        if (world != null) in.put("world", world);
        Facts facts = new Facts(variables, world == null ? Map.of() : world, source.contains("context.") ? CONTEXT : Map.of(), random);
        Map<String, Object> out;
        try {
            if (in.containsKey("template")) {
                BehaviorTemplate template = BehaviorTemplate.compile(source, variables.keySet(), "$");
                try { out = map("text", template.evaluate(facts)); } catch (BehaviorExpression.Failed failed) { out = map("fails", "evaluate"); }
            } else {
                BehaviorExpression expression = BehaviorExpression.compile(source, variables.keySet(), "$");
                try {
                    Object value = expression.evaluate(facts);
                    out = map("value", value instanceof Double number && !Double.isFinite(number) ? GuiExpression.text(number) : value, "text", GuiExpression.text(value));
                } catch (BehaviorExpression.Failed failed) { out = map("fails", "evaluate"); }
            }
        } catch (BehaviorExpression.Invalid refused) { out = map("fails", "parse"); }
        return out;
    }

    /** The most work one expression may do beside {@code source}, and one step more. */
    private static void work(PreviewCases cases, String source) {
        int least = 0, most = 400;
        while (least + 1 < most) {
            int middle = (least + most) / 2;
            if (result(map("expression", beside(source, middle)), WORLD, new ListedRandom()).containsKey("fails")) most = middle; else least = middle;
        }
        add(cases, "the most work beside " + source, map("expression", beside(source, least)), WORLD, new ListedRandom());
        add(cases, "too much work beside " + source, map("expression", beside(source, most)), WORLD, new ListedRandom());
    }
    private static String beside(String source, int steps) { return "len([" + source + ", " + "range(1, 256), ".repeat(15) + "count,".repeat(steps) + " 0])"; }

    private static void convert(PreviewCases cases, String name, Object value, Type type) {
        Object out;
        try {
            Value converted = BehaviorValues.coerce(value, type);
            out = map("type", converted.type(), "value", BehaviorValues.json(converted));
        } catch (IllegalArgumentException refused) { out = map("fails", "convert"); }
        cases.add(name + " as " + BehaviorValues.name(type), map("convert", value, "type", type), out);
    }

    /** What a case says the server knows. */
    private record Facts(Map<String, Object> variables, Map<String, Object> world, Map<String, Object> context, RandomGenerator random) implements BehaviorExpression.Environment, BehaviorFacts {
        @SuppressWarnings("unchecked")
        private Map<String, Object> part(String name) { return (Map<String, Object>) world.getOrDefault(name, Map.of()); }
        private static Value value(Object plain) { return BehaviorValues.read(PreviewCases.json(plain)); }
        private Optional<Value> stored(String part, String key) { return Optional.ofNullable(part(part).get(key)).map(Facts::value); }
        private OptionalLong time(String part, String key) { return part(part).get(key) instanceof Number at ? OptionalLong.of(at.longValue()) : OptionalLong.empty(); }

        @Override public Value variable(String name) { return variables.containsKey(name) ? value(variables.get(name)) : null; }
        @Override public BehaviorFacts facts() { return this; }
        @Override public Optional<UUID> player() { return Optional.ofNullable((String) world.get("player")).map(UUID::fromString); }
        @Override public UUID npc() { return UUID.fromString(GUIDE); }
        @Override public Optional<Value> flag(String scope, String name) { return stored("flags", scope + "/" + name); }
        @Override public long quest(String scope, String name) { return part("quests").get(scope + "/" + name) instanceof Number stage ? stage.longValue() : 0; }
        @Override public Optional<Value> playerFlag(UUID player, String name) { return stored("playerFlags", player + "/" + name); }
        @Override public Optional<Value> npcFlag(UUID npc, String name) { return stored("npcFlags", npc + "/" + name); }
        @Override public OptionalLong flagExpiry(String scope, String name) { return time("expiries", scope + "/" + name); }
        @Override public OptionalLong playerFlagExpiry(UUID player, String name) { return time("playerExpiries", player + "/" + name); }
        @Override public long nowMillis() { return ((Number) world.getOrDefault("now", 0L)).longValue(); }

        @SuppressWarnings("unchecked")
        @Override public Optional<Map<String, Object>> player(UUID player) { return Optional.ofNullable((Map<String, Object>) part("players").get(player.toString())); }
        @SuppressWarnings("unchecked")
        @Override public Optional<Map<String, Object>> npc(UUID npc) { return Optional.ofNullable((Map<String, Object>) part("npcs").get(npc.toString())); }
        @Override public Map<String, Object> server() { return part("server"); }
        @Override public List<UUID> npcs() { return part("npcs").keySet().stream().map(UUID::fromString).toList(); }
        @Override public Optional<String> world(String reference) { return Optional.ofNullable((String) part("worlds").get(reference.toLowerCase(java.util.Locale.ROOT))); }
    }
}

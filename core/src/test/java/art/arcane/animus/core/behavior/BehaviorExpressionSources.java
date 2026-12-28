package art.arcane.animus.core.behavior;

import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import static art.arcane.animus.core.editor.PreviewCases.map;

/** The sources of the {@code behavior-expression} preview topic: every behavior function with each way it can end. */
final class BehaviorExpressionSources {
    private BehaviorExpressionSources() {}

    private static final String STEVE = "00000000-0000-4000-8000-000000000001", ALEX = "00000000-0000-4000-8000-000000000003", GUIDE = "00000000-0000-4000-9000-000000000001";

    /** 65430 characters. */
    private static final String LONG = "join(range(1, 256), '" + "x".repeat(254) + "')";

    static final List<String> PLAIN = List.of(
            "count + 1", "count * price", "word + ' ' + count", "done || count == 2", "item.name", "item.stats.dmg * count", "item.stats", "item.missing", "item.name.first", "count.x", "ghost + 1", "item.", "names", "'all ' + item", "",
            "wobble(1)", "1".repeat(4096), "1".repeat(4097), "count = 2", "none == none",
            // get, has, keys, values
            "get(names, 1)", "get(names, 3)", "get(names, -1)", "get(names, 3, 'no')", "get(names, 1.5)", "get(names, 0, 1, 2)", "get(names, 'a')", "get(item, 'name')", "get(item, 'nope')", "get(item, 'nope', 5)", "get(word, 0)", "get(names)", "get(item, 1)", "get(1, 2, 3, 4)",
            "has(item, 'name')", "has(item, 'nope')", "has(names, 'Ann')", "keys(item)", "keys(empty_map)", "keys(names)", "values(item)", "values(1)",
            // put, remove, append, insert
            "put(item, 'name', 'Axe')", "put(item, 'new', [1])", "put(empty_map, '', 1)", "put(empty_map, 5, true)", "put(names, 'a', 1)", "remove(item, 'name')", "remove(item, 'nope')", "remove(names, 0)", "remove(names, 2)", "remove(names, 3)", "remove(names, -1)", "remove(none, 0)", "remove(word, 0)",
            "append(names, 'Di')", "append(none, [1])", "append(word, 1)", "append(range(1, 256), 1)", "insert(names, 0, 'A')", "insert(names, 3, 'Z')", "insert(names, 4, 'Z')", "insert(names, -1, 'Z')", "insert(names, 0.5, 'Z')",
            // index_of, first, last, slice, reverse
            "index_of(names, 'Bo')", "index_of(names, 'bo')", "index_of(numbers, 2)", "index_of(numbers, '2')", "index_of(mixed, true)", "index_of([[1]], [1])", "first(names)", "first(none)", "last(names)", "last(none)", "first(word)",
            "slice(names, 1, 3)", "slice(names, 1, 99)", "slice(names, -5, 1)", "slice(names, 2, 1)", "slice(word, 1, 3)", "slice(12345, 1, 3)", "slice(names, 0, 1.5)", "reverse(names)", "reverse(word)", "reverse(123)", "reverse('a\uD83D\uDE00b')",
            // sort, sum, join, split, range
            "sort(numbers)", "sort(['b', 'B', 'a', '10', '9'])", "sort(mixed)", "sort(none)", "sum(numbers)", "sum(none)", "sum(mixed)", "join(names, ', ')", "join(numbers, '')", "join(none, ',')", "join(names, 0)", "join(word, ',')",
            "split(sentence, ',')", "split(sentence, '')", "split(word, 'x')", "split('a.b.c', '.')", "split('', ',')", "split(1001, 0)", "range(1, 4)", "range(3, 1)", "range(2, 2)", "range(0, 255)", "range(0, 256)", "range(0.5, 2)",
            // trim, replace, starts_with, ends_with
            "trim('  a b ')", "trim(5)", "replace('banana', 'an', 'o')", "replace('banana', '', 'o')", "replace('a.b', '.', '$1')", "replace(1001, 0, 7)", "starts_with(word, 'He')", "starts_with(word, 'he')", "ends_with(word, 'lo')", "ends_with(105, 5)",
            // num, int, truthy, same, text
            "num('5')", "num(' -2.5 ')", "num('.5')", "num('5.')", "num('1e3')", "num('+5')", "num('NaN')", "num('Infinity')", "num('0x10')", "num('')", "num('five')", "num(true)", "int(2.9)", "int(-2.9)", "int('7.5')", "int('x')",
            "truthy(true)", "truthy(0)", "truthy(-1)", "truthy('TRUE')", "truthy('yes')", "truthy(names)", "same(5, '5.0')", "same('Hello', word)", "same('hello', word)", "same('+5', 5)", "same(true, 'TRUE')", "same(names, '[ann, bo, cy]')", "same('', ' ')", "same('1e2', 100)",
            "text(5)", "text(2.5)", "text(names)", "text(item)", "text(1000000000000000)", "type_of(names)", "type_of(item)", "type_of(done)", "type_of(1)", "type_of(word)", "type_of()",
            // Places and areas
            "distance('0,0,0', '3,4,0')", "distance('0,0,0,world', '3,4,0,World')", "distance('0,0,0,world', '3,4,0,nether')", "distance('0,0,0,world', '3,4,0')", "distance(' 1 ,2, 3', '1,2,3')", "distance('a,b,c', '0,0,0')", "distance('0,0', '0,0,0')", "distance('0,0,0,w,x', '0,0,0')",
            "offset('1,2,3', 0.5, 0, -1)", "offset('1,2,3, world ', 0.005, 1.005, '2')", "offset('1,2', 0, 0, 0)", "offset('-0.001,2,3', 0, 0, 0)",
            "within('5,65,5', area)", "within('2.5,60,-3', area)", "within('1.99,60,-3', area)", "within('10.99,70.99,10.99', area)", "within('11,65,5', area)", "within('5,59.99,5', area)", "within('5,65,5,world_nether', area)", "within('5,65,5,WORLD', area)",
            "within('0,66,0', ball)", "within('4,64,0', ball)", "within('3,65,3', ball)", "within('0,64,0', item)", "within('0,64,0', word)", "same_world('world', 'World')", "same_world('world', 'nether')",
            // Durations
            "duration_seconds('10m')", "duration_seconds('30t')", "duration_seconds('d@1d1h')", "duration_seconds('1.5h')", "duration_seconds('1y2w')", "duration_seconds(12)", "duration_seconds('12')", "duration_seconds('10x')", "duration_seconds('10m x')", "duration_seconds('')", "duration_seconds('D@5S')",
            "duration_text(0)", "duration_text(59)", "duration_text(60)", "duration_text(121)", "duration_text(540)", "duration_text(600)", "duration_text(3600)", "duration_text(599)", "duration_text(601)", "duration_text(3661)", "duration_text(90061)", "duration_text(86400)", "duration_text(-5)", "duration_text(1.9)", "duration_text('65')",
            // Without a player, an NPC or a server that knows anything
            "has_player()", "player.name", "npc.name", "player.shoe_size", "player", "npc.name.first", "server.online_players", "context.message", "context.missing", "context", "get(context.args, 1)", "context.args.0", "context.first", "context.slots.one",
            "flag('player', 'visits')", "flag('player', 'visits', 0)", "flag('nobody', 'visits', 0)", "has_flag('npc', 'mood')", "quest('player', 'bread')", "players('x')", "player_info('x')", "player_named('Steve')", "npcs()", "now()", "flag_expiry('player', 'visits')",
            "sort(range(1, 256))", "sum(range(1, 256)) + sum(range(1, 256)) + sort(range(1, 256)) + sort(range(1, 256))", "len(join(range(1, 256), '" + "x".repeat(300) + "'))", "number('+5')", "bar(1, 2, 4, '#', '-')", "readable('IRON_ORE')");

    /** Sizes at the edge of what an expression may give, and one over it. */
    static final List<String> LIMITS = List.of("len(append(range(1, 255), 1))", "len(append(range(1, 256), 1))", "len(insert(range(1, 255), 0, 1))", "len(insert(range(1, 256), 256, 1))", "len(put(nearly, 'new', 1))", "len(put(full, 'new', 1))", "len(put(full, 'k7', 1))",
            "len(put(empty_map, '" + "k".repeat(256) + "', 1))", "len(put(empty_map, '" + "k".repeat(257) + "', 1))", "len(players(crowd))", "last(players(crowd))", "players(remove(crowd, 0)) == remove(crowd, 0)",
            "len(" + LONG + " + '" + "y".repeat(106) + "')", "len(" + LONG + " + '" + "y".repeat(107) + "')", "len(" + LONG + ")", "len(replace(" + LONG + ", '256', '" + "y".repeat(109) + "'))", "len(replace(" + LONG + ", '256', '" + "y".repeat(110) + "'))",
            "within('12.9,66,-10', egg)", "within('13.1,66,-10', egg)", "within('10,66,-9.1', egg)", "within('10,66,-8.9', egg)", "within('10,67.9,-10', egg)", "within('10,63.9,-10', egg)", "within('12,67,-9.5', egg)", "within('11.5,67,-9.5', egg)");

    static final List<String> FACTS = List.of(
            "player.name + ' has ' + player.health", "player.level + 1", "player.op", "player.food", "npc.name", "npc.behaviors", "npc.name.first", "player.location.x", "server.players.first", "npc.health", "server.online_players", "server.max_players", "server.tick", "has_player()", "now()",
            "flag('player', 'visits') + 1", "flag('npc', 'mood')", "flag('global', 'list')", "flag('player', 'nothing')", "flag('player', 'nothing', 'none')", "flag('player', 'visits', 0, 0)", "player_flag('" + ALEX + "', 'visits', 0, 0)", "npc_flag('" + GUIDE + "', 'seen', 0, 0)", "slice(names, 0)", "has_flag('player', 'visits')", "has_flag('relationship', 'visits')", "quest('player', 'bread')", "quest('npc', 'bread')", "quest('town', 'bread')",
            "flag_expiry('player', 'visits')", "flag_expiry('npc', 'mood')", "player_flag('" + ALEX + "', 'visits')", "player_flag('" + STEVE + "', 'visits')", "player_flag('p@" + ALEX.toUpperCase(java.util.Locale.ROOT) + "', 'visits', 1)", "player_flag('Alex', 'visits', 1)",
            "player_has_flag('" + ALEX + "', 'visits')", "player_has_flag('Alex', 'visits')", "player_flag_expiry('" + ALEX + "', 'visits')", "player_flag_expiry('Alex', 'visits')",
            "npc_flag('" + GUIDE + "', 'seen')", "npc_flag('n@" + GUIDE + "', 'seen', false)", "npc_flag('" + GUIDE + "', 'nope')", "npc_flag('Guide', 'seen', 7)", "npc_has_flag('" + GUIDE + "', 'seen')", "npc_has_flag('" + STEVE + "', 'seen')",
            "players('" + STEVE + "')", "players(['p@" + STEVE + "', ' " + STEVE + " ', 'nobody', '" + ALEX + "'])", "players(5)", "players(server.players)", "player_info('" + ALEX + "')", "player_info('p@" + STEVE + "')", "player_info('nobody')", "get(player_info('" + STEVE + "'), 'level')",
            "npcs()", "npc_info('" + GUIDE + "')", "npc_info('n@" + GUIDE + "')", "npc_info('" + STEVE + "')",
            "player_named('steve')", "player_named('Ste')", "player_named('teve')", "player_named('e')", "player_named(' ALEX ')", "player_named('zed')", "player_named('')",
            "players_near(player.location, 1)", "players_near(player.location, 10)", "players_near('1,64,2', 10)", "players_near('1,64,2,minecraft:the_nether', 10)", "players_near('1.5,64,2,overworld', 0)", "players_near('x', 10)", "players_near(player.location, 'far')",
            "same_world('minecraft:overworld', 'WORLD')", "same_world(player.location, 'world')", "within('5,65,5,minecraft:overworld', area)", "within('5,65,5,minecraft:the_nether', area)", "distance(player.location, npc.location)");

    /** Functions that cost work by the size of what they are given. */
    static final List<String> WORK = List.of("1", "item.stats.dmg", "context.args", "player.name", "keys(item)", "values(item)", "put(item, 'new', 1)", "put(item, 'name', 1)", "remove(names, 0)", "remove(item, 'name')", "append(names, 1)", "insert(names, 0, 1)",
            "index_of(names, 'Ann')", "slice(names, 0, 2)", "slice(word, 0, 2)", "first(names)", "get(names, 0)", "reverse(names)", "reverse('" + "ab".repeat(100) + "')", "sort(names)", "sort(range(1, 9))", "sum(numbers)", "join(names, ',')", "split(sentence, ',')",
            "range(3, 1)", "npcs()", "npc_info('" + GUIDE + "')", "players(server.players)", "players('" + STEVE + "')", "player_info('" + STEVE + "')", "player_named('e')", "players_near(player.location, 10)", "players_near('1,64,2,minecraft:the_nether', 10)", "flag('player', 'visits')",
            "quest('player', 'bread')", "replace(word, 'l', 'x')", "within('5,65,5', area)", "duration_text(5)", "has(item, 'name')", "same(names, item)");

    static final Map<String, Double[]> RANDOM = random();
    private static Map<String, Double[]> random() {
        Map<String, Double[]> cases = new LinkedHashMap<>();
        cases.put("random(1, 6)", new Double[] {0.0});
        cases.put("random(1, 6) ", new Double[] {0.999});
        cases.put("random(-3, 3)", new Double[] {0.5});
        cases.put("random(4, 4)", new Double[] {});
        cases.put("random(5, 4)", new Double[] {});
        cases.put("random(0.5, 4)", new Double[] {});
        cases.put("random(0, 5000000000)", new Double[] {0.75});
        cases.put("random_decimal()", new Double[] {0.25});
        cases.put("random_decimal(1)", new Double[] {});
        cases.put("chance(30)", new Double[] {0.29});
        cases.put("chance('30')", new Double[] {0.3});
        cases.put("chance(100)", new Double[] {0.999});
        cases.put("chance(0)", new Double[] {0.0});
        cases.put("chance('x')", new Double[] {});
        cases.put("pick(names)", new Double[] {0.67});
        cases.put("pick(none)", new Double[] {});
        cases.put("pick(word)", new Double[] {});
        cases.put("pick(names) + random(1, 2)", new Double[] {0.0, 0.5});
        return cases;
    }

    static final List<String> TEMPLATES = List.of("", "plain", "Hello {{ word }}!", "{{ count }} of {{ price }}", "{{ '}}' }}", "{{ '{{' }}", "{{ \"it's }}\" }} ok", "{{ 'a\\'}}' }}", "{{ word", "{{ }}", "{{ ghost }}", "{{ names }}", "}} {{ 1 }}", "{{ 1 / 0 }}", "Hi {{ player.name }}", "{ {{ 1 }} }",
            "{{ " + LONG + " }}{{ '" + "y".repeat(106) + "' }}", "{{ " + LONG + " }}{{ '" + "y".repeat(107) + "' }}", "{{ " + LONG + " }}" + "y".repeat(106), "{{ " + LONG + " }}" + "y".repeat(107), "y".repeat(107) + "{{ " + LONG + " }}", "y".repeat(4096), "y".repeat(4097));

    /** Expression results a step writes into a variable. */
    static final Map<String, Object> VALUES = map("true", true, "a whole number", 5.0, "a decimal", 2.5, "a huge number", 1e16, "2^53", 9007199254740992.0, "a text", "Hello", "a number in text", "5", "a list", List.of(1.0, "a", List.of(2.5)), "an empty list", List.of(),
            "a map", map("a", 1.0, "b", map("c", 1.5)), "a map with an empty key", map("", 1.0), "a list of 256", Collections.nCopies(256, 1.0), "a list of 257", Collections.nCopies(257, 1.0),
            "eight lists deep", nested(8), "nine lists deep", nested(9), "4096 characters", "x".repeat(4096), "4097 characters", "x".repeat(4097), "2049 two byte characters", "\u00e4".repeat(2049), "a list of 5000 bytes", List.of("x".repeat(2500), "y".repeat(2500)));
    private static Object nested(int depth) { Object value = 1.0; for (int level = 0; level < depth; level++) value = List.of(value); return value; }
}

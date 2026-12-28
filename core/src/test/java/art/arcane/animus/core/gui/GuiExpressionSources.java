package art.arcane.animus.core.gui;

import java.util.ArrayList;
import java.util.List;

/** The expressions and texts of the {@code gui-expression} preview topic: every operator, function and refusal once. */
final class GuiExpressionSources {
    private GuiExpressionSources() {}

    private static List<String> expressions() {
        List<String> all = new ArrayList<>(List.of(
                // Numbers, texts, colours and lists
                "42", "1.5", ".5", "1.", "1.2.3", "1e3", "007", "'a'", "\"b\"", "'it\\'s'", "'two\\nlines'", "'\\x'", "'back\\\\slash'", "'open", "'end\\",
                "#F00", "#FF8800", "#80ff8800", "#00000001", "#FFFF", "#", "true", "false", "[1, 'a', true]", "[]", "[1, ]", "[1", "[[1, 2], [3]]",
                "", "   ", "\t 1 \n", "1 2", "$", "a.b", "(1", "(1 + 2", "1)", "()", ",", "1 +",
                // How numbers read
                "999999999999999", "1000000000000000", "0.1 + 0.2", "1 / 3", "-0", "0 * -1", "0.0001", "0.001", "12345678.5", "9999999.5", "pow(10, 22)", "pow(2, 60) + 0.5", "-1.5",
                // Operators
                "2 + 3 * 4", "(2 + 3) * 4", "10 - 3 - 2", "7 / 2", "-7 % 3", "7 % -3", "5.5 % 2", "1 / 0", "1 % 0", "-(-2)", "--2", "- 2", "!true", "!!true", "! false", "!1", "-'a'",
                "1 < 2", "2 <= 2", "3 > 4", "4 >= 5", "1 < 'a'", "'a' < 'b'", "1 == 1", "1 != 1", "'a' == 'a'", "'a' == 'A'", "true == true", "true != false", "1 == '1'", "[1] == [1]",
                "true && false", "true && true", "false && 1", "true && 1", "true || 1", "false || true", "false || 1", "1 && true", "1 < 2 && 2 < 3 || false", "1 + 1 == 2", "1 = 1", "1 & 1", "1 | 1",
                "true ? 1 : 2", "false ? 1 : 2", "true ? false ? 1 : 2 : 3", "false ? 1 : false ? 2 : 3", "1 ? 2 : 3", "true ? 1", "true ? 1 : 1 / 0", "2 > 1 ? 'yes' : 'no'",
                "'a' + 1", "1 + 'a'", "'a' + 1.5", "'a' + true", "'a' + [1, 'b', [true]]", "true + 1", "'a' - 1", "[1] + [2]", "[1] + 'a'", "'' + 1000000000000000",
                // Names
                "viewer.name", "viewer.level + 1", "viewer.health", "viewer.sneaking", "viewer.sneaking && viewer.level >= 5", "viewer.missing", "viewer.", "viewer..name", "viewer.name.first",
                "entry", "entry.item", "'got ' + entry.item", "entry.count * 2", "viewer.tags", "'tags ' + viewer.tags", "viewer.tags == viewer.tags", "wobble", "wobble.x + 1", "_x", "true.x",
                "viewer.name + ' (' + viewer.level + ')'", "Viewer.name",
                // Calls
                "wiggle(1)", "clamp(1, 2", "clamp", "min(1, 2,)", "floor()", "min (1, 2)", "a.min(1, 2)", "min(1, 2, 3)", "min(1)",
                "clamp(5, 0, 10)", "clamp(-1, 0, 10)", "clamp(11, 0, 10)", "clamp(5, 10, 0)", "clamp(20, 10, 0)", "clamp('a', 0, 1)",
                "lerp(0, 10, 0.25)", "lerp(0, 10, 1.5)", "lerp(5, 1, 0.5)", "min(3, 2)", "max(3, 2)", "min('a', 1)", "floor(-1.5)", "ceil(-1.5)", "ceil(-0.5)", "floor(2.9)",
                "round(2.5)", "round(-2.5)", "round(0.49999999999999994)", "round(-0.2)", "abs(-3)", "abs(2)",
                "mod(-1, 3)", "mod(5.5, -2)", "mod(1, 0)", "pow(2, 10)", "pow(0, -1)", "pow(-8, 1 / 3)", "pow(4, 0.5)",
                "smoothstep(0, 10, 5)", "smoothstep(0, 10, 2)", "smoothstep(0, 10, -1)", "smoothstep(0, 10, 11)", "smoothstep(1, 1, 0)", "smoothstep(10, 0, 2)", "sin(1)", "cos(1)", "sin(-20.5)",
                // Colours
                "rgb(255, 128, 0)", "rgb(12.7, 300, -5)", "rgb(254.5, 0.5, 0.49)", "argb(128, 1.9, 2, 3)", "argb(-1, 0, 0, 999)", "alpha(#FF8800, 127.9)", "alpha(#80FF8800, 300)", "alpha(-1, 0)",
                "mix(#000, #FFF, 0.5)", "mix(#00000000, #FFFFFFFF, 2)", "mix(#00000000, #FFFFFFFF, -1)", "mix(#102030, #405060, 0.3)", "mix(#804020, #000000, 0.5)", "mix(1.9, 3.9, 0.5)",
                "hex(#F00)", "hex(255)", "hex(-1)", "hex(1.9)", "hex(#80123456)", "hex('a')",
                // Lists
                "palette([1, 2, 3], 4)", "palette([1, 2], -1)", "palette(['a'], 0)", "palette([], 0)", "palette(3, 0)", "palette([1, 2, 3], 3000000000)", "palette([#F00, #0F0], 1.9)",
                "select(['a', 'b'], 1.9)", "select(['a', 'b', 'c'], -0.5)", "select(['a', 'b', 'c'], -3000000000)", "select([['a', 1], 'b'], 0)", "select([], 1)", "select('a', 1)", "select(['a'], 'b')",
                "select(viewer.tags, 1)",
                // Numbers in texts
                "number('&a1,234 coins')", "number('-12.5')", "number('+5')", "number('.5')", "number('3.')", "number('x')", "number('')", "number(7)", "number(7.25)", "number(true)", "number([4, 5])",
                "number(100000000000000000000)", "number('<red>3</red>')", "number('[FF0000]7')", "number('&#1234567')", "number('a-b-3')", "number('1.2.3')",
                "'12 coins'", "'true'", "'FALSE'", "'yes'",
                // Bars and texts
                "bar(5, 10, 4, '#', '-')", "bar(-1, 10, 4, '#', '-')", "bar(11, 10, 4, '#', '-')", "bar(5, 0, 4, '#', '-')", "bar(5, -1, 4, '#', '-')", "bar(1, 2, 0, '#', '-')", "bar(1, 2, -3, '#', '-')",
                "bar(1, 2, 3.9, '#', '-')", "bar(1, 2, 4, 1, 0)", "bar(1, 2, 4, 'ab', '')", "bar(1, 2, 65, '#', '-')", "len(bar(1, 2, 300, '#', '-'))", "bar(1, 2, '4', '#', '-')", "bar(1, 2, 3, '#')",
                "str(1.5)", "str(true)", "str([1, 'a'])", "str('a')", "str(entry.item)",
                "fixed(1.5, 2)", "fixed(1.005, 2)", "fixed(2.5, 0)", "fixed(3.5, 0)", "fixed(-0.04, 1)", "fixed(1, 21)", "fixed(1, 0.5)", "fixed(1, -1)", "fixed(123456789.987, 1)", "fixed(0.1, 20)", "fixed(pow(10, 22), 1)", "fixed('a', 1)",
                "plain('&aHi &lyou')", "plain('<red>Hi</red> [FF0000]x')", "plain('&#12ab34Hi')", "plain('&x&1&2&3&4&5&6Hi')", "plain(5)", "plain('a & b')", "plain('&zx')", "plain('<gradient:red:blue>Hey</gradient>!')",
                "plain('<unknown>x')", "plain('\\\\u2764')", "plain('§aHi')",
                "readable('IRON_ORE')", "readable('minecraft:iron_ore')", "readable('dark-oak-log')", "readable('heart_of_the_sea')", "readable(5)", "readable('__a__b')", "readable('')", "readable('two words')",
                "align('ab', 5, 'left')", "align('ab', 5, 'right')", "align('ab', 5, 'center')", "align('ab', 5, 'middle')", "align('ab', 5, 'CENTER')", "align('ab', 5, 'nowhere')", "align('abcdef', 3, 'right')",
                "align('&aab', 4, 'right')", "align('<red>ab', 4, 'right')", "align('[FF0000]ab', 4, 'right')", "align(12, 5, 'right')", "align('ab', 5.9, 'left')", "align('a', -3, 'left')", "align('a', 0, 'left')", "align('\uD83D\uDE00', 4, 'right')", "align('ab', 5, 1)",
                "len('abc')", "len('')", "len([1, 2])", "len(12)", "len(true)", "len('\uD83D\uDE00')", "len(1, 2)",
                "contains('abc', 'b')", "contains('abc', 'B')", "contains([1, 'a'], 'a')", "contains([1, 2], 1)", "contains([1, 2], '1')", "contains(123, 2)", "contains('is true', true)", "contains([[1]], [1])", "contains(viewer.tags, 'guest')",
                "lower('ABC')", "upper('abc')", "lower(true)", "upper(5)"));
        all.addAll(ANIMATIONS);
        all.add("(".repeat(255) + "1" + ")".repeat(255));
        all.add("(".repeat(256) + "1" + ")".repeat(256));
        all.add("-".repeat(255) + "1");
        all.add("-".repeat(256) + "1");
        all.add("'" + "a".repeat(510) + "'");
        all.add("'" + "a".repeat(511) + "'");
        return List.copyOf(all);
    }

    private static final List<String> ANIMATIONS = List.of(
            "marquee('Hello', 3, 0)", "marquee('Hello', 3, 4)", "marquee('Hello', 3, 7)", "marquee('Hello', 3, 8.9)", "marquee('Hello', 3, -1)", "marquee('Hello', 3, 100000000000000000000)", "marquee('', 3, 1)",
            "marquee('Hello', 0, 1)", "marquee('Hello', 65, 1)", "marquee('Hello', 2.5, 1)", "marquee('&aHello', 3, 0)", "marquee(5, 3, 0)", "marquee('a\\nb', 3, 0)", "marquee('Hello', 3)", "marquee('%x%', 3, 0)", "marquee('e\u0301', 3, 0)",
            "timeline([['a', 1], ['b', 2]], 0)", "timeline([['a', 1], ['b', 2]], 1)", "timeline([['a', 1], ['b', 2]], 2.9)", "timeline([['a', 1], ['b', 2]], 3)", "timeline([['a', 1], ['b', 2]], -0.5)",
            "timeline([['a', 0]], 0)", "timeline([], 0)", "timeline('a', 0)", "timeline([['a', 3601]], 0)", "timeline([['a']], 0)", "timeline([['a', '1']], 0)", "timeline([['&aa', 1]], 0)",
            "typewriter('abc', 0, 2)", "typewriter('abc', 2, 2)", "typewriter('abc', 4, 2)", "typewriter('abc', 5, 2)", "typewriter('abc', 7, 2)", "typewriter('abc', 8, 2)", "typewriter('', 1, 2)", "typewriter('abc', 0, 1201)", "typewriter('abc', 0, -1)",
            "flash('&aon', '&coff', 0)", "flash('&aon', '&coff', 1)", "flash('&aon', '&coff', -1)", "flash('a', 1, 0)",
            "wipe('abc', 1)", "wipe('abc', 3)", "wipe('abc', 4)", "wipe('abc', 6)", "wipe('', 1)",
            "scanner('abc', '&7', '&f', 0)", "scanner('abc', '&7', '&f', 1)", "scanner('abc', '&7', '&f', 2)", "scanner('abc', '&7', '[00FF00]&l', 3)", "scanner('', '&7', '&f', 0)", "scanner('abc', 'x', '&f', 0)", "scanner('abc', '&l', '&f', 0)", "scanner('abc', '&7&l&o', '&f', 0)",
            "scramble('ab c', 0)", "scramble('ab c', 1)", "scramble('ab c', 4)", "scramble('ab c', 5)", "scramble('ab c', 6)", "scramble('', 1)",
            "odometer(0, 100, 0.5, 4)", "odometer(0, 100, 2, 1)", "odometer(0, -50, 0.5, 4)", "odometer(0, 5, 0.5, 1)", "odometer(-5, 0, 0.5, 1)", "odometer(0.5, 1, 0, 1)", "odometer(0, 1, 0, 0)", "odometer(0, 1, 0, 17)", "odometer(0, 10000000000000000, 1, 1)", "odometer(0, 9007199254740991, 1, 1)",
            "wave('abc', ['&a', '&b'], 0)", "wave('abc', ['&a', '&b'], 1)", "wave('', ['&a'], 0)", "wave('abc', [], 0)", "wave('abc', ['x'], 0)", "wave('abc', [1], 0)", "wave('abc', '&a', 0)");

    static final List<String> EXPRESSIONS = expressions();
    static final List<String> TEMPLATES = List.of("", "plain text", "{{ 1 + 1 }}", "Level {{viewer.level}}!", "{{ viewer.name }} and {{ viewer.name }}", "{{ viewer.missing }} is unknown", "{{ 1 / 0 }}", "{{ 1 +", "a }} b", "{{ }}",
            "{{ '}}' }}", "{{ wobble }}", "{ {1} }", "{{{ 1 }}}", "|animation.town/fire|", "a |animation.town/fire| {{ 2 * 3 }}", "|animation.Town|", "|animation.", "|other.x|", "{{ 1000000000000000 }}", "{{ [1, 2] }}");
}

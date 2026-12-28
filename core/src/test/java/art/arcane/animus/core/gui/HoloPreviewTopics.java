package art.arcane.animus.core.gui;

import art.arcane.animus.core.editor.PreviewCases;
import art.arcane.animus.core.presentation.DisplayEntity;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.function.UnaryOperator;

import static art.arcane.animus.core.editor.PreviewCases.map;

/** Preview cases of holograms and holographic menus. */
public final class HoloPreviewTopics {
    private HoloPreviewTopics() {}

    private static final Map<String, Object> NAMES = map("viewer.name", "Alex", "viewer.level", 7.0, "session.tab", "tools", "session.amount", "12",
            "server.warps", List.of("spawn", "mine", "farm", "nether", "end"), "animation.town/fire", "&c~");
    private static final String STYLE = "\"style\":{\"billboard\":\"vertical\",\"shadow\":true,\"seeThrough\":false,\"textAlignment\":\"left\",\"backgroundArgb\":\"#80FF0000\",\"textOpacity\":128,"
            + "\"lineWidth\":120,\"blockLight\":3,\"skyLight\":11,\"viewRange\":2.5,\"shadowRadius\":0.5,\"shadowStrength\":0.75,\"glowColor\":\"#FF00FF10\",\"scaleX\":1.5,\"scaleY\":2,\"scaleZ\":0.5}";
    private static final String ACTIONS = "\"actions\":[{\"type\":\"message\",\"message\":\"Hi\"}]";
    private static final String PAGES = "\"pages\":[{\"id\":\"one\",\"lines\":[\"First\"]},{\"id\":\"staff\",\"lines\":[\"Staff\"],\"show\":\"viewer.level > 10\"},{\"id\":\"two\",\"lines\":[\"Second\",\"Row\"]}]";
    private static final String VARIANTS = "\"lines\":[\"Day\"],\"variants\":[{\"id\":\"b\",\"priority\":5,\"when\":\"viewer.level > 5\",\"presentation\":{\"lines\":[\"B\"],\"style\":{\"scaleY\":3}}},"
            + "{\"id\":\"a\",\"priority\":5,\"when\":\"viewer.level > 6\",\"presentation\":{\"lines\":[\"A\"]}},{\"id\":\"c\",\"priority\":9,\"when\":\"viewer.level > 50\",\"presentation\":{\"lines\":[\"C\"]}},"
            + "{\"id\":\"d\",\"priority\":10,\"when\":\"session.none > 1\",\"presentation\":{\"lines\":[\"D\"]}},{\"id\":\"e\",\"priority\":1,\"when\":\"true\",\"presentation\":{\"style\":{\"scaleY\":4}}}]";

    public static PreviewCases holograms() {
        PreviewCases cases = new PreviewCases();
        hologram(cases, "one row", "\"lines\":[\"&6Shop\"]");
        hologram(cases, "rows of one line, an empty one and none", "\"lines\":[\"Hello {{ viewer.name }}\\nLevel {{ viewer.level }}\",\"\",null,\"[FF8800]Bye\"]");
        hologram(cases, "a hole that fails and an animation", "\"lines\":[\"{{ session.none }} |animation.town/fire| end\"]");
        hologram(cases, "no rows", "\"lines\":[],"+ACTIONS);
        hologram(cases, "a hidden row takes no room", "\"lines\":[\"Top\",{\"text\":\"Staff\\nonly\",\"show\":false},\"End\"]");
        hologram(cases, "a hidden row keeps its room beside an object", "\"lines\":[\"Top\",{\"text\":\"Staff\\nonly\",\"show\":\"viewer.level > 10\"},{\"item\":{\"item\":\"minecraft:diamond\"}},\"End\"]");
        hologram(cases, "only hidden rows", "\"lines\":[{\"text\":\"Staff\",\"show\":false}],"+ACTIONS);
        hologram(cases, "a hidden object keeps its room", "\"lines\":[\"Top\",{\"item\":{\"item\":\"minecraft:diamond\"},\"show\":false},\"End\"]");
        for (double scale : new double[]{0.01, 0.25, 0.26, 0.5, 1, 1.6})
            hologram(cases, "an item of scale " + scale, "\"lines\":[\"Top\",{\"item\":{\"type\":\"item\",\"item\":\"minecraft:diamond\"},\"scale\":" + scale + "}]");
        hologram(cases, "every object", "\"lines\":[{\"head\":\" {{ viewer.name }} \",\"scale\":0.75},{\"block\":\"stone\",\"scale\":0.6},{\"entity\":\"minecraft:fox\",\"scale\":0.8},{\"block\":\"minecraft:oak_log\"},{\"entity\":\"pig\"},{\"head\":\"Notch\"}]");
        hologram(cases, "an item with everything", "\"lines\":[{\"item\":{\"item\":\"{{ viewer.level > 5 ? 'Diamond_Sword' : 'stick' }}\",\"count\":64,\"customModelValue\":12,\"name\":\"&b{{ viewer.name }}\",\"lore\":[\"[FF0000]One\",\"{{ session.none }}\"]}}]");
        hologram(cases, "an item with a wrong name", "\"lines\":[{\"item\":{\"item\":\"{{ 'no such' }}\"}}]");
        hologram(cases, "turned and tilted", "\"yaw\":90,\"pitch\":-30,\"lines\":[\"A\",{\"item\":{\"item\":\"stone\"}},{\"entity\":\"fox\"},{\"block\":\"stone\"}]");
        hologram(cases, "a style of its own", "\"lines\":[\"A\",\"B\",{\"item\":{\"item\":\"stone\"}},{\"head\":\"Notch\"},{\"block\":\"stone\"},{\"entity\":\"fox\"}]," + STYLE);
        hologram(cases, "small rows", "\"lines\":[\"A\",{\"item\":{\"item\":\"stone\"}}],\"style\":{\"scaleY\":0.3,\"textAlignment\":\"right\",\"glowColor\":null,\"blockLight\":null}");
        hologram(cases, "a click box", "\"lines\":[\"A\"]," + ACTIONS);
        hologram(cases, "a click box as high as the text", "\"lines\":[\"A\",\"B\",\"C\"]," + ACTIONS);
        hologram(cases, "a click box of its own size", "\"lines\":[\"A\"],\"hitbox\":{\"width\":3,\"height\":2}," + ACTIONS);
        hologram(cases, "a click box for each row", "\"lines\":[\"A\",\"B\",\"C\"],\"hitbox\":{\"height\":0.2,\"perLine\":true}," + ACTIONS);
        hologram(cases, "a click box is never higher than 64", "\"lines\":[" + "\"A\",".repeat(39) + "\"A\"],\"style\":{\"scaleY\":8}," + ACTIONS);
        hologram(cases, "a far anchor", "\"lines\":[\"A\",{\"block\":\"stone\"}]", new double[]{-120.5, 71.25, 300}, null);
        for (String page : new String[]{null, "one", "two", "staff", "gone"}) hologram(cases, "pages, on " + page, PAGES, new double[3], page);
        hologram(cases, "pages nobody may read", "\"pages\":[{\"id\":\"staff\",\"lines\":[\"Staff\"],\"show\":false}]", new double[3], "x");
        hologram(cases, "the first variant that applies", VARIANTS);
        hologram(cases, "a variant with only a style", VARIANTS.replace("level > 5", "level > 50").replace("level > 6", "level > 50"));
        hologram(cases, "a variant with lines and a style", VARIANTS.replace("level > 6", "level > 50"));
        hologram(cases, "a variant over a page", PAGES + "," + VARIANTS.substring(VARIANTS.indexOf("\"variants\"")), new double[3], "two");
        for (int priority : new int[]{-1, 0, 1}) for (boolean first : new boolean[]{true, false})
            hologram(cases, "two variants, " + (first ? "the first" : "the second") + " with the priority " + priority, "\"lines\":[\"Day\"],\"variants\":[{\"id\":\"a\"," + (first ? "\"priority\":" + priority + "," : "")
                    + "\"when\":\"true\",\"presentation\":{\"lines\":[\"A\"]}},{\"id\":\"b\"," + (first ? "" : "\"priority\":" + priority + ",") + "\"when\":\"true\",\"presentation\":{\"lines\":[\"B\"]}}]");
        for (String page : new String[]{null, "one", "two", "staff"}) for (String target : List.of("next", "prev", "PREVIOUS", "two", "staff", "Next"))
            turn(cases, page, target, PAGES, "");
        turn(cases, "one", "next", "\"pages\":[{\"id\":\"one\",\"lines\":[\"One\"],\"show\":false}]", ", none readable");
        for (String page : List.of("one", "three", "four")) for (String target : List.of("next", "prev")) turn(cases, page, target, PAGES.replace("]}]", "]},{\"id\":\"three\",\"lines\":[\"3\"]},{\"id\":\"four\",\"lines\":[\"4\"]}]"), " of four");
        hits(cases);
        return cases;
    }

    private static void hologram(PreviewCases cases, String name, String body) { hologram(cases, name, body, new double[3], null); }
    private static void hologram(PreviewCases cases, String name, String body, double[] at, String page) {
        JsonObject json = document("\"schemaVersion\":3,\"revision\":1,\"anchor\":{\"world\":\"world\",\"position\":[" + at[0] + "," + at[1] + "," + at[2] + "]}," + body);
        Map<String, Object> names = names(body);
        HologramDocument document = hologram(json);
        HologramRender.Shown shown = HologramRender.shown(document, page, names::get);
        HologramRender.Render render = HologramRender.build(document, shown.lines(), shown.style(), names::get, UnaryOperator.identity(), at[0], at[1], at[2]);
        cases.add(name, map("do", "draw", "document", json, "names", names, "page", page), map("page", shown.page(), "rows", render.rows(), "pieces", pieces(render.entities())));
    }
    private static void turn(PreviewCases cases, String page, String target, String pages, String which) {
        JsonObject json = document("\"schemaVersion\":3,\"revision\":1,\"anchor\":{\"world\":\"world\",\"position\":[0,0,0]}," + pages);
        cases.add("from " + page + " to " + target + which, map("do", "turn", "document", json, "names", names(pages), "page", page, "target", target),
                map("page", HologramRender.turned(hologram(json), page, target, names(pages)::get)));
    }
    private static void hits(PreviewCases cases) {
        HologramRender.Box box = new HologramRender.Box(0, 65, 5, 1.2, 0.35);
        record Look(String name, double[] eye, float yaw, float pitch) {}
        for (Look look : List.of(new Look("straight at it", new double[]{0, 65.2, 0}, 0, 0), new Look("just beside it", new double[]{0.9, 65.2, 0}, 0, 0), new Look("past the slack", new double[]{1, 65.2, 0}, 0, 0),
                new Look("over it", new double[]{0, 65.71, 0}, 0, 0), new Look("the other way", new double[]{0, 65.2, 0}, 180, 0), new Look("too far", new double[]{0, 65.2, -4}, 0, 0),
                new Look("from above", new double[]{0, 68, 5}, 0, 90), new Look("from inside", new double[]{0, 65.2, 5}, 45, 20), new Look("aslant", new double[]{-3, 66.6, 2}, -45, 16), new Look("aslant and past", new double[]{-3, 66.6, 2}, -20, 16)))
            cases.add("look: " + look.name(), map("do", "hit", "box", map("at", new double[]{box.x(), box.y(), box.z()}, "width", box.width(), "height", box.height()), "eye", look.eye(), "yaw", look.yaw(), "pitch", look.pitch()),
                    map("hit", box.hit(look.eye(), HoloService.look(look.yaw(), look.pitch()), HoloService.HOLOGRAM_REACH, HoloService.CLICK_SLACK)));
    }

    public static PreviewCases menus() {
        PreviewCases cases = new PreviewCases();
        String text = button("shop", "0,0,0", "{\"type\":\"text\",\"text\":\"&aShop\"}", "");
        menu(cases, "a text button", text);
        menu(cases, "in front of a viewer who looks west", text, new Stand(10.5, 64, -3.25, 90, "[0,1.5,3]"), List.of());
        menu(cases, "beside, above and before a turned viewer", button("shop", "-1,0.5,0.25", "{\"type\":\"text\",\"text\":\"Shop\"}", ""), new Stand(0, 0, 0, 30, "[0.5,1.25,2]"), List.of());
        menu(cases, "a text of three rows with a style", button("a", "0,0,0", "{\"type\":\"text\",\"text\":\"&lWide row\\nTwo\\n\"," + STYLE + "}", ""));
        menu(cases, "a text that is empty", button("a", "0,0,0", "{\"type\":\"text\",\"text\":\"\"}", ""));
        menu(cases, "a text with a failing hole and an animation", button("a", "0,0,0", "{\"type\":\"text\",\"text\":\"{{ session.none }}|animation.town/fire|\"}", ""));
        menu(cases, "an item", button("a", "0,0,0", "{\"type\":\"item\",\"item\":\"minecraft:diamond\"}", ""));
        menu(cases, "a stack with its count", button("a", "0,0,0", "{\"type\":\"item\",\"item\":\"diamond\",\"count\":5,\"name\":\"&bGem\"}", ""));
        menu(cases, "a stack with a count of its own", button("a", "0,0,0", "{\"type\":\"item\",\"item\":\"diamond\",\"count\":5,\"countFormat\":\"&ex{count}\",\"style\":{\"scaleX\":2,\"scaleY\":0.5}}", ""));
        menu(cases, "a head", button("a", "0,0,0", "{\"type\":\"playerHead\",\"player\":\"{{ viewer.name }}\"}", ""));
        menu(cases, "the head of somebody", button("a", "0,0,0", "{\"type\":\"playerHead\",\"player\":\"Notch\",\"name\":\"Boss\"}", ""));
        menu(cases, "a block", button("a", "0,0,0", "{\"type\":\"block\",\"block\":\"stone\",\"style\":{\"scaleX\":2}}", ""));
        menu(cases, "an entity", button("a", "0,0,0", "{\"type\":\"entity\",\"entity\":\"fox\",\"width\":0.6,\"height\":0.7}", ""));
        menu(cases, "an entity without a size", button("a", "0,0,0", "{\"type\":\"entity\",\"entity\":\"fox\"}", ""));
        menu(cases, "decorations take no click", "{\"id\":\"a\",\"offset\":[0,1,0],\"data\":{\"type\":\"decoration\",\"icon\":{\"type\":\"text\",\"text\":\"Title\"}}},"
                + "{\"id\":\"b\",\"offset\":[0,0,0],\"data\":{\"type\":\"decoration\",\"icon\":{\"type\":\"item\",\"item\":\"stone\"}}}");
        menu(cases, "hidden components", text.replace("\"offset\"", "\"show\":\"viewer.level > 10\",\"offset\"") + "," + button("b", "1,0,0", "{\"type\":\"text\",\"text\":\"B\"}", ""));
        for (String box : List.of("{\"width\":2}", "{\"height\":1.5}", "{\"width\":0.02,\"height\":0.01,\"offset\":[0.5,0.25,-0.1]}", "{\"width\":2,\"height\":1,\"offset\":[1,0,0],\"anchor\":\"menu\"}", "{}"))
            menu(cases, "a click box " + box, button("a", "0,1,0", "{\"type\":\"text\",\"text\":\"Shop\"}", ",\"hitbox\":" + box));
        menu(cases, "the largest click box, grown", button("a", "0,1,0", "{\"type\":\"text\",\"text\":\"Shop\"}", ",\"hitbox\":{\"width\":64,\"height\":64}").replace("\"offset\":[0,1,0],", "\"offset\":[0,1,0],\"motion\":{\"scale\":3},"));
        menu(cases, "motion", button("a", "1,0,0", "{\"type\":\"item\",\"item\":\"stone\",\"count\":2}", "").replace("\"offset\"",
                "\"motion\":{\"x\":0.5,\"y\":\"viewer.level / 10\",\"z\":\"session.none\",\"scale\":\"viewer.level / 4\",\"ticks\":\"viewer.level * 20\"},\"offset\"") + ","
                + button("b", "0,0,0", "{\"type\":\"block\",\"block\":\"stone\"}", "").replace("\"offset\"", "\"motion\":{\"scale\":-3},\"offset\"") + ","
                + button("c", "0,0,0", "{\"type\":\"text\",\"text\":\"C\"}", "").replace("\"offset\"", "\"motion\":{\"ticks\":2.5,\"scale\":\"1 / 0\"},\"offset\"") + ","
                + "{\"id\":\"d\",\"offset\":[0,0,0],\"motion\":{\"z\":-0.25,\"ticks\":\"0 - 4\"},\"data\":{\"type\":\"tabs\",\"var\":\"tab\",\"tabs\":[{\"id\":\"one\"}]}}");
        toggles(cases);
        lists(cases);
        menu(cases, "tabs", "{\"id\":\"t\",\"offset\":[0,1,0],\"data\":{\"type\":\"tabs\",\"var\":\"tab\",\"tabs\":[{\"id\":\"all\"},{\"id\":\"tools\",\"label\":\"&eTools {{ viewer.level }}\"},{\"id\":\"food\",\"label\":\"Two\\nrows\"}]}}");
        menu(cases, "tabs closer together", "{\"id\":\"t\",\"offset\":[0,1,0],\"data\":{\"type\":\"tabs\",\"var\":\"tab\",\"spacing\":0.4,\"style\":{\"scaleY\":2,\"scaleX\":3},\"tabs\":[{\"id\":\"all\"},{\"id\":\"b\"}]}}");
        menu(cases, "a slider", "{\"id\":\"s\",\"offset\":[0,1,0],\"data\":{\"type\":\"slider\",\"var\":\"amount\",\"style\":{\"scaleY\":2}}}");
        menu(cases, "a slider with a label", "{\"id\":\"s\",\"offset\":[0,1,0],\"data\":{\"type\":\"slider\",\"var\":\"none\",\"width\":0.5,\"label\":\"Buy {{ session.amount }}\"}}");
        hovering(cases);
        aiming(cases);
        sliding(cases);
        return cases;
    }

    private static void toggles(PreviewCases cases) {
        String toggle = "{\"id\":\"a\",\"offset\":[0,0,0],\"data\":{\"type\":\"toggle\",\"condition\":\"%s\",\"expectedValue\":\"%s\",\"trueActions\":[],\"falseActions\":[],\"trueIcon\":{\"type\":\"text\",\"text\":\"On\"},\"falseIcon\":{\"type\":\"item\",\"item\":\"stone\"}}}";
        menu(cases, "a toggle that is on", toggle.formatted("viewer.level > 5", "true"));
        menu(cases, "a toggle that is off", toggle.formatted("viewer.level > 50", "true"));
        menu(cases, "a toggle that waits for a text", toggle.formatted("session.tab", "TOOLS"));
        menu(cases, "a toggle that waits for another text", toggle.formatted("session.tab", "food"));
        menu(cases, "a toggle that waits for a hole", toggle.formatted("viewer.level", "{{ 3 + 4 }}"));
        menu(cases, "a toggle that fails", toggle.formatted("session.none > 3", "false"));
        menu(cases, "a toggle after a click", toggle.formatted("viewer.level > 5", "true"), Stand.PLAIN, List.of(map("do", "turn", "key", "a", "on", false), map("do", "read")));
    }

    private static void lists(PreviewCases cases) {
        String list = "{\"id\":\"warps\",\"offset\":[0,1,0],\"data\":{\"type\":\"list\",\"var\":\"warp\",\"source\":\"%s\"%s,\"template\":{\"type\":\"button\",\"actions\":[],\"icon\":{\"type\":\"text\",\"text\":\"{{ warp }}\"}}}}";
        menu(cases, "a list", list.formatted("server.warps", ""));
        menu(cases, "a list of more than a page", list.formatted("[1, 2, 3, 4, 5, 6, 7, 8, 9]", ""), Stand.PLAIN, List.of(map("do", "page", "target", "next"), map("do", "read")));
        menu(cases, "a list in two columns", list.formatted("server.warps", ",\"pageSize\":4,\"flow\":{\"columns\":2,\"spacingX\":0.75,\"spacingY\":0.4,\"x\":-1,\"y\":0.5}"));
        for (List<String> pages : List.of(List.of("next"), List.of("next", "next", "next"), List.of("next", "Prev", "prev"), List.of("2"), List.of("9"), List.of("0"), List.of("x"), List.of("9", "previous"))) {
            List<Object> steps = new ArrayList<>();
            for (String page : pages) { steps.add(map("do", "page", "target", page)); steps.add(map("do", "read")); }
            menu(cases, "a list turned " + String.join(", ", pages), list.formatted("server.warps", ",\"pageSize\":2"), Stand.PLAIN, steps);
        }
        menu(cases, "a list turned twice before it is read", list.formatted("server.warps", ",\"pageSize\":2"), Stand.PLAIN, List.of(map("do", "page", "target", "9"), map("do", "page", "target", "prev"), map("do", "read")));
        menu(cases, "a list that is empty", list.formatted("[]", ""));
        menu(cases, "a list that fails", list.formatted("server.none", ""));
        menu(cases, "a list of toggles", "{\"id\":\"l\",\"offset\":[0,1,0],\"data\":{\"type\":\"list\",\"var\":\"entry\",\"source\":\"[1, 2, 3]\",\"flow\":{\"columns\":1},\"template\":{\"type\":\"toggle\",\"condition\":\"entry > 1\",\"expectedValue\":\"true\",\"trueActions\":[],\"falseActions\":[],"
                + "\"trueIcon\":{\"type\":\"text\",\"text\":\"{{ entry * 10 }}\"},\"falseIcon\":{\"type\":\"text\",\"text\":\"off\"}}}}");
    }

    private static void hovering(PreviewCases cases) {
        String front = button("near", "0,0,-0.5", "{\"type\":\"text\",\"text\":\"Near\"}", ",\"highlightModifier\":0.2");
        String back = button("far", "0,0,0", "{\"type\":\"text\",\"text\":\"Far button\"}", ",\"highlightModifier\":0.3,\"hoverDurationTicks\":0");
        String tip = button("tip", "0,1,0", "{\"type\":\"item\",\"item\":\"stone\"}", ",\"tooltip\":{\"delayTicks\":3,\"lines\":[\"&7{{ viewer.name }}\",\"Two\"],\"style\":{\"scaleX\":0.5,\"scaleY\":0.5}}");
        Stand stand = new Stand(0, 0, 0, 0, "[0,1.62,3]");
        for (int ticks : new int[]{1, 2, 4, 9}) menu(cases, "looked at for " + ticks + " ticks", front + "," + back, stand, List.of(look(0, 0, ticks)));
        menu(cases, "looked at, then away", front + "," + back, stand, List.of(look(0, 0, 4), look(0, 60, 2)));
        menu(cases, "from one to the next", front + "," + back, stand, List.of(look(0, 0, 4), look(-14, 0, 1)));
        for (String easing : List.of("linear", "ease_out_cubic", "ease_in_out_cubic", "back_out")) for (int ticks : new int[]{1, 3})
            menu(cases, easing + " after " + ticks, button("a", "0,0,0", "{\"type\":\"text\",\"text\":\"Shop\"}", ",\"highlightModifier\":1,\"hoverDurationTicks\":4,\"hoverEasing\":\"" + easing + "\""), stand, List.of(look(0, 0, ticks)));
        for (int ticks : new int[]{3, 4}) menu(cases, "a tooltip after " + ticks + " ticks", tip, stand, List.of(look(0, -18, ticks)));
        for (int ticks : new int[]{10, 11}) menu(cases, "a tooltip without a delay of its own after " + ticks + " ticks", tip.replace("\"delayTicks\":3,", ""), stand, List.of(look(0, -18, ticks)));
        menu(cases, "a tooltip goes with the look", tip, stand, List.of(look(0, -18, 9), look(90, 0, 1)));
        menu(cases, "a tooltip without lines", tip.replace("\"&7{{ viewer.name }}\",\"Two\"", ""), stand, List.of(look(0, -18, 9)));
        menu(cases, "from behind", front, new Stand(0, 0, 0, 0, "[0,1.62,-3]"), List.of(look(180, 0, 1)));
        menu(cases, "along the menu", front, stand, List.of(look(90, 0, 1)));
        menu(cases, "out of reach", back, new Stand(0, 0, 0, 0, "[0,1.62,16]"), List.of(look(0, 0, 1)));
        menu(cases, "just within reach", back, new Stand(0, 0, 0, 0, "[0,1.62,15.99]"), List.of(look(0, 0, 1)));
        menu(cases, "beside the text", back, stand, List.of(look(14.1, 0, 1)));
        menu(cases, "on the edge of the text", back, stand, List.of(look(13.9, 0, 1)));
        menu(cases, "over the text", back, stand, List.of(look(0, -2.5, 1)));
        menu(cases, "a toggle looked at", "{\"id\":\"a\",\"offset\":[0,0,0],\"data\":{\"type\":\"toggle\",\"condition\":\"true\",\"expectedValue\":\"true\",\"highlightModifier\":0.5,\"hoverDurationTicks\":2,\"trueActions\":[],\"falseActions\":[],\"trueIcon\":{\"type\":\"text\",\"text\":\"On\"},\"falseIcon\":{\"type\":\"text\",\"text\":\"Off\"}}}",
                stand, List.of(look(0, 0, 1)));
        menu(cases, "a tab looked at", "{\"id\":\"a\",\"offset\":[0,0,0],\"data\":{\"type\":\"tabs\",\"var\":\"tab\",\"tabs\":[{\"id\":\"left\"},{\"id\":\"right\"}]}}", stand, List.of(look(9, 0, 1)));
    }
    private static void aiming(PreviewCases cases) {
        String text = "{\"type\":\"text\",\"text\":\"Some words\\nin two rows\"}";
        String four = button("left", "-0.8,0.2,0", text, "") + "," + button("right", "0.9,-0.3,0.4", text, "") + "," + button("front", "0.2,0,-0.8", text, "") + "," + button("top", "0,0.9,0.1", text, "");
        for (double yaw : new double[]{37, 215.5}) for (int across : new int[]{-22, -15, 0, 15, 24}) for (int down : new int[]{-16, -4, 6}) {
            Stand stand = new Stand(10.5, 64, -3.25, yaw, "[0,1.62,3]");
            menu(cases, "turned by " + yaw + ", looking " + across + " aside and " + down + " down", four, stand, List.of(look(yaw + across, down, 2)));
        }
    }

    private static Map<String, Object> look(double yaw, double pitch, int ticks) { return map("do", "look", "yaw", yaw, "pitch", pitch, "ticks", ticks); }

    private static void sliding(PreviewCases cases) {
        MenuDocument.Slider slider = new MenuDocument.Slider("amount", -2, 20, 1.5, 2, GuiTemplate.literal(""), HoloParts.Style.MENU);
        for (GuiModel.Click click : GuiModel.Click.values()) for (String value : new String[]{null, "3", "19.75", "-1.5", "many", "1e1", " 4 "})
            cases.add("slider at " + value + ", " + click.key(), map("do", "slide", "slider", map("var", "amount", "min", slider.min(), "max", slider.max(), "step", slider.step()), "value", value, "click", click.key()),
                    map("value", MenuLayout.slid(slider, Optional.ofNullable(value), click)));
        MenuDocument.Slider unset = (MenuDocument.Slider) MenuDocument.parse("town/menu", document("\"offset\":[0,1.5,3],\"components\":[{\"id\":\"s\",\"offset\":[0,1,0],\"data\":{\"type\":\"slider\",\"var\":\"amount\"}}]"), "").document().orElseThrow().components().getFirst().data();
        for (GuiModel.Click click : List.of(GuiModel.Click.LEFT, GuiModel.Click.RIGHT)) for (String value : new String[]{null, "0", "50", "100"})
            cases.add("slider without limits at " + value + ", " + click.key(), map("do", "slide", "slider", map("var", "amount"), "value", value, "click", click.key()), map("value", MenuLayout.slid(unset, Optional.ofNullable(value), click)));
        MenuDocument.Slider fine = new MenuDocument.Slider("x", 0, 1, 0.1, 2, GuiTemplate.literal(""), HoloParts.Style.MENU);
        for (String value : new String[]{"0.1", "0.2", "0.7"})
            cases.add("fine slider at " + value, map("do", "slide", "slider", map("var", "x", "min", 0, "max", 1, "step", 0.1), "value", value, "click", "left_click"), map("value", MenuLayout.slid(fine, Optional.of(value), GuiModel.Click.LEFT)));
    }

    /** Where the viewer stood when the menu opened, and the offset of the menu. */
    private record Stand(double x, double y, double z, double yaw, String offset) {
        static final Stand PLAIN = new Stand(0, 0, 0, 0, "[0,1.5,3]");
    }
    /** A server tells the plugin where a player's eyes are; so the case says it. */
    private static final double EYES = 1.62;

    private static void menu(PreviewCases cases, String name, String components) { menu(cases, name, components, Stand.PLAIN, List.of()); }
    private static void menu(PreviewCases cases, String name, String components, Stand stand, List<Object> steps) {
        JsonObject json = document("\"offset\":" + stand.offset() + ",\"components\":[" + components + "]");
        MenuDocument.Result parsed = MenuDocument.parse("town/menu", json, "");
        MenuDocument document = parsed.document().orElseThrow(() -> new AssertionError(name + ": " + parsed.problems()));
        Map<String, Object> names = names(components);
        MenuLayout layout = new MenuLayout(document, UnaryOperator.identity());
        layout.anchor(stand.x(), stand.y(), stand.z(), Math.toRadians(stand.yaw()));
        layout.read(names::get);
        Optional<MenuLayout.Placed> aimed = Optional.empty();
        for (Object entry : steps) {
            Map<?, ?> step = (Map<?, ?>) entry;
            switch ((String) step.get("do")) {
                case "read" -> layout.read(names::get);
                case "page" -> layout.page((String) step.get("target"));
                case "turn" -> layout.turn(piece(layout, (String) step.get("key")), (Boolean) step.get("on"));
                default -> {
                    double[] look = HoloService.look(((Double) step.get("yaw")).floatValue(), ((Double) step.get("pitch")).floatValue());
                    for (int tick = 0; tick < (Integer) step.get("ticks"); tick++) {
                        aimed = layout.aim(new double[]{stand.x(), stand.y() + EYES, stand.z()}, look);
                        layout.hover(aimed);
                    }
                }
            }
        }
        cases.add(name, map("do", "draw", "document", json, "names", names, "at", new double[]{stand.x(), stand.y(), stand.z()}, "yaw", stand.yaw(), "eyes", steps.isEmpty() ? null : EYES, "steps", steps.isEmpty() ? null : steps),
                map("aimed", aimed.map(MenuLayout.Placed::key), "page", layout.page(), "origin", layout.origin(), "pieces", pieces(layout.entities())));
    }
    private static MenuLayout.Placed piece(MenuLayout layout, String key) {
        return layout.planes().stream().map(MenuLayout.Plane::placed).filter((MenuLayout.Placed piece) -> piece.key().equals(key)).findFirst().orElseThrow();
    }

    private static String button(String id, String offset, String icon, String more) {
        return "{\"id\":\"" + id + "\",\"offset\":[" + offset + "],\"data\":{\"type\":\"button\",\"actions\":[],\"icon\":" + icon + more + "}}";
    }

    private static HologramDocument hologram(JsonObject json) {
        HologramDocument.Result parsed = HologramDocument.parse("town/sign", json);
        return parsed.document().orElseThrow(() -> new AssertionError(json + ": " + parsed.problems()));
    }
    private static JsonObject document(String body) { return JsonParser.parseString("{" + body + "}").getAsJsonObject(); }
    private static Map<String, Object> names(String source) {
        Map<String, Object> names = new LinkedHashMap<>();
        NAMES.forEach((String name, Object value) -> { if (source.contains(name)) names.put(name, value); });
        return names;
    }

    static Map<String, Object> pieces(Map<String, DisplayEntity> entities) {
        Map<String, Object> pieces = new LinkedHashMap<>();
        entities.forEach((String slot, DisplayEntity entity) -> pieces.put(slot, piece(entity)));
        return pieces;
    }
    private static Map<String, Object> piece(DisplayEntity entity) {
        Map<String, Object> piece = switch (entity.content()) {
            case DisplayEntity.Text text -> map("kind", "text", "text", text.text(), "background", Integer.toUnsignedLong(text.background()), "lineWidth", text.lineWidth(), "opacity", text.opacity(),
                    "shadow", text.shadow(), "seeThrough", text.seeThrough(), "alignment", text.alignment());
            case DisplayEntity.Item item -> map("kind", "item", "item", item(item.item()), "context", item.context());
            case DisplayEntity.Block block -> map("kind", "block", "block", block.block());
            case DisplayEntity.Mob mob -> map("kind", "entity", "entity", mob.type());
            case DisplayEntity.Hitbox box -> map("kind", "box", "width", box.width(), "height", box.height());
        };
        piece.putAll(map("at", new double[]{entity.x(), entity.y(), entity.z()}, "yaw", entity.yaw(), "pitch", entity.pitch()));
        if (entity.content() instanceof DisplayEntity.Hitbox || entity.content() instanceof DisplayEntity.Mob) return piece;
        DisplayEntity.Style style = entity.style();
        piece.putAll(map("billboard", style.billboard(), "scale", new double[]{style.scaleX(), style.scaleY(), style.scaleZ()}, "move", new double[]{style.translateX(), style.translateY(), style.translateZ()},
                "light", style.brightness() < 0 ? null : new int[]{style.brightness() >> 4 & 15, style.brightness() >> 20 & 15}, "viewRange", style.viewRange(),
                "shadowRadius", style.shadowRadius(), "shadowStrength", style.shadowStrength(), "glow", style.glow() < 0 ? null : style.glow(), "ticks", style.moveTicks()));
        return piece;
    }

    /** A display item as the files write it. */
    static Map<String, Object> item(ScreenFrame.Item item) {
        return map("id", item.item().id(), "count", item.item().count(), "components", item.item().components().orElse(null), "name", item.name().orElse(null),
                "lore", item.lore().isEmpty() ? null : item.lore(), "head", item.head().orElse(null));
    }

    /** The same for a topic outside this package. */
    public static JsonElement itemJson(ScreenFrame.Item item) { return PreviewCases.json(item(item)); }
}

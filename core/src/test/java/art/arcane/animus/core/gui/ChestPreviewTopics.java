package art.arcane.animus.core.gui;

import art.arcane.animus.core.editor.PreviewCases;
import art.arcane.animus.core.gui.MockScreenHost.Player;
import art.arcane.animus.core.inventory.MockInventory.Stack;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.TreeMap;

import static art.arcane.animus.core.editor.PreviewCases.map;

/** Preview cases of chest windows, drawn by the screen itself for the mock player Alex. */
public final class ChestPreviewTopics {
    private ChestPreviewTopics() {}

    private static final Map<String, Object> NAMES = map("viewer.name", "Alex", "viewer.level", 7.0, "session.tab", "tools", "server.warps", List.of("spawn", "mine", "farm", "nether", "end"),
            "args.tier", "gold", "npc.name", "Baker");
    private static final String PAGED = "\"resolution\":\"9x1\",\"title\":\"Page {{ page }} of {{ pages }}\",\"mask\":[\"..# <>023\"],\"keys\":{\"#\":" + plain("glass") + ",\".\":" + plain("barrier")
            + ",\"<\":" + turn("prev") + ",\">\":" + turn("next") + ",\"0\":" + turn("0") + ",\"2\":" + turn("2") + ",\"3\":" + turn("last") + "},\"list\":{\"area\":\".\",\"var\":\"warp\",\"source\":\"%s\"%s,\"template\":"
            + "{\"type\":\"decoration\",\"icon\":{\"type\":\"item\",\"item\":\"paper\",\"name\":\"{{ warp }} {{ page }}\"}}}";

    public static PreviewCases chests() {
        PreviewCases cases = new PreviewCases();
        chest(cases, "an empty window", "\"title\":\"&6Empty\"");
        chest(cases, "without a title", "\"resolution\":\"5x1\"");
        for (String size : GuiDocument.RESOLUTIONS) chest(cases, "a window of " + size, "\"resolution\":\"" + size + "\",\"slots\":{\"0\":" + plain("stone") + "}");
        chest(cases, "a mask, a letter without a key and slots over it", "\"resolution\":\"3x3\",\"mask\":[\"# #\",\"?#?\",\"###\"],\"keys\":{\"#\":" + plain("glass") + "},\"slots\":{\"1\":" + plain("diamond")
                + ",\"4\":" + plain("dirt") + ",\" 8 \":" + plain("clay") + "}");
        chest(cases, "hidden slots", "\"resolution\":\"5x1\",\"mask\":[\"AABB \"],\"keys\":{\"A\":" + shown("false", "glass") + ",\"B\":" + shown("\"viewer.level > 5\"", "stone") + "},\"slots\":{\"2\":"
                + shown("\"viewer.level > 50\"", "dirt") + ",\"3\":" + shown("\"server.none > 1\"", "dirt") + ",\"4\":" + shown("\"'TRUE'\"", "clay") + "}");
        chest(cases, "everything an item can have", "\"title\":\"{{ args.tier }} [FF8800]{{ npc.name }} {{ session.tab }} {{ session.none }}\",\"slots\":{\"3\":{\"type\":\"button\",\"actions\":[],\"icon\":{\"type\":\"item\",\"item\":\"{{ args.tier }}_ingot\","
                + "\"count\":99,\"customModelValue\":-4,\"name\":\"&l{{ viewer.name }}\",\"lore\":[\"&7Level {{ viewer.level }}\",\"\",\"<red>x</red>\"]}},\"4\":{\"type\":\"decoration\",\"icon\":{\"type\":\"playerHead\",\"player\":\"{{ viewer.name }}\",\"name\":\"&eYou\",\"lore\":[\"a\"]}},"
                + "\"5\":{\"type\":\"decoration\",\"icon\":{\"type\":\"item\",\"item\":\"{{ 'not an id' }}\"}},\"6\":{\"type\":\"decoration\",\"icon\":{\"type\":\"item\",\"item\":\"other:gem\"}}}");
        for (String[] toggle : new String[][]{{"viewer.level > 5", "true"}, {"viewer.level > 5", "TRUE"}, {"viewer.level > 5", "false"}, {"viewer.level > 50", "false"}, {"session.tab", "tools"}, {"session.tab", "Tools"}, {"viewer.level", "7"}, {"viewer.level", "7.0"}, {"session.none", "false"}})
            chest(cases, "a toggle on " + toggle[0] + " = " + toggle[1], "\"resolution\":\"9x1\",\"slots\":{\"0\":{\"type\":\"toggle\",\"condition\":\"" + toggle[0] + "\",\"expectedValue\":\"" + toggle[1]
                    + "\",\"trueActions\":[],\"falseActions\":[],\"trueIcon\":{\"type\":\"item\",\"item\":\"lime_dye\"},\"falseIcon\":{\"type\":\"item\",\"item\":\"gray_dye\"}}}");
        String variants = "\"resolution\":\"5x1\",\"title\":\"Day\",\"mask\":[\"AB   \"],\"keys\":{\"A\":" + plain("glass") + ",\"B\":" + plain("stone") + "},\"slots\":{\"4\":" + plain("clay") + "},\"variants\":["
                + "{\"id\":\"low\",\"priority\":1,\"when\":\"true\",\"presentation\":{\"title\":\"Low\"}},{\"id\":\"a\",\"priority\":%d,\"when\":\"viewer.level > 5\",\"presentation\":{\"title\":\"A\",\"mask\":[\"  A B\"]}},"
                + "{\"id\":\"b\",\"priority\":5,\"when\":\"viewer.level > 6\",\"presentation\":{\"keys\":{\"A\":" + plain("dirt") + "},\"slots\":{}}},{\"id\":\"never\",\"priority\":99,\"presentation\":{\"title\":\"Never\"}},"
                + "{\"id\":\"fails\",\"priority\":98,\"when\":\"server.none > 1\",\"presentation\":{\"title\":\"Fails\"}}]";
        for (int priority : new int[]{4, 5, 6, 0}) chest(cases, "variants, a with priority " + priority, variants.formatted(priority));
        for (String[] priorities : new String[][]{{"", "\"priority\":-1,"}, {"\"priority\":-1,", ""}, {"", "\"priority\":1,"}, {"", ""}})
            chest(cases, "variants with the priorities " + String.join("then ", priorities).replaceAll("[^-0-9a-z]+", " "), "\"title\":\"Day\",\"variants\":[{\"id\":\"a\"," + priorities[0] + "\"when\":\"true\",\"presentation\":{\"title\":\"A\"}},{\"id\":\"b\"," + priorities[1] + "\"when\":\"true\",\"presentation\":{\"title\":\"B\"}}]");
        String list = PAGED.formatted("server.warps", "");
        chest(cases, "a list, first page", list);
        for (int[] clicks : new int[][]{{5}, {5, 5}, {5, 5, 5}, {5, 4}, {4}, {7}, {7, 6}, {8}, {7, 8}}) chest(cases, "a list after clicks on " + java.util.Arrays.toString(clicks), list, clicks);
        chest(cases, "a list with a page of one", PAGED.formatted("server.warps", ",\"pageSize\":1"), 5);
        chest(cases, "a list with pages larger than its area", PAGED.formatted("server.warps", ",\"pageSize\":4"), 5);
        chest(cases, "a list that is empty", PAGED.formatted("[]", ""), 5);
        chest(cases, "a list that fails", PAGED.formatted("server.none", ""));
        chest(cases, "a list over explicit slots", list + ",\"slots\":{\"0\":" + plain("clay") + "}", 5, 5);
        chest(cases, "a list with hidden entries", list.replace("\"type\":\"decoration\",\"icon\":{\"type\":\"item\",\"item\":\"paper\"", "\"type\":\"decoration\",\"show\":\"warp != 'mine'\",\"icon\":{\"type\":\"item\",\"item\":\"paper\""));
        chest(cases, "a list of toggles", PAGED.formatted("[1, 2]", "").replace("{\"type\":\"decoration\",\"icon\":{\"type\":\"item\",\"item\":\"paper\",\"name\":\"{{ warp }} {{ page }}\"}}",
                "{\"type\":\"toggle\",\"condition\":\"warp\",\"expectedValue\":\"2\",\"trueActions\":[],\"falseActions\":[],\"trueIcon\":{\"type\":\"item\",\"item\":\"lime_dye\"},\"falseIcon\":{\"type\":\"item\",\"item\":\"gray_dye\",\"name\":\"{{ warp + 1 }}\"}}"));
        chest(cases, "a list in a variant's mask", list + ",\"variants\":[{\"id\":\"v\",\"when\":\"true\",\"presentation\":{\"mask\":[\"    ..  >\"]}}]", 8);
        return cases;
    }

    private static String plain(String item) { return "{\"type\":\"decoration\",\"icon\":{\"type\":\"item\",\"item\":\"" + item + "\"}}"; }
    private static String shown(String show, String item) { return plain(item).replace("\"icon\"", "\"show\":" + show + ",\"icon\""); }
    private static String turn(String target) {
        return "{\"type\":\"button\",\"icon\":{\"type\":\"item\",\"item\":\"arrow\"},\"actions\":[{\"type\":\"navigate\",\"mode\":\"page\",\"target\":\"" + target + "\"}]}";
    }

    private static void chest(PreviewCases cases, String name, String body, int... clicks) {
        JsonObject json = JsonParser.parseString("{\"schemaVersion\":1,\"revision\":1," + body + "}").getAsJsonObject();
        GuiDocument.Result parsed = GuiDocument.parse("town/window", json);
        GuiDocument document = parsed.document().orElseThrow(() -> new AssertionError(name + ": " + parsed.problems()));
        Map<String, Object> names = new LinkedHashMap<>();
        NAMES.forEach((String key, Object value) -> { if (body.contains(key)) names.put(key, value); });
        Player alex = new Player("Alex");
        Map<String, String> args = new LinkedHashMap<>();
        names.forEach((String key, Object value) -> {
            if (key.startsWith("viewer.")) alex.facts.put(key.substring(7), value);
            if (key.startsWith("server.")) alex.facts.put(key, value);
            if (key.startsWith("args.")) args.put(key.substring(5), (String) value);
        });
        ScreenManager<Player, Stack> manager = new ScreenManager<>(new MockScreenHost(), (java.util.UUID ignored) -> true, (String warning) -> { throw new AssertionError(warning); });
        Screens<Player, Stack> screens = new Screens<>() {
            @Override public Optional<Screen> gui(ScreenManager<Player, Stack>.Viewer viewer, String id, Map<String, String> open) { return Optional.empty(); }
            @Override public Optional<Screen> shop(ScreenManager<Player, Stack>.Viewer viewer, String id) { return Optional.empty(); }
            @Override public Object npc(ScreenManager<Player, Stack>.Viewer viewer, String property) { return names.get("npc." + property); }
        };
        manager.open(alex, Optional.empty(), (ScreenManager<Player, Stack>.Viewer viewer) -> {
            if (names.containsKey("session.tab")) viewer.session().put("tab", (String) names.get("session.tab"));
            return Optional.of(new GuiScreen<>(document, viewer, screens, args));
        });
        for (int slot : clicks) manager.click(alex, alex.window, slot, GuiModel.Click.LEFT);
        cases.add(name, map("document", json, "names", names, "clicks", clicks.length == 0 ? null : clicks), frame(alex.frame));
    }

    /** A window as the files write it: the item of each filled slot. */
    public static Map<String, Object> frame(ScreenFrame frame) {
        Map<String, Object> items = new LinkedHashMap<>();
        new TreeMap<>(frame.items()).forEach((Integer slot, ScreenFrame.Item item) -> items.put(Integer.toString(slot), HoloPreviewTopics.item(item)));
        return map("title", frame.title(), "width", frame.width(), "rows", frame.rows(), "items", items);
    }
}

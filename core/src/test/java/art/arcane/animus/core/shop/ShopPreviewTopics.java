package art.arcane.animus.core.shop;

import art.arcane.animus.core.config.ShopSettings;
import art.arcane.animus.core.editor.PreviewCases;
import art.arcane.animus.core.gui.ChestPreviewTopics;
import art.arcane.animus.core.gui.GuiDocument;
import art.arcane.animus.core.gui.GuiModel;
import art.arcane.animus.core.gui.HoloPreviewTopics;
import art.arcane.animus.core.gui.MockScreenHost;
import art.arcane.animus.core.gui.MockScreenHost.Player;
import art.arcane.animus.core.gui.Screen;
import art.arcane.animus.core.gui.ScreenFrame;
import art.arcane.animus.core.gui.ScreenManager;
import art.arcane.animus.core.gui.Screens;
import art.arcane.animus.core.inventory.Economy;
import art.arcane.animus.core.inventory.MockInventory;
import art.arcane.animus.core.inventory.MockInventory.Stack;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.TreeMap;

import static art.arcane.animus.core.editor.PreviewCases.map;

/** Preview cases of shops, drawn by the shop screen itself without an economy, so prices read in {@code priceFormat}. */
public final class ShopPreviewTopics {
    private ShopPreviewTopics() {}

    private static final String NOW = "2026-11-04T12:00:00Z", ID = "town:market";
    private static final String BREAD = "\"item\":{\"id\":\"minecraft:bread\",\"count\":4}", NEEDS = "\"needs\":[{\"item\":{\"id\":\"emerald\"},\"amount\":2}]",
            GIVES = "\"gives\":[{\"item\":{\"id\":\"minecraft:diamond_sword\",\"components\":\"[unbreakable={}]\"}}]";
    private static final String OWNED = ",\"owner\":{\"uuid\":\"00000000-0000-0000-0000-000000000001\"},\"containers\":[{\"world\":\"world\",\"x\":0,\"y\":64,\"z\":0}]";

    /** What the case's viewer has done and may not do. */
    private record Viewer(Set<String> refused, Map<String, Integer> used, Map<String, Integer> all, Map<String, Integer> stock) {
        static final Viewer NEW = new Viewer(Set.of(), Map.of(), Map.of(), Map.of());
        static Viewer without(String... nodes) { return new Viewer(Set.of(nodes), Map.of(), Map.of(), Map.of()); }
        static Viewer used(int own, int all, int stock) { return new Viewer(Set.of(), counts(own), counts(all), counts(stock)); }
        private static Map<String, Integer> counts(int used) { return used == 0 ? Map.of() : Map.of("a", used); }
    }
    private record Look(String style, String villager, int level, String gui) {
        static final Look CHEST = new Look(null, null, 0, null);
    }

    public static PreviewCases shops() {
        PreviewCases cases = new PreviewCases();
        cases.add("the messages", map("do", "messages"), new TreeMap<>(ShopSettings.DEFAULT.messages()));
        for (String price : new String[]{"0", "0.004", "0.005", "0.015", "0.125", "0.135", "0.5", "1", "1.50", "9.995", "12.3456", "999.99", "999.995", "1000", "1234567.891", "1000000000000", "7E+2"})
            cases.add("the price " + price, map("do", "price", "price", price), new Prices(Economy.none("none"), ShopSettings.DEFAULT).format(new BigDecimal(price)));
        lore(cases);
        pages(cases);
        trades(cases);
        layouts(cases);
        return cases;
    }

    private static void lore(PreviewCases cases) {
        String price = "\"price\":1250.5";
        entry(cases, "a buy", "buy", BREAD + "," + price, Viewer.NEW);
        entry(cases, "a buy with everything around it", "buy", BREAD + "," + price + ",\"levels\":3,\"allowStack\":true,\"display\":{\"name\":\"&eFresh &lbread\",\"lore\":[\"&7From today\",\"\"]},"
                + "\"limit\":{\"perPlayer\":5,\"global\":100,\"resetSeconds\":86400},\"stock\":{\"maximum\":40,\"restockSeconds\":60},\"permission\":\"town.bread\"", Viewer.NEW);
        entry(cases, "a free buy", "buy", BREAD + ",\"price\":0", Viewer.NEW);
        entry(cases, "a buy for levels only", "buy", BREAD + ",\"price\":0,\"levels\":2", Viewer.NEW);
        entry(cases, "a buy with a written price", "buy", BREAD + ",\"price\":\"3.10\"", Viewer.NEW);
        entry(cases, "a buy that hides its price", "buy", BREAD + "," + price + ",\"allowStack\":true,\"display\":{\"showPrice\":false}", Viewer.NEW);
        entry(cases, "a command", "buy", "\"type\":\"command\",\"item\":{\"id\":\"minecraft:chest\"}," + price + ",\"commands\":[{\"command\":\"kit\"}],\"display\":{\"name\":\"Kit\"}", Viewer.NEW);
        entry(cases, "a sell", "sell", BREAD + "," + price + ",\"allowStack\":true", Viewer.NEW);
        entry(cases, "a sell for nothing", "sell", BREAD + ",\"price\":0", Viewer.NEW);
        entry(cases, "a trade", "trade", BREAD + "," + NEEDS + "," + GIVES, Viewer.NEW);
        entry(cases, "a trade with a price and levels", "trade", BREAD + "," + price + ",\"levels\":7,\"needs\":[{\"item\":{\"id\":\"minecraft:oak_log\",\"count\":3}},{\"item\":{\"id\":\"other:red_/__gem\"},\"amount\":64}],"
                + "\"gives\":[{\"item\":{\"id\":\"minecraft:stick\"},\"amount\":200},{\"item\":{\"id\":\"minecraft:apple\"}}]", Viewer.NEW);
        entry(cases, "a decoration", "buy", "\"type\":\"static\",\"item\":{\"id\":\"minecraft:gray_stained_glass_pane\"},\"display\":{\"name\":\" \",\"lore\":[\"[00FF00]x\"]},\"permission\":\"town.bread\"", Viewer.without("town.bread"));
        entry(cases, "a type in capitals", "buy", "\"type\":\"BUY\"," + BREAD + "," + price, Viewer.NEW);
        for (String[] cut : new String[][]{{"", "always"}, {",\"start\":\"" + NOW + "\"", "from now"}, {",\"start\":\"2026-11-04T12:00:01Z\"", "from the next second"}, {",\"end\":\"" + NOW + "\"", "until now"},
                {",\"end\":\"2026-11-04T12:00:01Z\"", "until the next second"}, {",\"start\":\"2026-11-01T00:00:00Z\",\"end\":\"2026-12-01T00:00:00Z\"", "this month"}})
            entry(cases, "a discount " + cut[1], "buy", BREAD + "," + price + ",\"discount\":{\"price\":0" + cut[0] + "}", Viewer.NEW);
        for (int seconds : new int[]{1, 59, 60, 90, 3600, 5400, 86400, 90000, 172800})
            entry(cases, "a limit that resets after " + seconds + " s", "buy", BREAD + "," + price + ",\"limit\":{\"perPlayer\":5,\"resetSeconds\":" + seconds + "}", Viewer.used(2, 0, 0));
        entry(cases, "a limit for all players", "buy", BREAD + "," + price + ",\"limit\":{\"global\":5,\"resetSeconds\":60}", Viewer.used(0, 5, 0));
        entry(cases, "a limit that is hidden", "buy", BREAD + "," + price + ",\"limit\":{\"perPlayer\":5},\"stock\":{\"maximum\":9},\"display\":{\"showLimit\":false}", Viewer.used(5, 0, 9));
        entry(cases, "a stock that is taken", "buy", BREAD + "," + price + ",\"stock\":{\"maximum\":9}", Viewer.used(0, 0, 4));
        entry(cases, "a stock that is overdrawn", "buy", BREAD + "," + price + ",\"stock\":{\"maximum\":9}", Viewer.used(0, 0, 12));
        entry(cases, "an entry that is locked", "buy", BREAD + "," + price + ",\"permission\":\"town.bread\"", Viewer.without("town.bread"));
    }

    private static void entry(PreviewCases cases, String name, String grid, String body, Viewer viewer) {
        String typed = body.contains("\"type\"") ? body : "\"type\":\"" + grid + "\"," + body;
        shop(cases, name, "\"modes\":[\"" + grid + "\"],\"pages\":[{\"" + grid + "\":{\"0\":{\"id\":\"a\"," + typed + "}}}]", viewer, Look.CHEST);
        if (!typed.contains("\"static\"")) shop(cases, name + ", as a villager's trade", "\"modes\":[\"" + grid + "\"],\"pages\":[{\"" + grid + "\":{\"0\":{\"id\":\"a\"," + typed + "}}}]", viewer, new Look("native", null, 0, null));
    }

    private static String offer(String id, String type) {
        return "{\"id\":\"" + id + "\",\"type\":\"" + type + "\",\"item\":{\"id\":\"minecraft:" + id.replaceAll("[0-9]", "") + "\"}" + switch (type) {
            case "trade" -> "," + NEEDS + "," + GIVES + "}";
            case "static" -> "}";
            default -> ",\"price\":2}";
        };
    }

    private static void pages(PreviewCases cases) {
        String three = "\"title\":\"&6Market\",\"pages\":[{\"name\":\"One\",\"rows\":2,\"buy\":{\"0\":" + offer("bread", "buy") + ",\"11\":" + offer("cake", "buy") + ",\"13\":" + offer("cod", "buy") + ",\"15\":" + offer("clay", "buy") + ",\"17\":"
                + offer("coal", "static") + "},\"sell\":{\"5\":" + offer("wheat", "sell") + ",\"8\":" + offer("beef", "sell") + "}},{\"rows\":1,\"permission\":\"town.staff\",\"trade\":{\"2\":" + offer("diamond", "trade") + ",\"0\":" + offer("apple", "trade") + "}},"
                + "{\"rows\":6,\"buy\":{\"53\":" + offer("egg", "buy") + ",\"7\":" + offer("dirt", "buy") + "}}]";
        for (int[] clicks : new int[][]{{}, {17}, {17, 17}, {17, 17, 17}, {15}, {15, 6}, {15, 6, 47}, {11}, {13}, {17, 15, 8}, {0}, {40}})
            shop(cases, "three pages after clicks on " + java.util.Arrays.toString(clicks), three, Viewer.NEW, Look.CHEST, clicks);
        shop(cases, "a page that the viewer may not see", three, Viewer.without("town.staff"), Look.CHEST, 15);
        shop(cases, "modes in the shop's own order", three + ",\"modes\":[\"Trade\",\"sell\",\"buy\"]", Viewer.NEW, Look.CHEST);
        shop(cases, "a first mode of its own", three + ",\"modes\":[\"trade\",\"sell\",\"buy\"],\"defaultMode\":\"SELL\"", Viewer.NEW, Look.CHEST, 17);
        shop(cases, "a first mode that the viewer may not see", three + ",\"modes\":[\"trade\",\"sell\",\"buy\"]", Viewer.without("town.staff"), Look.CHEST);
        shop(cases, "a mode that is off", three + ",\"modes\":[\"sell\"]", Viewer.NEW, Look.CHEST, 17);
        shop(cases, "a shop without a title", "\"pages\":[{\"buy\":{\"26\":" + offer("bread", "buy") + "}}]", Viewer.NEW, Look.CHEST);
        shop(cases, "a shop without entries", "\"title\":\"&6Market\",\"pages\":[{\"rows\":1},{}]", Viewer.NEW, Look.CHEST);
        shop(cases, "a shop without entries or title", "\"pages\":[{\"rows\":1},{}]", Viewer.NEW, Look.CHEST);
        shop(cases, "a shop without entries, closed", "\"title\":\"&6Market\",\"pages\":[{\"rows\":1},{}]", Viewer.NEW, Look.CHEST, 13, 22);
        shop(cases, "a shop with entries in a mode that is off", "\"modes\":[\"sell\"],\"pages\":[{\"buy\":{\"26\":" + offer("bread", "buy") + "}}]", Viewer.NEW, new Look("native", null, 0, null));
        String refused = "\"title\":\"&6Market\",\"permission\":\"town.market\",\"pages\":[{\"permission\":\"town.staff\",\"buy\":{\"0\":" + offer("bread", "buy") + "}},{}]";
        shop(cases, "a shop that the viewer may not use", refused, Viewer.without("town.market"), Look.CHEST);
        shop(cases, "a shop without a page for the viewer", refused, Viewer.without("town.staff"), Look.CHEST);
        shop(cases, "a shop that is closed", refused + ",\"closed\":\"Moved to the square\"", Viewer.without("town.market"), Look.CHEST);
        String asks = "\"confirm\":true,\"pages\":[{\"buy\":{\"0\":" + offer("bread", "buy") + ",\"1\":" + offer("coal", "static") + "}},{\"sell\":{\"0\":" + offer("wheat", "sell") + "}}]";
        for (int[] clicks : new int[][]{{0}, {1}, {0, 13}, {0, 15}, {0, 11}, {26, 24, 0}, {26, 24, 0, 15}}) shop(cases, "a shop that asks, after clicks on " + java.util.Arrays.toString(clicks), asks, Viewer.NEW, Look.CHEST, clicks);
        shop(cases, "an owned book shop", "\"kind\":\"book\",\"pages\":[{\"trade\":{\"0\":{\"id\":\"a\",\"type\":\"trade\",\"item\":{\"id\":\"written_book\"}," + NEEDS + ",\"book\":\"My &6days\"},"
                + "\"1\":{\"id\":\"b\",\"type\":\"trade\",\"item\":{\"id\":\"written_book\"},\"display\":{\"name\":\"&aDiary\"}," + NEEDS + ",\"book\":\"Diary\"}}}]" + OWNED, Viewer.NEW, Look.CHEST);
    }

    private static void trades(PreviewCases cases) {
        String mixed = "\"title\":\"&6Market\",\"pages\":[{\"buy\":{\"5\":" + offer("bread", "buy") + ",\"10\":" + offer("coal", "static") + ",\"0\":" + offer("cake", "buy") + "},\"sell\":{\"5\":" + offer("wheat", "sell")
                + "}},{\"permission\":\"town.staff\",\"buy\":{\"0\":" + offer("egg", "buy") + "},\"trade\":{\"2\":" + offer("diamond", "trade") + ",\"0\":" + offer("apple", "trade") + "}}]";
        Look plain = new Look("native", null, 0, null);
        shop(cases, "every offer as a trade", mixed, Viewer.NEW, plain);
        shop(cases, "the trades of one who may not see a page", mixed, Viewer.without("town.staff"), plain);
        shop(cases, "the trades in the shop's own order", mixed + ",\"modes\":[\"trade\",\"buy\"]", Viewer.NEW, plain);
        shop(cases, "trades that ask", mixed + ",\"confirm\":true", Viewer.NEW, plain, 2);
        shop(cases, "trades that ask, after cancel", mixed + ",\"confirm\":true", Viewer.NEW, plain, 2, 15);
        shop(cases, "only decorations", "\"pages\":[{\"buy\":{\"0\":" + offer("coal", "static") + "}}]", Viewer.NEW, plain);
        shop(cases, "an empty shop as trades", "\"pages\":[{}]", Viewer.NEW, plain);
        shop(cases, "a book shop's trade", "\"kind\":\"book\",\"pages\":[{\"trade\":{\"0\":{\"id\":\"a\",\"type\":\"trade\",\"item\":{\"id\":\"written_book\",\"count\":2}," + NEEDS + ",\"book\":\"My days\"}}}]" + OWNED, Viewer.NEW, plain);
        for (int level = 1; level <= 5; level++) shop(cases, "a villager of level " + level, mixed, Viewer.NEW, new Look("native", "minecraft:farmer", level, null));
        String untitled = mixed.replace("\"title\":\"&6Market\",", "");
        shop(cases, "a villager without a shop title", untitled, Viewer.NEW, new Look("native", "minecraft:tool_smith", 2, null));
        shop(cases, "a villager without a profession", untitled, Viewer.NEW, new Look("native", "minecraft:none", 2, null));
        for (int[] used : new int[][]{{0, 0, 0}, {2, 0, 0}, {3, 0, 0}, {5, 0, 0}, {0, 6, 0}, {0, 7, 0}, {2, 7, 4}, {0, 0, 5}, {1, 6, 9}, {2, 6, 4}})
            for (boolean locked : new boolean[]{false, true}) if (!locked || used[0] == 2)
                shop(cases, "uses after " + java.util.Arrays.toString(used) + (locked ? ", locked" : ""), "\"pages\":[{\"buy\":{\"0\":{\"id\":\"a\",\"type\":\"buy\"," + BREAD + ",\"price\":2,\"permission\":\"town.bread\","
                        + "\"limit\":{\"perPlayer\":3,\"global\":7},\"stock\":{\"maximum\":5}}}}]", new Viewer(locked ? Set.of("town.bread") : Set.of(), Viewer.counts(used[0]), Viewer.counts(used[1]), Viewer.counts(used[2])), plain);
        shop(cases, "a stock of more than a trade counts", "\"pages\":[{\"trade\":{\"0\":{\"id\":\"a\",\"type\":\"trade\"," + BREAD + "," + NEEDS + "," + GIVES + ",\"stock\":{\"maximum\":1000000000}}}}]", Viewer.used(0, 0, 999999999), plain);
    }

    private static void layouts(PreviewCases cases) {
        String shop = "\"title\":\"&6Market\",\"pages\":[{\"buy\":{\"5\":" + offer("bread", "buy") + ",\"10\":" + offer("coal", "static") + ",\"0\":" + offer("cake", "buy") + "},\"trade\":{\"2\":" + offer("diamond", "trade") + ",\"0\":"
                + offer("apple", "trade") + "}},{\"permission\":\"town.staff\",\"buy\":{\"0\":" + offer("egg", "buy") + "}}]";
        String gui = "{\"schemaVersion\":1,\"revision\":1,\"resolution\":\"9x1\",\"title\":\"{{ args.title }}&8 {{ args.shop }} {{ page }}/{{ pages }} {{ viewer.name }}\",\"mask\":[\"#.. <>  .\"],\"keys\":{\"#\":" + icon("decoration", "glass", "")
                + ",\"<\":" + icon("button", "arrow", "prev") + ",\">\":" + icon("button", "arrow", "next") + "%s},\"list\":{\"area\":\".\",\"var\":\"offer\",\"source\":\"[]\"%s,\"template\":" + icon("decoration", "stone", "") + "}}";
        String filler = ",\".\":" + icon("decoration", "barrier", "");
        for (int[] clicks : new int[][]{{}, {5}, {5, 5}, {5, 4}}) shop(cases, "in a window after clicks on " + java.util.Arrays.toString(clicks), shop, Viewer.NEW, new Look("chest", null, 0, gui.formatted("", "")), clicks);
        shop(cases, "in a window whose letter has an item of its own", shop, Viewer.without("town.staff"), new Look("chest", null, 0, gui.formatted(filler, "")), 5);
        shop(cases, "in a window with pages of two", shop, Viewer.NEW, new Look("chest", null, 0, gui.formatted(filler, ",\"pageSize\":2")), 5);
        shop(cases, "in a window that asks", shop + ",\"confirm\":true", Viewer.NEW, new Look("chest", null, 0, gui.formatted("", "")), 5, 1);
        shop(cases, "in a window that asks, after cancel", shop + ",\"confirm\":true", Viewer.NEW, new Look("chest", null, 0, gui.formatted("", "")), 5, 1, 15);
        shop(cases, "in a window without a list", shop, Viewer.NEW, new Look("chest", null, 0, "{\"schemaVersion\":1,\"revision\":1,\"title\":\"No list\"}"));
        shop(cases, "in a window but as trades", shop, Viewer.NEW, new Look("native", null, 0, gui.formatted("", "")));
        shop(cases, "only decorations in a window", "\"pages\":[{\"buy\":{\"0\":" + offer("coal", "static") + "}}]", Viewer.NEW, new Look("chest", null, 0, gui.formatted(filler, "")));
        shop(cases, "an empty shop in a window", "\"title\":\"&6Market\",\"pages\":[{}]", Viewer.NEW, new Look("chest", null, 0, gui.formatted("", "")));
    }

    private static String icon(String type, String item, String target) {
        return "{\"type\":\"" + type + "\",\"icon\":{\"type\":\"item\",\"item\":\"" + item + "\"}" + (target.isEmpty() ? "" : ",\"actions\":[{\"type\":\"navigate\",\"mode\":\"page\",\"target\":\"" + target + "\"}]") + "}";
    }

    private static void shop(PreviewCases cases, String name, String body, Viewer viewer, Look look, int... clicks) {
        JsonObject json = JsonParser.parseString("{\"schemaVersion\":1,\"revision\":1,\"id\":\"" + ID + "\"," + body + "}").getAsJsonObject();
        json.getAsJsonArray("pages").forEach((JsonElement page) -> { if (!page.getAsJsonObject().has("name")) page.getAsJsonObject().addProperty("name", ""); });
        ShopDocument.Result parsed = ShopDocument.parse(ID, json);
        ShopDocument document = parsed.shop().orElseThrow(() -> new AssertionError(name + ": " + parsed.problems()));
        Instant now = Instant.parse(NOW);
        Player alex = new Player("Alex");
        alex.facts.put("name", "Alex");
        Set<String> nodes = new HashSet<>();
        document.permission().ifPresent(nodes::add);
        for (ShopDocument.Page page : document.pages()) page.permission().ifPresent(nodes::add);
        for (ShopDocument.Entry entry : document.entries()) entry.permission().ifPresent(nodes::add);
        nodes.removeAll(viewer.refused());
        alex.permissions.addAll(nodes);
        ShopLedger ledger = new ShopLedger((ShopLedger.Change change) -> {});
        viewer.used().forEach((String entry, Integer used) -> ledger.apply(new ShopLedger.Change(ShopLedger.Kind.PLAYER, ShopLedger.key(ID, entry), Optional.of(alex.id), used, 0)));
        viewer.all().forEach((String entry, Integer used) -> ledger.apply(new ShopLedger.Change(ShopLedger.Kind.GLOBAL, ShopLedger.key(ID, entry), Optional.empty(), used, 0)));
        viewer.stock().forEach((String entry, Integer used) -> ledger.apply(new ShopLedger.Change(ShopLedger.Kind.STOCK, ShopLedger.key(ID, entry), Optional.empty(), used, 0)));
        ScreenManager<Player, Stack> manager = new ScreenManager<>(new MockScreenHost(), (java.util.UUID ignored) -> true, (String warning) -> { throw new AssertionError(warning); });
        ShopScreen.Context<Stack> context = new ShopScreen.Context<>(ShopSettings.DEFAULT, new ShopTransactions<>(MockInventory.OPS, Economy.none("none"), ledger, () -> now), Optional.empty(), () -> now,
                (ShopDocument lost, String reason) -> {}, (ShopDocument sold, PlayerShops.Sale sale) -> {}, (String id) -> Optional.of(document));
        Screens<Player, Stack> screens = new Screens<>() {
            @Override public Optional<Screen> gui(ScreenManager<Player, Stack>.Viewer opener, String id, Map<String, String> args) { return Optional.empty(); }
            @Override public Optional<Screen> shop(ScreenManager<Player, Stack>.Viewer opener, String id) { return Optional.empty(); }
            @Override public Object npc(ScreenManager<Player, Stack>.Viewer opener, String property) { return null; }
        };
        JsonObject gui = look.gui() == null ? null : JsonParser.parseString(look.gui()).getAsJsonObject();
        ShopScreen.View<Player, Stack> view = new ShopScreen.View<>("native".equals(look.style()) ? ShopDocument.Style.NATIVE : ShopDocument.Style.CHEST,
                Optional.ofNullable(look.villager()).map((String profession) -> new ShopBinding.Villager(profession, look.level())),
                Optional.ofNullable(gui).map((JsonObject window) -> { GuiDocument.Result read = GuiDocument.parse("town/frame", window); return read.document().orElseThrow(() -> new AssertionError(name + ": " + read.problems())); }), Optional.of(screens));
        List<String> messages = new ArrayList<>();
        boolean opened = manager.open(alex, Optional.empty(), (ScreenManager<Player, Stack>.Viewer opener) -> ShopScreen.open(document, opener, context, view));
        if (!opened) messages.addAll(alex.messages);
        for (int slot : clicks) manager.click(alex, alex.window, slot, GuiModel.Click.LEFT);
        Object out = !opened ? map("refused", messages.getFirst()) : alex.window == null ? map("closed", true) : frame(alex.frame);
        cases.add(name, map("shop", json, "now", NOW, "refused", viewer.refused().isEmpty() ? null : viewer.refused(), "used", some(viewer.used()), "all", some(viewer.all()), "stock", some(viewer.stock()),
                "style", look.style(), "villager", look.villager() == null ? null : map("profession", look.villager(), "level", look.level()), "gui", gui, "clicks", clicks.length == 0 ? null : clicks), out);
    }

    private static Map<String, Integer> some(Map<String, Integer> counts) { return counts.isEmpty() ? null : counts; }

    private static Map<String, Object> frame(ScreenFrame frame) {
        if (frame.merchant().isEmpty()) return ChestPreviewTopics.frame(frame);
        List<Object> offers = new ArrayList<>();
        for (ScreenFrame.Offer offer : frame.merchant().get().offers())
            offers.add(map("costA", HoloPreviewTopics.itemJson(offer.costA()), "costB", offer.costB().map(HoloPreviewTopics::itemJson), "result", HoloPreviewTopics.itemJson(offer.result()), "uses", offer.uses(), "maxUses", offer.maxUses()));
        return map("title", frame.title(), "offers", offers);
    }
}

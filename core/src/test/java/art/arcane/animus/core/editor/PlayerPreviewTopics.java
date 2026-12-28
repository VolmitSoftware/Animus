package art.arcane.animus.core.editor;

import art.arcane.animus.core.behavior.builtin.BehaviorPlatform.ChoiceOption;
import art.arcane.animus.core.behavior.builtin.DialogueFormat;
import art.arcane.animus.core.npc.BossBarSettings;
import art.arcane.animus.core.npc.NpcDefinition;
import art.arcane.animus.core.npc.ViewerFilter;
import art.arcane.animus.core.presentation.NpcBossBars;
import art.arcane.animus.core.presentation.SpeechBubble;
import art.arcane.animus.core.schedule.SchedulePlan;
import art.arcane.animus.core.schedule.ScheduleSettings;
import art.arcane.animus.core.text.TextPart;
import art.arcane.animus.core.virtual.Hitbox;
import art.arcane.animus.core.virtual.Vec3;
import art.arcane.animus.core.virtual.ViewerSession;
import art.arcane.animus.core.virtual.VirtualNpcState;
import art.arcane.animus.core.virtual.WorldPosition;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.OptionalInt;
import java.util.Set;
import java.util.UUID;
import static art.arcane.animus.core.editor.PreviewCases.map;

/** The cases of {@code speech}, {@code reach}, {@code viewers} and {@code schedule}: what passes between an NPC and a player, and its day. */
final class PlayerPreviewTopics {
    private PlayerPreviewTopics() {}

    static PreviewCases speech() {
        PreviewCases cases = new PreviewCases();
        for (String speaker : List.of("Greeter", "&6Mayor", "<bold>Smith", "")) for (String text : List.of("Welcome to the plaza", "&aGreen &lthen bold", ""))
            cases.add("\"" + speaker + "\" says \"" + text + "\"", map("do", "line", "speaker", speaker, "text", text), map("line", DialogueFormat.speech(speaker, text)));
        answers(cases, "a yes and a no", option("yes", "Yes, please"), option("no", "No"));
        answers(cases, "a no alone", option("no", "No"));
        answers(cases, "a goodbye in capitals", option("ask", "Ask"), option("GOODBYE", "Goodbye"));
        answers(cases, "seven plain answers", option("a", "A"), option("b", "B"), option("c", "C"), option("d", "D"), option("e", "E"), option("f", "F"), option("g", "G"));
        answers(cases, "colours of their own", styled("yes", "Named", "gold", null, null), styled("b", "Code", "c", null, null), styled("c", "Hex", "#12AbEf", null, null), styled("d", "Unknown", "mauve", null, null), styled("e", "A format", "bold", null, null));
        answers(cases, "styles", styled("a", "Bold", null, null, "bold"), styled("b", "Italic", null, null, "italic"), styled("c", "Underlined", null, null, "underlined"), styled("d", "Plain", null, null, "plain"));
        answers(cases, "tooltips", styled("a", "&cRed &lbold", null, null, null), styled("b", "Own", null, "&7Costs 5", null), styled("c", "Spaces", " Red ", "", null));
        for (int length : new int[]{0, 5, 255, 256, 257}) {
            String text = "0123456789".repeat(26).substring(0, length);
            cases.add("a bubble of " + length + " characters", map("do", "cut", "text", text), map("text", SpeechBubble.cut(text)));
        }
        for (int ticks : new int[]{-3, 0, 1, 40}) for (int after : new int[]{0, 1, 2, 39, 40, 41})
            cases.add("a bubble of " + ticks + " ticks after " + after, map("do", "over", "ticks", ticks, "from", 100, "tick", 100 + after), map("over", SpeechBubble.said("x", ticks, 100).over(100 + after)));
        return cases;
    }
    private static ChoiceOption option(String id, String text) { return new ChoiceOption(id, text); }
    private static ChoiceOption styled(String id, String text, String colour, String hover, String style) { return new ChoiceOption(id, text, Optional.ofNullable(colour), Optional.ofNullable(hover), Optional.ofNullable(style)); }
    private static void answers(PreviewCases cases, String name, ChoiceOption... options) {
        List<Object> in = new ArrayList<>(), out = new ArrayList<>();
        for (ChoiceOption option : options) in.add(map("id", option.id(), "text", option.text(), "color", option.colour().orElse(null), "hover", option.hover().orElse(null), "style", option.style().orElse(null)));
        for (TextPart part : DialogueFormat.buttons("animus", "t", List.of(options)))
            out.add(map("text", part.text(), "answer", part.command().map((String command) -> command.substring("/animus choice t ".length())).orElse(null), "hover", part.hover().orElse(null)));
        cases.add(name, map("do", "answers", "options", in), map("parts", out));
    }

    private static final ViewerSession.Limits LIMITS = PluginNumbers.of("runtime.PersistedNpcService", "VIEWER_LIMITS");

    static PreviewCases reach() {
        PreviewCases cases = new PreviewCases();
        Vec3 eye = new Vec3(0, 65.62, 0), ahead = new Vec3(0, 0, 1);
        double[][] rays = {{0, 65.62, 0, 0, 0, 1}, {0, 65.62, 0, 0, 0, 3}, {0, 65.62, 0, 0, 0, -1}, {0, 65.62, 0, .1, -.2, 1}, {.3, 65.62, 0, 0, 0, 1}, {.31, 65.62, 0, 0, 0, 1}, {0, 66.2, 0, 0, 0, 1}, {0, 66.2, 0, 0, -.2, 1},
                {0, 65, 3, 0, 0, 1}, {0, 70, 3, 0, -1, 0}, {0, 70.4, 3, 0, -1, 0}, {2, 65, 3, -1, 0, 0}, {-2, 65, 3, 1, 0, 0}};
        for (double[] ray : rays) for (double reach : new double[]{LIMITS.maximumReach(), 2.7, 0}) {
            Vec3 from = new Vec3(ray[0], ray[1], ray[2]), direction = new Vec3(ray[3], ray[4], ray[5]);
            Hitbox box = new Hitbox(new Vec3(-.3, 64, 2.7), new Vec3(.3, 65.8, 3.3));
            cases.add("a ray from " + from + " along " + direction + " at " + reach, map("do", "ray", "from", from, "along", direction, "min", box.min(), "max", box.max(), "reach", reach), map("distance", box.rayDistance(from, direction, reach)));
        }
        press(cases, "an NPC ahead", List.of(body(0, 3, 20, true)), new double[][]{{0}}, eye, ahead, true);
        press(cases, "one too far", List.of(body(0, 5, 20, true)), new double[][]{{0}}, eye, ahead, true);
        press(cases, "one behind a wall", List.of(body(0, 3, 20, true)), new double[][]{{0}}, eye, ahead, false);
        press(cases, "one that is dead", List.of(body(0, 3, 0, true)), new double[][]{{0}}, eye, ahead, true);
        press(cases, "looking nowhere", List.of(body(0, 3, 20, true)), new double[][]{{0}}, eye, Vec3.ZERO, true);
        press(cases, "presses close together", List.of(body(0, 3, 20, true)), new double[][]{{0}, {1}, {2}, {3}, {4}}, eye, ahead, true);
        press(cases, "a miss counts as a press", List.of(body(0, 3, 20, true)), new double[][]{{0}, {1}}, eye, new Vec3(1, 0, 0), true);
        aim(cases, "the nearest of three", List.of(body(0, 4, 20, true), body(0, 2.5, 20, true), body(0, 3.2, 20, true)), eye, ahead);
        aim(cases, "past a dead one", List.of(body(0, 4, 20, true), body(0, 2.5, 0, true)), eye, ahead);
        aim(cases, "beside them", List.of(body(2, 4, 20, true), body(0, 6, 20, true)), eye, ahead);
        aim(cases, "nowhere", List.of(body(0, 2.5, 20, true)), eye, Vec3.ZERO);
        return cases;
    }
    private static VirtualNpcState.Snapshot body(double x, double z, double health, boolean spawned) {
        VirtualNpcState state = new VirtualNpcState(UUID.randomUUID(), new WorldPosition("world", new Vec3(x, 64, z)), .6, 1.8, 20);
        if (spawned) state.spawn();
        return health < 20 ? state.damage(20 - health) : state.snapshot();
    }
    private static List<Object> bodies(List<VirtualNpcState.Snapshot> bodies) {
        return bodies.stream().map((VirtualNpcState.Snapshot body) -> (Object) map("min", body.bounds().min(), "max", body.bounds().max(), "alive", body.active() && body.health() > 0)).toList();
    }
    private static ViewerSession session(UUID viewer, UUID id, List<VirtualNpcState.Snapshot> bodies) {
        ViewerSession session = new ViewerSession(viewer, id, LIMITS);
        for (int at = 0; at < bodies.size(); at++) {
            // A dead body leaves the world a moment later, so it is shown while it still lived.
            session.bind(at + 1, alive(bodies.get(at)));
            if (bodies.get(at).health() == 0) session.updateSnapshot(at + 1, bodies.get(at));
        }
        return session;
    }
    private static VirtualNpcState.Snapshot alive(VirtualNpcState.Snapshot body) {
        if (body.health() > 0) return body;
        VirtualNpcState state = new VirtualNpcState(body.npcId(), body.position(), .6, 1.8, 20);
        state.spawn();
        return state.snapshot();
    }
    private static void press(PreviewCases cases, String name, List<VirtualNpcState.Snapshot> bodies, double[][] ticks, Vec3 eye, Vec3 along, boolean clear) {
        UUID viewer = UUID.randomUUID(), id = UUID.randomUUID();
        ViewerSession session = session(viewer, id, bodies);
        List<Object> out = new ArrayList<>();
        for (double[] tick : ticks) {
            ViewerSession.Validation validation = session.validate(new ViewerSession.Request(viewer, id, 1, new WorldPosition("world", eye), along, (long) (tick[0] * 50_000_000)), (WorldPosition from, Vec3 to, double distance) -> clear);
            out.add(map("refused", validation.accepted() ? null : validation.rejection(), "at", validation.accepted() ? validation.hitPoint() : null));
        }
        cases.add("pressing " + name, map("do", "press", "body", bodies(bodies).getFirst(), "from", eye, "along", along, "ticks", java.util.Arrays.stream(ticks).map((double[] tick) -> tick[0]).toList(), "clear", clear), map("presses", out));
    }
    private static void aim(PreviewCases cases, String name, List<VirtualNpcState.Snapshot> bodies, Vec3 eye, Vec3 along) {
        OptionalInt aimed = session(UUID.randomUUID(), UUID.randomUUID(), bodies).aim(new WorldPosition("world", eye), along, (VirtualNpcState.Snapshot npc) -> ViewerSession.HitShape.BOUNDS);
        cases.add("aiming at " + name, map("do", "aim", "bodies", bodies(bodies), "from", eye, "along", along), map("aimed", aimed.isPresent() ? aimed.getAsInt() - 1 : null));
    }

    private static final UUID ANNA = new UUID(0, 1), BEN = new UUID(0, 2);

    static PreviewCases viewers() {
        PreviewCases cases = new PreviewCases();
        String listed = "\"players\":[\"" + ANNA + "\"]", grouped = "\"groups\":[\"vip\",\"staff\"]", held = "\"permissions\":[\"town.see\"]";
        for (String mode : List.of("", "\"mode\":\"deny\",", "\"mode\":\"allow\",")) for (String lists : List.of(listed, grouped, held, listed + "," + grouped + "," + held))
            for (Set<String> nodes : List.of(Set.<String>of(), Set.of("group.staff"), Set.of("town.see"), Set.of("group.vip", "town.see"))) for (UUID player : List.of(ANNA, BEN))
                hides(cases, "{" + mode + lists + "}", player, nodes, false, 5);
        hides(cases, "{\"mode\":\"deny\",\"permissions\":[\"town.see\"]}", BEN, Set.of(), true, 5);
        hides(cases, "{\"mode\":\"allow\",\"permissions\":[\"town.see\"],\"groups\":[\"vip\"]}", BEN, Set.of(), true, 5);
        for (double distance : new double[]{9.9, 10, 10.1}) hides(cases, "{\"mode\":\"deny\"," + listed + ",\"range\":10}", ANNA, Set.of(), false, distance);
        hides(cases, "{\"mode\":\"allow\"}", BEN, Set.of(), false, 5);
        hides(cases, "{\"mode\":\"deny\"}", BEN, Set.of(), false, 5);
        hides(cases, null, BEN, Set.of(), false, 5);

        for (double distance : new double[]{0, 31.9, 32, 32.1}) bar(cases, "{\"range\":32}", null, distance, Set.of(), 10);
        for (double distance : new double[]{64, 64.1}) bar(cases, "{}", null, distance, Set.of(), 10);
        bar(cases, "{\"permission\":\"boss.see\"}", null, 5, Set.of(), 10);
        bar(cases, "{\"permission\":\"boss.see\"}", null, 5, Set.of("boss.see"), 10);
        bar(cases, "{}", "{" + listed + "}", 5, Set.of(), 10);
        bar(cases, "{}", "{" + listed + ",\"range\":4}", 5, Set.of(), 10);
        bar(cases, "{\"title\":\"&cThe King\",\"progress\":0.25}", null, 5, Set.of(), 10);
        for (double health : new double[]{0, 7, 20, 30}) bar(cases, "{\"progress\":\"health\"}", null, 5, Set.of(), health);
        return cases;
    }
    private static void hides(PreviewCases cases, String viewers, UUID player, Set<String> nodes, boolean operator, double distance) {
        JsonObject npc = new JsonObject();
        if (viewers != null) npc.add("viewers", JsonParser.parseString(viewers));
        boolean hides = ViewerFilter.of(npc).hides(player, distance, (String node) -> operator || nodes.contains(node), nodes::contains);
        cases.add((viewers == null ? "no filter" : viewers) + " for " + (player == ANNA ? "Anna" : "Ben") + " with " + new java.util.TreeSet<>(nodes) + (operator ? ", an operator," : "") + " at " + distance,
                map("do", "hides", "viewers", viewers == null ? null : JsonParser.parseString(viewers), "player", player, "nodes", nodes.stream().sorted().toList(), "operator", operator, "distance", distance), map("hides", hides));
    }
    private static void bar(PreviewCases cases, String bossBar, String viewers, double distance, Set<String> nodes, double health) {
        NpcDefinition npc;
        try {
            npc = NpcDefinition.parse("{\"schemaVersion\":2,\"revision\":1,\"uuid\":\"00000000-0000-4000-8000-000000000009\",\"id\":\"king\",\"group\":\"\",\"name\":\"&6King\",\"type\":\"minecraft:zombie\",\"spawned\":true,"
                    + "\"position\":{\"world\":\"world\",\"x\":0,\"y\":64,\"z\":0,\"yaw\":0,\"pitch\":0},\"bossBar\":" + bossBar + (viewers == null ? "" : ",\"viewers\":" + viewers) + "}");
        } catch (IOException failure) { throw new UncheckedIOException(failure); }
        Bars host = new Bars(new Vec3(0, 64, distance), nodes);
        new NpcBossBars<>(host).update(List.of(npc), (UUID ignored) -> Optional.of(new NpcBossBars.Active("world", new Vec3(0, 64, 0), health)));
        cases.add("the bar " + bossBar + (viewers == null ? "" : " with " + viewers) + " at " + distance + " with " + nodes + " and health " + health,
                map("do", "bar", "npc", npc.json(), "player", ANNA, "nodes", nodes.stream().sorted().toList(), "distance", distance, "health", health, "maximum", 20),
                map("title", host.title, "fill", host.fill, "shown", !host.shown.isEmpty()));
    }
    private static final class Bars implements NpcBossBars.Host<UUID>, NpcBossBars.Bar<UUID> {
        private final Vec3 at; private final Set<String> nodes;
        final Set<UUID> shown = new HashSet<>();
        String title; double fill;
        Bars(Vec3 at, Set<String> nodes) { this.at = at; this.nodes = nodes; }
        @Override public NpcBossBars.Bar<UUID> create(BossBarSettings settings) { return this; }
        @Override public List<UUID> players(String world) { return List.of(ANNA); }
        @Override public UUID id(UUID player) { return player; }
        @Override public Vec3 position(UUID player) { return at; }
        @Override public boolean permitted(UUID player, String node) { return nodes.contains(node); }
        @Override public boolean granted(UUID player, String node) { return nodes.contains(node); }
        @Override public void title(String text) { title = text; }
        @Override public void progress(double value) { fill = value; }
        @Override public void show(UUID player) { shown.add(player); }
        @Override public void hide(UUID player) { shown.remove(player); }
        @Override public Set<UUID> viewers() { return Set.copyOf(shown); }
        @Override public void close() {}
    }

    private static final String DAY = "[{\"time\":1000,\"x\":4,\"y\":64,\"z\":-3},{\"time\":6000,\"x\":10,\"y\":65,\"z\":2,\"chance\":30,\"weather\":\"clear\"},{\"time\":6000,\"x\":-6,\"y\":64,\"z\":2,\"chance\":70},"
            + "{\"time\":13000,\"x\":0,\"y\":70,\"z\":0,\"weather\":\"storm\"},{\"time\":13000,\"x\":1,\"y\":70,\"z\":1,\"weather\":\"clear\"}]";

    static PreviewCases schedule() {
        PreviewCases cases = new PreviewCases();
        for (boolean storm : new boolean[]{false, true}) {
            for (long time : new long[]{0, 999, 1000, 5999, 6000, 12999, 13000, 23999, 24000, 25000, 30000, -1})
                slot(cases, "the day at " + time + (storm ? " in a storm" : ""), DAY, time, storm);
            slot(cases, "only for clear weather" + (storm ? " in a storm" : ""), "[{\"time\":1000,\"x\":4,\"y\":64,\"z\":-3,\"weather\":\"clear\"}]", 2000, storm);
        }
        List<ScheduleSettings.Location> day = locations(DAY);
        for (double draw : new double[]{0, .29, .3, .31, .99}) {
            ListedRandom random = new ListedRandom(draw);
            cases.add("one of two at " + draw, map("do", "pick", "locations", JsonParser.parseString(DAY), "from", List.of(1, 2), "draws", random.draws()), map("picked", SchedulePlan.pick(day, List.of(1, 2), random)));
        }
        ListedRandom none = new ListedRandom();
        cases.add("one of one", map("do", "pick", "locations", JsonParser.parseString(DAY), "from", List.of(3), "draws", none.draws()), map("picked", SchedulePlan.pick(day, List.of(3), none)));
        String halves = "[{\"time\":0,\"x\":0,\"y\":64,\"z\":0},{\"time\":0,\"x\":1,\"y\":64,\"z\":0,\"chance\":50}]";
        for (double draw : new double[]{.3, .6, .7, .9}) {
            ListedRandom random = new ListedRandom(draw);
            int picked = SchedulePlan.pick(locations(halves), List.of(0, 1), random);
            cases.add("one without a chance, one with half, at " + draw, map("do", "pick", "locations", JsonParser.parseString(halves), "from", List.of(0, 1), "draws", random.draws()), map("picked", picked));
        }
        cases.add("one of none", map("do", "pick", "locations", JsonParser.parseString(DAY), "from", List.of(), "draws", none.draws()), () -> map("picked", SchedulePlan.pick(day, List.of(), none)));
        String round = "{\"time\":0,\"x\":4,\"y\":64,\"z\":-3,\"wander\":{\"radius\":5,\"waitSeconds\":[2,6]}}", area = "{\"time\":0,\"x\":4,\"y\":64,\"z\":-3,\"wander\":{\"area\":[-2,66,1,7,70,-4]}}",
                low = "{\"time\":0,\"x\":4,\"y\":80,\"z\":-3,\"wander\":{\"area\":[-2,66,1,7,70,-4]}}";
        wander(cases, "around a place", round, .5, .5);
        wander(cases, "to the edge of its circle", round, .999, .5);
        wander(cases, "after two draws in the corners", round, 0., 0., .99, .99, .2, .6);
        wander(cases, "home after eight draws in the corners", round, 0., 0., 0., 0., 0., 0., 0., 0., 0., 0., 0., 0., 0., 0., 0., 0.);
        for (double draw : new double[]{0, .5, .999}) wander(cases, "inside an area at " + draw, area, draw, draw);
        wander(cases, "inside an area under the place", low, .5, .5);
        for (double draw : new double[]{0, .5, .999}) {
            ListedRandom random = new ListedRandom(draw);
            cases.add("waiting at " + draw, map("do", "wait", "seconds", List.of(2, 6), "draws", random.draws()), map("wait", new ScheduleSettings.Seconds(2, 6).draw(random)));
        }
        cases.add("waiting the same each time", map("do", "wait", "seconds", List.of(4, 4), "draws", List.of()), map("wait", new ScheduleSettings.Seconds(4, 4).draw(new ListedRandom())));
        for (double[] look : new double[][]{{0, 0}, {90, 0}, {-45, 30}, {200, -60}, {10, 90}})
            cases.add("looking to " + look[0] + " " + look[1], map("do", "facing", "from", new Vec3(1, 65.6, 2), "yaw", look[0], "pitch", look[1]), map("at", SchedulePlan.facing(new Vec3(1, 65.6, 2), look[0], look[1], PluginNumbers.<Double>of("schedule.ScheduleService", "LOOK_DISTANCE"))));
        for (String seconds : new String[]{null, "0", "3", "[2,6]"}) {
            ListedRandom random = new ListedRandom(.5);
            ScheduleSettings.Location place = locations("[{\"time\":0,\"x\":4,\"y\":64,\"z\":-3" + (seconds == null || seconds.equals("0") ? "" : ",\"staySeconds\":" + seconds)
                    + ",\"wander\":{\"radius\":5" + (seconds == null ? "" : ",\"waitSeconds\":" + seconds) + "}}]").getFirst();
            cases.add("resting " + (seconds == null ? "as nothing is said" : seconds + " seconds"), map("do", "rest", "stay", seconds == null || seconds.equals("0") ? null : JsonParser.parseString(seconds),
                    "wait", seconds == null ? null : JsonParser.parseString(seconds), "draws", random.draws()), map("wait", place.wander().orElseThrow().pause().draw(random), "stay", place.stay().map((ScheduleSettings.Seconds stay) -> stay.draw(new ListedRandom(.5)))));
        }
        return cases;
    }
    private static List<ScheduleSettings.Location> locations(String locations) {
        return ScheduleSettings.parse(JsonParser.parseString("{\"type\":\"minecraft:villager\",\"modules\":{\"animus:schedule\":{\"locations\":" + locations + "}}}").getAsJsonObject()).orElseThrow().locations();
    }
    private static void slot(PreviewCases cases, String name, String locations, long time, boolean storm) {
        List<ScheduleSettings.Location> day = locations(locations);
        OptionalInt slot = SchedulePlan.slot(day, time, storm);
        cases.add(name, map("do", "slot", "locations", JsonParser.parseString(locations), "time", time, "storm", storm), map("slot", slot.isPresent() ? slot.getAsInt() : null, "places", slot.isPresent() ? SchedulePlan.candidates(day, slot.getAsInt(), storm) : List.of()));
    }
    private static void wander(PreviewCases cases, String name, String location, Double... draws) {
        ScheduleSettings.Location place = locations("[" + location + "]").getFirst();
        ListedRandom random = new ListedRandom(draws);
        Vec3 at = SchedulePlan.wander(place, place.wander().orElseThrow(), random);
        cases.add("wandering " + name, map("do", "wander", "location", JsonParser.parseString(location), "draws", random.draws()), map("at", at, "goal", SchedulePlan.goal(place), "used", random.used()));
    }
}

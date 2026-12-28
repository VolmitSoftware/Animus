package art.arcane.animus.core.quest;

import art.arcane.animus.core.behavior.BehaviorExpression;
import art.arcane.animus.core.editor.PreviewCases;
import com.google.gson.JsonParser;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import static art.arcane.animus.core.editor.PreviewCases.map;

/** The cases of {@code quest-marks}: which NPC carries a mark for a player and which quest the player may take. */
public final class QuestPreviewTopics {
    private QuestPreviewTopics() {}

    private static final String STAGES = "\"stages\":[{\"description\":\"Ask\",\"objectives\":[{\"type\":\"talk\",\"npc\":\"farmer\"}]},"
            + "{\"description\":\"Fetch\",\"order\":\"%s\",\"objectives\":[{\"type\":\"bring\",\"npc\":\"healer\",\"item\":{\"id\":\"minecraft:wheat\"},\"amount\":3},{\"type\":\"kill\",\"npc\":\"bandit\"},{\"type\":\"talk\",\"npc\":\"mayor\"}]}]";
    private static final String HERBS = quest("herbs", "\"givers\":[\"healer\"],\"turnIn\":\"healer\"," + STAGES.formatted("any")),
            ROW = quest("row", "\"givers\":[\"healer\",\"mayor\"]," + STAGES.formatted("ordered")),
            AFTER = quest("after", "\"givers\":[\"mayor\"],\"requirements\":{\"quests\":[\"town:herbs\"]}," + STAGES.formatted("any"));

    private static String quest(String name, String rest) { return "{\"schemaVersion\":1,\"revision\":1,\"id\":\"town:" + name + "\",\"title\":\"&6" + name + "\"," + rest + "}"; }
    private static QuestDocument parse(String quest) {
        QuestDocument.Result result = QuestDocument.parse(JsonParser.parseString(quest).getAsJsonObject().get("id").getAsString(), quest);
        return result.quest().orElseThrow(() -> new IllegalStateException(result.problems().toString()));
    }

    /** A player's quests as the case writes them. */
    private static final class Player {
        final QuestRecord record = new QuestRecord();
        final Map<String, Object> active = new LinkedHashMap<>(), finished = new LinkedHashMap<>();
        Player on(String quest, int stage, boolean ready, int... progress) {
            record.put("town:" + quest, new QuestRecord.Active(stage, progress, 0, ready, stage + 1));
            active.put("town:" + quest, map("stage", stage, "progress", progress, "ready", ready));
            return this;
        }
        Player did(String quest, long at) {
            record.finish("town:" + quest, at, 3);
            finished.put("town:" + quest, at);
            return this;
        }
    }

    public static PreviewCases marks() {
        PreviewCases cases = new PreviewCases();
        marks(cases, "a new player", new Player(), true);
        marks(cases, "a player who may take no quests", new Player(), false);
        marks(cases, "on the first stage", new Player().on("herbs", 0, false, 0), true);
        marks(cases, "on the first stage without the right to more", new Player().on("herbs", 0, false, 0), false);
        marks(cases, "on the second stage", new Player().on("herbs", 1, false, 0, 0, 0), true);
        marks(cases, "with the wheat brought", new Player().on("herbs", 1, false, 3, 0, 0), true);
        marks(cases, "with two of three brought", new Player().on("herbs", 1, false, 2, 1, 1), true);
        marks(cases, "with less counted than there is", new Player().on("herbs", 1, false), true);
        marks(cases, "ready to turn in", new Player().on("herbs", 1, true, 3, 1, 1), true);
        marks(cases, "ready where nobody takes it", new Player().on("row", 1, true, 3, 1, 1), true);
        marks(cases, "in order, the wheat first", new Player().on("row", 1, false, 0, 0, 0), true);
        marks(cases, "in order, then the bandit", new Player().on("row", 1, false, 3, 0, 0), true);
        marks(cases, "in order, then the mayor", new Player().on("row", 1, false, 3, 1, 0), true);
        marks(cases, "past the last stage", new Player().on("row", 2, false), true);
        marks(cases, "on a quest that is gone", new Player().on("gone", 0, false, 0), true);
        marks(cases, "with the herbs done", new Player().did("herbs", 0), true);
        marks(cases, "with everything done or running", new Player().did("herbs", 0).on("row", 0, false, 0).on("after", 0, false, 1), true);

        Instant night = Instant.parse("2026-11-09T20:00:00Z"), later = Instant.parse("2026-11-10T00:00:00Z");
        String once = "{\"mode\":\"never\"}", cooldown = "{\"mode\":\"cooldown\",\"seconds\":4000}", daily = "{\"mode\":\"daily\"}";
        for (String repeat : List.of(once, cooldown, daily)) for (long after : new long[]{0, 60, 399, 400, 3999, 4000, 14_399, 14_400}) {
            Instant now = night.plusSeconds(after);
            refusal(cases, repeat + " " + after + " s after", "\"repeat\":" + repeat + ",", new Player().did("quest", night.toEpochMilli()), now, Set.of(), true);
        }
        refusal(cases, "daily after midnight", "\"repeat\":" + daily + ",", new Player().did("quest", night.toEpochMilli()), later.plusSeconds(1), Set.of(), true);
        refusal(cases, "one already taken", "", new Player().on("quest", 0, false, 0), night, Set.of(), true);
        refusal(cases, "a new one", "", new Player(), night, Set.of(), true);
        String permission = "\"requirements\":{\"permission\":\"town.quests\"},", before = "\"requirements\":{\"quests\":[\"town:herbs\",\"town:row\"]},", condition = "\"requirements\":{\"condition\":\"flag('player', 'met')\"},";
        refusal(cases, "without the permission", permission, new Player(), night, Set.of(), true);
        refusal(cases, "with the permission", permission, new Player(), night, Set.of("town.quests"), true);
        refusal(cases, "before another", before, new Player(), night, Set.of(), true);
        refusal(cases, "after one of two", before, new Player().did("herbs", 0), night, Set.of(), true);
        refusal(cases, "after both", before, new Player().did("herbs", 0).did("row", 0), night, Set.of(), true);
        refusal(cases, "against its condition", condition, new Player(), night, Set.of(), false);
        refusal(cases, "with its condition", condition, new Player(), night, Set.of(), true);
        for (long seconds : new long[]{-5, 0, 1, 59, 60, 61, 3599, 3600, 3661, 86_399, 86_400, 180_000}) cases.add(seconds + " seconds in words", map("do", "duration", "seconds", seconds), map("words", QuestRules.duration(seconds)));
        return cases;
    }

    private static void marks(PreviewCases cases, String name, Player player, boolean takes) {
        Map<String, QuestDocument> quests = new LinkedHashMap<>();
        for (String quest : List.of(HERBS, ROW, AFTER)) quests.put(parse(quest).id(), parse(quest));
        List<String> tasks = QuestRules.tasks(player.record.active(), (String id) -> Optional.ofNullable(quests.get(id)));
        Map<String, Object> marks = new LinkedHashMap<>();
        for (String npc : List.of("healer", "farmer", "mayor", "bandit")) {
            List<QuestDocument> offered = quests.values().stream().filter((QuestDocument quest) -> takes && quest.givers().contains(npc)).toList();
            QuestRules.mark(npc, tasks, offered, (QuestDocument quest) -> QuestRules.refusal(quest, player.record, Instant.EPOCH, ZoneOffset.UTC, (String node) -> true, (String id) -> id, (BehaviorExpression expression) -> true).isEmpty())
                    .ifPresent((QuestRules.Mark mark) -> marks.put(npc, mark));
        }
        List<Object> written = new ArrayList<>();
        for (String quest : List.of(HERBS, ROW, AFTER)) written.add(JsonParser.parseString(quest));
        cases.add("marks " + name, map("do", "marks", "quests", written, "active", player.active, "finished", player.finished, "takes", takes), map("marks", marks));
    }
    private static void refusal(PreviewCases cases, String name, String extra, Player player, Instant now, Set<String> nodes, boolean holds) {
        String quest = quest("quest", "\"givers\":[\"healer\"]," + extra + STAGES.formatted("any"));
        cases.add("taking " + name, map("do", "refusal", "quest", JsonParser.parseString(quest), "active", player.active, "finished", player.finished, "now", now.toEpochMilli(), "nodes", nodes.stream().sorted().toList(), "holds", holds),
                map("refusal", QuestRules.refusal(parse(quest), player.record, now, ZoneOffset.UTC, nodes::contains, (String id) -> "&6" + id, (BehaviorExpression condition) -> holds).orElse(null)));
    }
}

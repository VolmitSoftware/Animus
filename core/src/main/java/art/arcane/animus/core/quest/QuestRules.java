package art.arcane.animus.core.quest;

import art.arcane.animus.core.behavior.BehaviorExpression;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.function.Function;
import java.util.function.Predicate;

/** The platform-free rules of a quest: which objectives count now, when a stage is done and when a quest repeats. */
public final class QuestRules {
    private QuestRules() {}

    /** The objectives of the active stage that count progress now: the first unfinished one of an ordered stage, else every unfinished one. */
    public static List<Integer> open(QuestDocument.Stage stage, QuestRecord.Active active) {
        List<Integer> open = new ArrayList<>();
        for (int index = 0; index < stage.objectives().size(); index++) {
            if (active.count(index) >= stage.objectives().get(index).amount()) continue;
            open.add(index);
            if (stage.ordered()) break;
        }
        return open;
    }

    public static boolean done(QuestDocument.Stage stage, QuestRecord.Active active) { return open(stage, active).isEmpty(); }

    /** The active stage, or empty when the stage index is past the quest's stages (its file lost stages since). */
    public static Optional<QuestDocument.Stage> stage(QuestDocument quest, QuestRecord.Active active) {
        return active.stage() < quest.stages().size() ? Optional.of(quest.stages().get(active.stage())) : Optional.empty();
    }

    /**
     * When the quest may be taken again, after {@code finished}: never for a one-time quest, otherwise the cooldown's end
     * or the next local midnight. Empty when it may be taken now.
     */
    public static Optional<Instant> waitUntil(QuestDocument quest, Optional<QuestRecord.Finished> finished, Instant now, ZoneId zone) {
        if (finished.isEmpty()) return Optional.empty();
        Instant last = Instant.ofEpochMilli(finished.get().last());
        Instant next = switch (quest.repeat().mode()) {
            case NEVER -> Instant.MAX;
            case COOLDOWN -> last.plusSeconds(quest.repeat().seconds());
            case DAILY -> LocalDate.ofInstant(last, zone).plusDays(1).atStartOfDay(zone).toInstant();
        };
        return now.isBefore(next) ? Optional.of(next) : Optional.empty();
    }

    /**
     * Why a player may not take {@code quest} now. {@code permitted} answers permission nodes, {@code title} names another
     * quest and {@code holds} decides the quest's own condition.
     */
    public static Optional<String> refusal(QuestDocument quest, QuestRecord record, Instant now, ZoneId zone, Predicate<String> permitted,
                                           Function<String, String> title, Predicate<BehaviorExpression> holds) {
        if (record.active(quest.id()).isPresent()) return Optional.of("You are already on this quest.");
        Optional<Instant> wait = waitUntil(quest, record.finished(quest.id()), now, zone);
        if (wait.isPresent()) return Optional.of(wait.get().equals(Instant.MAX) ? "You have finished this quest."
                : "You can take this quest again in " + duration(now.until(wait.get(), java.time.temporal.ChronoUnit.SECONDS)) + ".");
        QuestDocument.Requirements needs = quest.requirements();
        if (needs.permission().isPresent() && !permitted.test(needs.permission().get())) return Optional.of("You may not take this quest.");
        for (String before : needs.quests())
            if (record.finished(before).isEmpty()) return Optional.of("Finish " + title.apply(before) + "&r first.");
        if (needs.condition().isPresent() && !holds.test(needs.condition().get())) return Optional.of("You are not ready for this quest yet.");
        return Optional.empty();
    }

    /** The NPCs with something to do now for a player with {@code active} quests: talk, bring or turn in. */
    public static List<String> tasks(Map<String, QuestRecord.Active> active, Function<String, Optional<QuestDocument>> quests) {
        List<String> npcs = new ArrayList<>();
        for (Map.Entry<String, QuestRecord.Active> entry : active.entrySet()) {
            Optional<QuestDocument> quest = quests.apply(entry.getKey());
            if (quest.isEmpty()) continue;
            if (entry.getValue().ready()) { quest.get().turnIn().ifPresent(npcs::add); continue; }
            Optional<QuestDocument.Stage> stage = stage(quest.get(), entry.getValue());
            if (stage.isEmpty()) continue;
            for (int index : open(stage.get(), entry.getValue())) {
                QuestDocument.Objective objective = stage.get().objectives().get(index);
                if (objective.type() == QuestDocument.Type.TALK || objective.type() == QuestDocument.Type.BRING) objective.npc().ifPresent(npcs::add);
            }
        }
        return npcs;
    }

    /** What floats over an NPC for one player. */
    public enum Mark { OFFER, TASK }

    /** The mark over {@code npc}: something to do there beats a quest of {@code offered} the player {@code takes}. */
    public static Optional<Mark> mark(String npc, List<String> tasks, List<QuestDocument> offered, Predicate<QuestDocument> takes) {
        if (tasks.contains(npc)) return Optional.of(Mark.TASK);
        return offered.stream().anyMatch(takes) ? Optional.of(Mark.OFFER) : Optional.empty();
    }

    /** {@code 1h 5m}, {@code 3m 10s} or {@code 20s}: the time left, for messages and the journal. */
    public static String duration(long seconds) {
        long left = Math.max(1, seconds);
        long days = left / 86_400, hours = left % 86_400 / 3600, minutes = left % 3600 / 60, rest = left % 60;
        if (days > 0) return days + "d " + hours + "h";
        if (hours > 0) return hours + "h " + minutes + "m";
        if (minutes > 0) return minutes + "m " + rest + "s";
        return rest + "s";
    }
}

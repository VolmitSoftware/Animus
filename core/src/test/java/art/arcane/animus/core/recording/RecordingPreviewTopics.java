package art.arcane.animus.core.recording;

import static art.arcane.animus.core.editor.PreviewCases.map;

import art.arcane.animus.core.editor.PreviewCases;
import art.arcane.animus.core.npc.NpcItem;
import art.arcane.animus.core.npc.NpcPose;
import art.arcane.animus.core.presentation.BodyLook;
import art.arcane.animus.core.runtime.RecordingSteps;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import java.io.IOException;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Optional;

/** Recordings played tick by tick: where the cursor goes, the pose there and the events that come due. */
public final class RecordingPreviewTopics {
    private RecordingPreviewTopics() {}

    private static final String EVENTS = """
            {"tick":0,"type":"equipment","slot":"main_hand","item":{"id":"minecraft:iron_sword"}},{"tick":0,"type":"swing"},
            {"tick":2,"type":"equipment","slot":"main_hand","item":{"id":"iron_axe"}},{"tick":2,"type":"swing"},
            {"tick":4,"type":"equipment","slot":"main_hand","item":null},{"tick":4,"type":"equipment","slot":"off_hand","item":{"id":"minecraft:shield"}},{"tick":4,"type":"use","x":1,"y":64,"z":-2,"block":"oak_door"},
            {"tick":6,"type":"equipment","slot":"head","item":{"id":"minecraft:pumpkin"}},{"tick":6,"type":"equipment","slot":"off_hand","item":null},
            {"tick":8,"type":"swing"}""";
    private static final String FRAMES = "[0,0,0,0,170,0,1],[2,1,0,0.5,-170,10,5],[4,3.004,1,0.996,-90.2,-45.26,34],[5,3,1,1,-271,0,8],[8,2,0.5,1,90,90,16]";

    private static String recording(int duration, String frames, String events, String details) {
        return "{\"schemaVersion\":1,\"revision\":1,\"id\":\"walk\",\"recordedBy\":\"8667ba71-b85a-4004-af54-457a9734eed7\",\"world\":\"world\","
                + "\"origin\":{\"x\":100.5,\"y\":64,\"z\":-20.25,\"yaw\":170,\"pitch\":0},\"sampleTicks\":1,\"durationTicks\":" + duration + details
                + ",\"frames\":[" + frames + "],\"events\":[" + events + "]}";
    }
    private static String plain(String details) { return recording(8, FRAMES, EVENTS, details); }

    private static RecordingDocument document(String source) {
        try { return RecordingDocument.parse(source, 1 << 20); }
        catch (IOException invalid) { throw new AssertionError(invalid.getMessage() + " in " + source, invalid); }
    }

    public static PreviewCases recordings() {
        PreviewCases cases = new PreviewCases();
        for (String mode : new String[]{"once", "loop", "pingpong"})
            for (double speed : new double[]{0.25, 0.33, 0.5, 1, 1.25, 2, 3.99, 4})
                plays(cases, mode + " at " + speed, plain(",\"speed\":" + speed), mode, 0, null, List.of(advance(speed < 1 ? 40 : 22)));
        for (String mode : new String[]{"once", "loop", "pingpong"}) for (int start : new int[]{3, 8})
            plays(cases, mode + " from " + start, plain(""), mode, start, null, List.of(advance(14)));
        plays(cases, "before the start", plain(""), "loop", -1, null, List.of());
        plays(cases, "after the end", plain(""), "loop", 9, null, List.of());
        for (int[] part : new int[][]{{0, 8}, {2, 6}, {7, 8}, {3, 3}, {-1, 4}, {5, 9}})
            plays(cases, "part " + part[0] + " to " + part[1], plain(""), "once", part[0], part[1], List.of(advance(10)));
        for (String mode : new String[]{"once", "loop", "pingpong"}) for (int ticks : new int[]{0, 1, 5, 8, 9, 16, 21, 40, -1})
            plays(cases, mode + " skips " + ticks, plain(",\"speed\":2"), mode, 1, null, List.of(advance(2), map("skip", ticks), advance(3)));
        plays(cases, "goes on elsewhere", plain(""), "pingpong", 0, null, List.of(advance(11), map("resume", true), advance(6)));
        plays(cases, "half a tick is lost elsewhere", plain(",\"speed\":1.5"), "loop", 0, null, List.of(advance(3), map("resume", true), advance(3)));
        plays(cases, "a part stays a part elsewhere", plain(""), "once", 2, 6, List.of(advance(1), map("resume", true), advance(6)));
        plays(cases, "one tick long", recording(1, "[0,0,0,0,0,0,1],[1,1,0,0,0,0,1]", "{\"tick\":0,\"type\":\"swing\"},{\"tick\":1,\"type\":\"swing\"}", ""), "pingpong", 0, null, List.of(advance(5)));
        plays(cases, "one tick long in a loop", recording(1, "[0,0,0,0,0,0,1],[1,1,0,0,0,0,1]", "{\"tick\":0,\"type\":\"swing\"},{\"tick\":1,\"type\":\"swing\"}", ""), "loop", 0, null, List.of(advance(5)));
        plays(cases, "more events than a tick runs", recording(4, "[0,0,0,0,0,0,1],[4,1,0,0,0,0,1]", swings(1, 11) + "," + swings(2, 7), ""), "once", 0, null, List.of(advance(8)));
        for (double[] yaws : new double[][]{{0, 180}, {0, -180}, {180, -180}, {0, 200}, {0, -200}, {-90, 271}, {350, -350}, {360, -360}, {179.5, 180.5}, {-179, 179}, {45.24, 45.26}})
            plays(cases, "yaw from " + yaws[0] + " to " + yaws[1], recording(4, "[0,0,0,0," + yaws[0] + ",0,1],[4,0,0,0," + yaws[1] + ",0,1]", "", ""), "once", 0, null, List.of(advance(4)));
        modes(cases);
        looks(cases);
        cases.add("numbers", map("do", "numbers"), map("eventsPerTick", RecordingPlayback.EVENTS_PER_CALL, "slowest", RecordingDocument.Details.MINIMUM_SPEED, "fastest", RecordingDocument.Details.MAXIMUM_SPEED,
                "walkIn", constant("RECORDING_WALK_SPEED"), "arrived", constant("ARRIVED"), "longestStep", RecordingSteps.MAXIMUM_STEP, "catchUpTicks", RecordingRun.CATCH_UP_TICKS,
                "flags", map("on ground", RecordingFrame.ON_GROUND, "sneaking", RecordingFrame.SNEAKING, "sprinting", RecordingFrame.SPRINTING, "swimming", RecordingFrame.SWIMMING, "gliding", RecordingFrame.GLIDING, "jumping", RecordingFrame.JUMPING)));
        return cases;
    }

    private static String swings(int tick, int count) { return String.join(",", java.util.Collections.nCopies(count, "{\"tick\":" + tick + ",\"type\":\"swing\"}")); }
    private static Map<String, Object> advance(int ticks) { return map("advance", ticks); }

    /** The walk to the first frame has its numbers in a class of the server. */
    private static double constant(String name) {
        try {
            java.lang.reflect.Field field = Class.forName("art.arcane.animus.core.runtime.RecordingPlayer").getDeclaredField(name);
            field.setAccessible(true);
            return field.getDouble(null);
        } catch (ReflectiveOperationException missing) { throw new AssertionError(missing); }
    }

    private static void plays(PreviewCases cases, String name, String source, String mode, int start, Integer end, List<Map<String, Object>> orders) {
        JsonObject written = JsonParser.parseString(source).getAsJsonObject();
        cases.add(name, map("do", "play", "recording", written, "mode", mode, "start", start, "end", end, "orders", orders), () -> {
            RecordingDocument document = document(source);
            Playback playing = Playback.parse(mode).orElseThrow();
            RecordingPlayback playback = end == null ? new RecordingPlayback(document, playing, start) : RecordingPlayback.segment(document, start, end);
            List<Object> ticks = new ArrayList<>(List.of(now(playback, List.of())));
            for (Map<String, Object> order : orders) {
                if (order.containsKey("skip")) playback.skip((int) order.get("skip"));
                else if (order.containsKey("resume")) playback = playback.resume(playback.state());
                else for (int i = 0; i < (int) order.get("advance"); i++) {
                    playback.advance();
                    ticks.add(now(playback, playback.due()));
                }
            }
            return ticks;
        });
    }

    private static Object now(RecordingPlayback playback, List<RecordingEvent> due) {
        RecordingPose pose = playback.pose();
        List<Object> events = new ArrayList<>();
        for (RecordingEvent event : due) events.add(switch (event) {
            case RecordingEvent.Swing swing -> map("tick", swing.tick(), "type", swing.type());
            case RecordingEvent.Equipment change -> map("tick", change.tick(), "type", change.type(), "slot", change.slot().key(), "item", change.item().map(NpcItem::id));
            case RecordingEvent.Use use -> map("tick", use.tick(), "type", use.type(), "block", use.block());
        });
        return map("at", playback.cursor(), "back", playback.direction() == RecordingPlayback.Direction.BACKWARD ? true : null,
                "pose", List.of(pose.x(), pose.y(), pose.z(), pose.yaw(), pose.pitch(), pose.flags()), "due", events.isEmpty() ? null : events, "finished", playback.finished() ? true : null);
    }

    private static void modes(PreviewCases cases) {
        for (String asked : new String[]{null, "once", "loop", "pingpong"}) for (String own : new String[]{null, "once", "loop", "pingpong"}) {
            String source = plain(own == null ? "" : ",\"playback\":\"" + own + "\"");
            cases.add("asked for " + asked + ", its own is " + own, map("do", "mode", "asked", asked, "own", own),
                    new RecordingSource("walk", Optional.ofNullable(asked).flatMap(Playback::parse)).mode(document(source)).key());
        }
    }

    private static void looks(PreviewCases cases) {
        for (int flags = 0; flags <= RecordingFrame.ALL_FLAGS; flags++) {
            look(cases, flags, NpcPose.STANDING, true);
            if (Integer.bitCount(flags) < 2) look(cases, flags, NpcPose.SITTING, false);
        }
        look(cases, RecordingFrame.SNEAKING | RecordingFrame.SPRINTING | RecordingFrame.GLIDING, NpcPose.SITTING, false);
        for (NpcPose declared : NpcPose.values())
            if (declared != NpcPose.STANDING) for (int flags : new int[]{0, RecordingFrame.SNEAKING, RecordingFrame.SWIMMING}) look(cases, flags, declared, true);
    }

    private static void look(PreviewCases cases, int flags, NpcPose declared, boolean player) {
        RecordingPose pose = new RecordingPose(0, 0, 0, 0, 0, flags);
        int motion = RecordingSteps.motion(pose, player);
        cases.add((player ? "a player" : "a mob") + " " + declared.key() + " with flags " + flags, map("do", "look", "flags", flags, "declared", declared, "player", player),
                map("pose", player ? RecordingSteps.pose(pose, declared) : declared, "sneaking", (motion & BodyLook.SNEAKING) != 0, "sprinting", (motion & BodyLook.SPRINTING) != 0, "gliding", (motion & BodyLook.GLIDING) != 0));
    }
}

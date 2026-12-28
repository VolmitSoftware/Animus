package art.arcane.animus.core.rig;

import static art.arcane.animus.core.editor.PreviewCases.map;

import art.arcane.animus.core.editor.PreviewCases;
import art.arcane.animus.core.mount.SeatGeometry;
import art.arcane.animus.core.storage.JsonDocuments;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import java.io.IOException;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.OptionalInt;
import java.util.function.Function;

/** What plays on a rig, tick by tick, and the transforms sent for its bones. */
public final class RigPreviewTopics {
    private RigPreviewTopics() {}

    private static final String RIG = """
            {"schemaVersion":1,"revision":1,"id":"town:golem","bones":[
              {"id":"root","pivot":[0,0,0]},
              {"id":"torso","parent":"root","pivot":[0,1,0],"visual":{"type":"block","block":"minecraft:stone","translation":[-0.5,0,-0.25],"scale":[1,0.75,0.5]}},
              {"id":"head","parent":"torso","pivot":[0,1.5,0],"rotation":[10,0,0],"visual":{"type":"item","item":{"id":"minecraft:stick"},"rotation":[0,45,0]}},
              {"id":"hand","parent":"torso","pivot":[0.5,1.25,0]}],
             "sockets":{"off_hand":"head","main_hand":"hand"},
             "animations":{%s}}""";
    private static final String BOTH = "\"idle\":\"town:golem/idle\",\"walk\":\"town:golem/walk\"", IDLE = "\"idle\":\"town:golem/idle\"", WALK = "\"walk\":\"town:golem/walk\"";

    /** The clips by their short names. */
    private static final Map<String, String> CLIPS = Map.ofEntries(
            clip("idle", 40, "loop", """
                    {"bone":"head","target":"translation","keyframes":[{"tick":0,"value":[0,0,0]},{"tick":20,"value":[0,0.25,0]},{"tick":40,"value":[0,0,0]}]}""", ""),
            clip("walk", 20, "loop", """
                    {"bone":"torso","target":"rotation","keyframes":[{"tick":0,"value":[0,0,-8],"easing":"ease_in_out"},{"tick":10,"value":[0,0,8],"easing":"ease_in_out"},{"tick":20,"value":[0,0,-8]}]}""",
                    sound(0, "step.left") + "," + sound(10, "step.right")),
            clip("slide", 20, "once", """
                    {"bone":"torso","target":"translation","keyframes":[{"tick":0,"value":[0,0,0]},{"tick":20,"value":[2,0,0]}]}""", sound(0, "start") + "," + sound(7, "middle") + "," + sound(20, "end")),
            clip("lift", 16, "hold", """
                    {"bone":"hand","target":"translation","blend":"add","keyframes":[{"tick":0,"value":[0,0,0]},{"tick":16,"value":[0,1,0]}]}""", sound(16, "up")),
            clip("sway", 10, "pingpong", """
                    {"bone":"head","target":"rotation","blend":"add","keyframes":[{"tick":0,"value":[0,-30,0]},{"tick":10,"value":[0,30,0]}]}""", sound(0, "left") + "," + sound(4, "across") + "," + sound(10, "right")),
            clip("blink", 12, "loop", """
                    {"bone":"head","target":"visible","keyframes":[{"tick":0,"value":true},{"tick":5,"value":false},{"tick":8,"value":true}]}""", ""),
            clip("vanish", 8, "hold", """
                    {"bone":"torso","target":"visible","keyframes":[{"tick":0,"value":false}]}""", ""),
            clip("swell", 12, "once", """
                    {"bone":"torso","target":"scale","blend":"multiply","keyframes":[{"tick":0,"value":[1,1,1],"easing":"back_out"},{"tick":6,"value":[1.5,2,1.5],"easing":"hold"},{"tick":12,"value":[1,1,1]}]}""", ""),
            clip("squash", 10, "hold", """
                    {"bone":"head","target":"scale","keyframes":[{"tick":0,"value":[1,1,1],"easing":"bezier(0.42,0,0.58,1)"},{"tick":10,"value":[1.5,0.5,1.25]}]}""", ""),
            clip("noise", 2, "loop", """
                    {"bone":"head","target":"rotation","keyframes":[{"tick":0,"value":[0,0,0]}]}""", many(60)),
            bend("turn", "rotation", 0.9), bend("sharp_turn", "rotation", 1.1), bend("move", "translation", 0.018), bend("sharp_move", "translation", 0.022),
            clip("quick", 1, "loop", """
                    {"bone":"head","target":"rotation","keyframes":[{"tick":0,"value":[0,0,0]}]}""", sound(0, "tick")),
            clip("lost", 10, "once", """
                    {"bone":"tail","target":"rotation","keyframes":[{"tick":0,"value":[0,90,0]}]}""", ""),
            Map.entry("other", """
                    {"schemaVersion":1,"revision":1,"id":"town:other","rig":"town:wolf","durationTicks":10,"tracks":[]}"""));

    private static Map.Entry<String, String> clip(String name, int ticks, String loop, String track, String events) {
        return Map.entry(name, "{\"schemaVersion\":1,\"revision\":1,\"id\":\"town:golem/" + name + "\",\"rig\":\"town:golem\",\"durationTicks\":" + ticks + ",\"loop\":\"" + loop
                + "\",\"tracks\":[" + track.strip() + "],\"events\":[" + events + "]}");
    }
    /** Still for ten ticks, then on by {@code far}: at its knee half of that beside the straight line. */
    private static Map.Entry<String, String> bend(String name, String target, double far) {
        return clip(name, 20, "hold", "{\"bone\":\"hand\",\"target\":\"" + target + "\",\"keyframes\":[{\"tick\":0,\"value\":[0,0,0]},{\"tick\":10,\"value\":[0,0,0]},{\"tick\":20,\"value\":[0," + far + ",0]}]}", "");
    }
    private static String sound(int tick, String name) { return "{\"tick\":" + tick + ",\"capability\":\"animus:play-sound\",\"arguments\":{\"sound\":\"minecraft:" + name + "\"}}"; }
    private static String many(int count) {
        List<String> events = new ArrayList<>();
        for (int i = 0; i < count; i++) events.add(sound(i % 3, "n" + i));
        return String.join(",", events);
    }

    /** What one case plays: a rig with its named animations, its clips, and what is asked at which tick. */
    private static final class Show {
        String named = BOTH;
        final List<String> clips = new ArrayList<>(List.of("idle", "walk"));
        final List<Map<String, Object>> orders = new ArrayList<>();
        double scale = 1;
        SeatGeometry seat = new SeatGeometry(0, 1.8, 0, 0);
        float yaw;
        /** Degrees the body turns from each tick to the next. */
        float turn;
        int from, until = 20, every = 1, sampleTicks = 2;

        Show clips(String... names) { clips.addAll(List.of(names)); return this; }
        Show named(String animations) { named = animations; return this; }
        Show body(double size, SeatGeometry at) { scale = size; seat = at; return this; }
        Show yaw(float first, float each) { yaw = first; turn = each; return this; }
        Show ticks(int first, int last, int step) { from = first; until = last; every = step; return this; }
        Show samples(int ticks) { sampleTicks = ticks; return this; }
        Show play(int tick, String clip, double speed, String loop, int layer) { orders.add(map("tick", tick, "play", id(clip), "speed", speed, "loop", loop, "layer", layer)); return this; }
        Show play(int tick, String clip) { return play(tick, clip, 1, null, 0); }
        Show stop(int tick, Integer layer, int fadeTicks) { orders.add(map("tick", tick, "stop", true, "layer", layer, "fadeTicks", fadeTicks)); return this; }
        Show walking(int tick, boolean walking) { orders.add(map("tick", tick, "walking", walking)); return this; }
        Show reload(int tick, String... names) {
            Map<String, Object> found = new HashMap<>();
            for (String name : names) found.put(id(name), json(CLIPS.get(name)));
            orders.add(map("tick", tick, "reload", found));
            return this;
        }

        Map<String, Object> in() {
            Map<String, Object> found = new java.util.TreeMap<>();
            for (String name : clips) found.put(id(name), json(CLIPS.get(name)));
            return map("do", "play", "rig", json(RIG.formatted(named)), "clips", found, "orders", orders, "scale", scale,
                    "seat", List.of(seat.seatX(), seat.seatY(), seat.seatZ()), "yaw", yaw, "turn", turn, "from", from, "until", until, "every", every, "sampleTicks", sampleTicks);
        }

        Object out() {
            Map<String, AnimationDocument> known = new HashMap<>();
            for (String name : clips) known.put(id(name), clip(CLIPS.get(name)));
            RigPlayback playback = new RigPlayback(RigDocument.parse(null, RIG.formatted(named)).document().orElseThrow(), lookup(known), seat, scale);
            List<Object> happened = new ArrayList<>();
            for (int tick = from; tick <= until; tick += every) {
                for (Map<String, Object> order : orders) if ((int) order.get("tick") == tick) follow(playback, order, tick);
                List<Object> fired = new ArrayList<>(), finished = new ArrayList<>();
                for (RigPlayback.Fired event : playback.events(tick)) fired.add(map("animation", event.animation(), "layer", event.layer(), "tick", event.event().tick(),
                        "capability", event.event().capability(), "arguments", json(event.event().arguments())));
                for (RigPlayback.Finished end : playback.drainFinished(tick)) finished.add(map("animation", end.animation(), "layer", end.layer()));
                float facing = yaw + turn * (tick - from);
                boolean due = playback.due(tick, facing);
                RigFrame frame = playback.plan(tick, facing, sampleTicks, 0);
                if (due != (frame != null)) throw new AssertionError("due does not say what plan does");
                if (!fired.isEmpty() || !finished.isEmpty() || frame != null)
                    happened.add(map("tick", tick, "fired", fired.isEmpty() ? null : fired, "finished", finished.isEmpty() ? null : finished, "frame", frame == null ? null : frame(frame)));
            }
            return map("happened", happened, "status", playback.status());
        }

        private static void follow(RigPlayback playback, Map<String, Object> order, int tick) {
            if (order.containsKey("play")) playback.play((String) order.get("play"), (double) order.get("speed"),
                    Optional.ofNullable((String) order.get("loop")).flatMap(AnimationDocument.Loop::parse), (int) order.get("layer"), tick);
            else if (order.containsKey("stop")) playback.stop(order.containsKey("layer") ? OptionalInt.of((int) order.get("layer")) : OptionalInt.empty(), (int) order.get("fadeTicks"), tick);
            else if (order.containsKey("walking")) playback.moving((boolean) order.get("walking"), tick);
            else {
                Map<String, AnimationDocument> known = new HashMap<>();
                ((Map<?, ?>) order.get("reload")).forEach((Object id, Object clip) -> known.put((String) id, clip(clip.toString())));
                playback.animations(lookup(known), tick);
            }
        }
    }

    private static String id(String clip) { return clip.equals("other") ? "town:other" : "town:golem/" + clip; }
    private static AnimationDocument clip(String source) {
        AnimationDocument.Result result = AnimationDocument.parse(null, source);
        return result.document().orElseThrow(() -> new AssertionError(result.problems() + " in " + source));
    }
    private static Function<String, Optional<AnimationDocument>> lookup(Map<String, AnimationDocument> known) { return (String id) -> Optional.ofNullable(known.get(id)); }
    private static JsonElement json(String source) {
        try { return JsonDocuments.object(source); }
        catch (IOException invalid) { throw new AssertionError(invalid); }
    }

    private static Object frame(RigFrame frame) {
        List<Object> at = new ArrayList<>();
        for (DisplayTransform target : frame.targets()) at.add(rounded(target.matrix().values()));
        List<Object> revisions = new ArrayList<>();
        for (long revision : frame.revisions()) revisions.add(revision);
        return map("start", frame.startTick(), "ticks", frame.durationTicks(), "durations", frame.durations(), "revisions", revisions, "at", at);
    }
    private static double[] rounded(double[] values) {
        double[] result = new double[values.length];
        for (int i = 0; i < values.length; i++) result[i] = Math.rint(values[i] * 1e6) / 1e6 + 0.0;
        return result;
    }

    public static PreviewCases rigs() {
        PreviewCases cases = new PreviewCases();
        shows(cases);
        endings(cases);
        events(cases);
        refusals(cases);
        transforms(cases);
        return cases;
    }

    private static void add(PreviewCases cases, String name, Show show) { cases.add(name, show.in(), show::out); }

    private static void shows(PreviewCases cases) {
        add(cases, "idle by itself", new Show().ticks(0, 45, 1));
        add(cases, "walk while it walks", new Show().walking(3, true).walking(3, true).walking(26, false).ticks(0, 32, 1));
        add(cases, "no walk clip: idle goes on", new Show().named(IDLE).walking(5, true).walking(12, false));
        add(cases, "only a walk clip", new Show().named(WALK).walking(5, true).walking(12, false).ticks(0, 16, 1));
        add(cases, "no named clips", new Show().named(""));
        add(cases, "the named clip has no file", withClips("lift").walking(4, true));
        add(cases, "the named clip is of another rig", withClips("walk", "other").named("\"idle\":\"town:other\"").walking(6, true));
        add(cases, "a played clip replaces idle", new Show().clips("slide").play(2, "slide").ticks(0, 26, 1));
        add(cases, "a played clip keeps layer 0 while it walks", new Show().clips("lift").play(0, "lift").walking(4, true).stop(24, null, 0).ticks(0, 28, 1));
        add(cases, "two layers", new Show().clips("slide", "sway").play(0, "slide", 1, "loop", 1).play(0, "sway", 0.5, null, 2).ticks(0, 26, 1));
        add(cases, "three over idle", new Show().clips("lift", "swell", "squash").play(1, "lift", 1, null, 1).play(3, "swell", 1, null, 2).play(3, "squash", 0.75, null, 3).ticks(0, 22, 1));
        add(cases, "played again", new Show().clips("slide").play(0, "slide").play(9, "slide").ticks(0, 12, 1));
        add(cases, "slowest", new Show().clips("slide").play(0, "slide", 0.25, null, 0).ticks(0, 82, 1).samples(20));
        add(cases, "fastest", new Show().clips("slide").play(0, "slide", 4, null, 0).ticks(0, 8, 1));
        add(cases, "a visible track ends a segment", new Show().clips("blink").play(0, "blink", 1, null, 1).ticks(0, 26, 1));
        add(cases, "a hidden parent hides what hangs on it", new Show().clips("vanish").play(3, "vanish", 1, null, 1).stop(12, 1, 0).ticks(0, 16, 1));
        add(cases, "a bone the rig has not", new Show().clips("lost").play(1, "lost", 1, null, 1).ticks(0, 13, 1));
        for (int samples : new int[]{0, 1, 3, 7, 20, 40})
            add(cases, "sampled every " + samples, new Show().clips("sway").play(0, "sway", 1, null, 1).samples(samples).ticks(0, 24, 1));
        for (String bend : List.of("turn", "sharp_turn", "move", "sharp_move"))
            add(cases, "one segment while it is nearly straight: " + bend, new Show().named("").clips(bend).play(0, bend).samples(10).ticks(0, 22, 1));
        add(cases, "a turning body", new Show().yaw(170, 5).ticks(0, 6, 1));
        add(cases, "a turned body", new Show().yaw(90, 0).ticks(0, 6, 1));
        add(cases, "a large body with a seat ahead", new Show().body(2.5, new SeatGeometry(0.25, 1.5, 0.75, 0)).yaw(-60, 0).ticks(0, 6, 1));
        add(cases, "a small body", new Show().body(0.5, new SeatGeometry(0, 1.8, 0, 0)).clips("squash").play(0, "squash", 1, null, 1).ticks(0, 12, 1));
        add(cases, "new clips while idle", new Show().reload(7, "idle", "walk").ticks(0, 12, 1));
        add(cases, "new clips while one plays", new Show().clips("slide").play(0, "slide").reload(7, "walk").ticks(0, 24, 1));
    }

    private static Show withClips(String... names) {
        Show show = new Show();
        show.clips.clear();
        return show.clips(names);
    }

    private static void endings(PreviewCases cases) {
        add(cases, "a once clip stops", new Show().clips("slide").play(0, "slide", 1, null, 2).ticks(0, 24, 1));
        add(cases, "a hold clip holds", new Show().clips("lift").play(0, "lift", 1, null, 1).ticks(0, 40, 1));
        add(cases, "a loop played once", new Show().clips("sway").play(0, "sway", 1, "once", 1).ticks(0, 14, 1));
        add(cases, "a once clip in a loop", new Show().clips("slide").play(0, "slide", 2, "loop", 1).ticks(0, 24, 1));
        add(cases, "a once clip back and forth", new Show().clips("slide").play(0, "slide", 1, "pingpong", 1).ticks(0, 44, 1));
        add(cases, "a once clip held", new Show().clips("slide").play(0, "slide", 1.5, "hold", 0).ticks(0, 18, 1));
        add(cases, "stopped at once", new Show().clips("sway").play(0, "sway", 1, null, 0).stop(6, 0, 0).ticks(0, 10, 1));
        add(cases, "stopped with a fade", new Show().clips("sway").play(0, "sway", 1, null, 1).stop(6, 1, 8).ticks(0, 18, 1));
        add(cases, "layer 0 fades into idle", new Show().clips("lift").play(0, "lift").stop(18, 0, 5).ticks(0, 28, 1));
        add(cases, "all layers stopped", new Show().clips("sway", "lift").play(0, "sway", 1, null, 1).play(0, "lift", 1, null, 3).stop(5, null, 4).ticks(0, 14, 1));
        add(cases, "another layer stopped", new Show().clips("sway").play(0, "sway", 1, null, 1).stop(5, 2, 0).ticks(0, 12, 1));
        add(cases, "stopping idle does nothing", new Show().stop(5, 0, 0).stop(7, 0, 5).ticks(0, 14, 1));
        add(cases, "a fade keeps its length", new Show().clips("sway").play(0, "sway", 1, null, 1).stop(4, 1, 10).stop(8, 1, 2).ticks(0, 18, 1));
        add(cases, "a fade cut short", new Show().clips("sway").play(0, "sway", 1, null, 1).stop(4, 1, 10).stop(8, 1, 0).ticks(0, 12, 1));
        add(cases, "a clip that ends while it fades is not reported", new Show().clips("slide").play(0, "slide", 1, null, 1).stop(15, 1, 12).ticks(0, 30, 1));
        add(cases, "a fade hides at half", new Show().clips("vanish").play(0, "vanish", 1, null, 1).stop(2, 1, 10).ticks(0, 14, 1));
        add(cases, "played while its layer fades", new Show().clips("sway", "lift").play(0, "sway", 1, null, 1).stop(4, 1, 10).play(8, "lift", 1, null, 1).ticks(0, 12, 1));
        add(cases, "the longest fade", new Show().clips("sway").play(0, "sway", 1, null, 1).stop(2, 1, 40).ticks(0, 44, 1).samples(20));
    }

    private static void events(PreviewCases cases) {
        add(cases, "events forth and back", new Show().clips("sway").play(0, "sway", 1, null, 1).ticks(0, 42, 1).samples(20));
        add(cases, "events forth and back, fast", new Show().clips("sway").play(1, "sway", 3, null, 1).ticks(0, 16, 1).samples(20));
        add(cases, "events of a loop after a gap", new Show().walking(0, true).ticks(0, 75, 25));
        add(cases, "events forth and back after a gap", new Show().clips("sway").play(0, "sway", 1, null, 1).ticks(0, 60, 15));
        add(cases, "events at half speed", new Show().clips("slide").play(0, "slide", 0.5, null, 1).ticks(0, 42, 1).samples(20));
        add(cases, "at most 16 in a tick", new Show().clips("noise").play(0, "noise", 1, null, 1).ticks(0, 6, 1));
        add(cases, "a clip as short as a tick", new Show().clips("quick").play(0, "quick", 4, null, 1).ticks(0, 4, 1));
        add(cases, "no events while it fades", new Show().clips("sway").play(0, "sway", 1, null, 1).stop(3, 1, 20).ticks(0, 24, 1).samples(20));
        add(cases, "two layers run theirs in order", new Show().clips("slide", "lift").play(0, "lift", 0.8, null, 3).play(0, "slide", 1, null, 1).ticks(0, 22, 1).samples(20));
    }

    private static void refusals(PreviewCases cases) {
        add(cases, "refused: no such clip", new Show().play(0, "slide"));
        add(cases, "refused: a clip of another rig", new Show().clips("other").play(0, "other"));
        add(cases, "refused: too slow", new Show().clips("slide").play(0, "slide", 0.24, null, 0));
        add(cases, "refused: too fast", new Show().clips("slide").play(0, "slide", 4.01, null, 0));
        add(cases, "refused: layer 4", new Show().clips("slide").play(0, "slide", 1, null, 4));
        add(cases, "refused: layer -1", new Show().clips("slide").play(0, "slide", 1, null, -1));
        add(cases, "refused: stop layer 4", new Show().stop(0, 4, 0));
        add(cases, "refused: a fade of 41", new Show().stop(0, 0, 41));
        add(cases, "refused: a fade of -1", new Show().stop(0, 0, -1));
        add(cases, "refused: no size", new Show().body(0, new SeatGeometry(0, 1.8, 0, 0)));
    }

    private static void transforms(PreviewCases cases) {
        transform(cases, "nothing", Affine.IDENTITY);
        transform(cases, "moved", Affine.translation(1, -2, 3.5));
        for (double[] turned : new double[][]{{30, 0, 0}, {0, 30, 0}, {0, 0, 30}, {180, 0, 0}, {0, 180, 0}, {0, 0, 180}, {170, 80, -20}, {-95, 10, 200}})
            transform(cases, "turned by " + turned[0] + " " + turned[1] + " " + turned[2], Affine.rotation(turned));
        transform(cases, "scaled", Affine.scale(2, 1, 0.5));
        transform(cases, "scaled, the smallest first", Affine.scale(0.5, 1, 2));
        transform(cases, "scaled alike", Affine.scale(0.8, 0.8, 0.8));
        transform(cases, "turned and scaled alike", Affine.rotation(new double[]{20, 40, 60}).times(Affine.scale(1.5, 1.5, 1.5)));
        transform(cases, "turned, then scaled", Affine.rotation(new double[]{20, 40, 60}).times(Affine.scale(1, 2, 3)));
        transform(cases, "scaled, then turned", Affine.scale(1, 2, 3).times(Affine.rotation(new double[]{20, 40, 60})));
        transform(cases, "sheared", Affine.rotation(new double[]{0, 25, 0}).times(Affine.scale(1, 3, 0.5)).times(Affine.rotation(new double[]{0, 0, 45})).times(Affine.scale(1, 0.5, 2)));
        transform(cases, "mirrored", Affine.rotationY(30).times(Affine.scale(-1, 2, 0.5)));
        transform(cases, "mirrored in all", Affine.scale(-1, -1, -1));
        transform(cases, "flat", Affine.rotationX(35).times(Affine.scale(1, 0, 2)));
        transform(cases, "a line", Affine.rotationZ(35).times(Affine.scale(2, 0, 0)));
        transform(cases, "a line along y", Affine.scale(0, 2, 0));
        transform(cases, "a point", Affine.translation(1, 2, 3).times(Affine.scale(0, 0, 0)));
        transform(cases, "nearly flat", Affine.scale(1, 1e-8, 1));
        for (int i = 0; i < 12; i++) transform(cases, "any " + i, Affine.translation(i, i * 0.5, -i).times(Affine.rotation(new double[]{i * 37, i * 61, i * 113}))
                .times(Affine.scale(0.25 + i % 4 * 0.5, 1 + i % 3, 0.5 + i % 5 * 0.25)).times(Affine.rotation(new double[]{i * 17, 0, i * 29})));
    }

    /** The matrix goes through the file's own rounding first, so that both sides start from the same numbers. */
    private static void transform(PreviewCases cases, String name, Affine matrix) {
        double[] values = rounded(matrix.values());
        DisplayTransform sent = DisplayTransform.of(Affine.of(values));
        cases.add("transform: " + name, map("do", "transform", "matrix", values), map(
                "translation", List.of(sent.tx(), sent.ty(), sent.tz()), "left", List.of(sent.lx(), sent.ly(), sent.lz(), sent.lw()),
                "scale", List.of(sent.sx(), sent.sy(), sent.sz()), "right", List.of(sent.rx(), sent.ry(), sent.rz(), sent.rw())));
    }
}

package art.arcane.animus.core.navigation;

import art.arcane.animus.core.control.LookClose;
import art.arcane.animus.core.editor.ListedRandom;
import art.arcane.animus.core.editor.PreviewCases;
import art.arcane.animus.core.npc.NpcPose;
import art.arcane.animus.core.presentation.BodyLook;
import art.arcane.animus.core.runtime.RouteRules;
import art.arcane.animus.core.runtime.WaypointProgress;
import art.arcane.animus.core.virtual.Vec3;
import com.google.gson.JsonArray;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import static art.arcane.animus.core.editor.PreviewCases.map;

/** The cases of the topics about looking and walking: {@code look}, {@code walk-speed}, {@code route-order} and {@code route-pause}. */
public final class WalkPreviewTopics {
    private WalkPreviewTopics() {}

    private static JsonObject object(String json) { return JsonParser.parseString(json).getAsJsonObject(); }
    private static JsonObject modules(String name, JsonObject module) {
        JsonObject modules = new JsonObject(), definition = new JsonObject();
        modules.add(name, module); definition.add("modules", modules);
        return definition;
    }

    // ---- look ----

    public static PreviewCases look() {
        PreviewCases cases = new PreviewCases();
        Vec3 eye = new Vec3(0, 64, 0);
        for (double[] at : new double[][]{{0, 64, 5}, {0, 64, -5}, {5, 64, 0}, {-5, 64, 0}, {3, 66, 3}, {-3, 61, 4}, {-2, 64, -2}, {0, 70, 0}, {0, 60, 0},
                {0, 64, 0}, {.0000005, 64, 0}, {.000002, 64, 0}, {1e-3, 90, -1e-3}, {-.0001, 64, -40}}) {
            Vec3 target = new Vec3(at[0], at[1], at[2]);
            cases.add("facing " + Arrays.toString(at), map("do", "facing", "eye", eye, "target", target), LookClose.facing(eye, target).map(WalkPreviewTopics::facing));
        }
        for (double height : new double[]{1.8, .6, 2.9}) cases.add("eye of a body " + height + " high", map("do", "eye", "feet", new Vec3(1, 2, 3), "height", height), map("eye", LookClose.eye(new Vec3(1, 2, 3), height)));
        float[][] turns = {{0, 0, 90, 20}, {0, 0, 10, 5}, {0, 0, 40, 10}, {170, 0, -170, 0}, {-170, 0, 170, 0}, {0, 0, 180, 0}, {0, 0, -180, 0}, {350, 10, 5, -30}, {0, 80, 0, -80}, {720, 0, 1, 0}, {-540, 0, 1, 0}};
        for (LookClose.TurnRate rate : new LookClose.TurnRate[]{null, new LookClose.TurnRate(40, 10), new LookClose.TurnRate(3, 0), new LookClose.TurnRate(0, 5)}) {
            LookClose look = new LookClose(10, false, false, false, Optional.empty(), false, false, List.of(), Optional.ofNullable(rate), 0);
            for (float[] turn : turns) for (int ticks : new int[]{1, 5})
                cases.add("turn " + Arrays.toString(turn) + " for " + ticks + (rate == null ? " at once" : " at " + rate.yaw() + " and " + rate.pitch()),
                        map("do", "turn", "yaw", turn[0], "pitch", turn[1], "target", List.of(turn[2], turn[3]), "ticks", ticks, "rate", rate == null ? null : List.of(rate.yaw(), rate.pitch())),
                        facing(look.turn(turn[0], turn[1], new LookClose.Facing(turn[2], turn[3]), ticks)));
        }
        for (float[] range : new float[][]{{0, 360, 0, 0}, {-45, 45, -10, 20}, {30, 30, 5, 5}, {30, 30, -90, 90}}) for (Double[] draws : new Double[][]{{0.0, 0.0}, {.5, .25}, {.999, .999}}) {
            ListedRandom random = new ListedRandom(draws);
            LookClose.Facing facing = new LookClose.RandomLook(true, 60, range[0], range[1], range[2], range[3]).pick(random);
            cases.add("random look in " + Arrays.toString(range) + " drawing " + Arrays.toString(draws),
                    map("do", "random", "yaw", List.of(range[0], range[1]), "pitch", List.of(range[2], range[3]), "draws", random.draws()), map("facing", facing(facing), "used", random.used()));
        }
        List<LookClose.Candidate<String>> three = List.of(candidate("a", 1, 0, true), candidate("b", 2, 0, false), candidate("c", 3, 0, false));
        for (int switchTicks : new int[]{0, 40}) for (String current : new String[]{null, "b", "gone"}) for (boolean due : new boolean[]{false, true})
            for (List<LookClose.Candidate<String>> ranked : List.of(three, List.<LookClose.Candidate<String>>of())) {
                ListedRandom random = new ListedRandom(.7);
                LookClose look = new LookClose(10, false, false, false, Optional.empty(), false, false, List.of(), Optional.empty(), switchTicks);
                cases.add("choose of " + ranked.size() + " after " + current + (due ? ", switch due" : "") + (switchTicks == 0 ? ", never switching" : ""),
                        map("do", "choose", "switchTicks", switchTicks, "current", current, "due", due, "ranked", ranked.stream().map(LookClose.Candidate::player).toList(), "draws", random.draws()),
                        map("player", look.choose(ranked, current, due, random).map(LookClose.Candidate::player), "used", random.used()));
            }
        List<List<LookClose.Candidate<String>>> crowds = List.of(List.of(), three, List.of(candidate("far", 10.01, 0, true), candidate("edge", 10, 0, false)),
                List.of(candidate("near", 1, 0, false), candidate("sees", 9, 0, true), candidate("sees nearer", 0, 8, true), candidate("mid", 4, 0, false), candidate("same", 0, 4, false)));
        for (int at = 0; at < crowds.size(); at++) {
            LookClose look = new LookClose(10, false, false);
            List<LookClose.Candidate<String>> crowd = crowds.get(at);
            cases.add("ranked crowd " + at, map("do", "ranked", "range", 10, "eye", eye, "candidates", crowd.stream().map((LookClose.Candidate<String> one) -> map("name", one.player(), "eye", one.eye(), "viewing", one.viewing())).toList()),
                    map("order", look.ranked(eye, crowd).stream().map(LookClose.Candidate::player).toList()));
        }
        for (String module : List.of("{}", "{'enabled':false}", "{'range':4,'lineOfSight':true,'whileNavigating':true,'npcs':true,'headOnly':true,'perPlayer':true,'permissions':['a.b','c'],'switchTicks':40}",
                "{'turnRate':{}}", "{'turnRate':{'yaw':5,'pitch':0}}", "{'randomLook':{}}", "{'randomLook':{'enabled':false,'delayTicks':20,'yaw':[-30,30],'pitch':[-5,10]}}", "{'range':0.5}", "{'range':65}", "{'range':'far'}",
                "{'switchTicks':0}", "{'switchTicks':12000}", "{'switchTicks':12001}", "{'randomLook':{'delayTicks':1}}", "{'randomLook':{'delayTicks':0}}", "{'randomLook':{'delayTicks':12000}}", "{'randomLook':{'delayTicks':12001}}", "{'randomLook':{'yaw':[30,-30]}}",
                "{'range':1}", "{'range':64}", "{'randomLook':{'yaw':[30,30],'pitch':[5,5]}}", "{'randomLook':{'pitch':[5,4]}}")) {
            JsonObject json = object(module.replace('\'', '"'));
            cases.add("settings " + module, map("do", "settings", "module", json), () -> LookClose.parse(modules(LookClose.MODULE, json)).map((LookClose look) -> map("range", look.range(), "lineOfSight", look.lineOfSight(),
                    "whileNavigating", look.whileNavigating(), "npcs", look.npcs(), "headOnly", look.headOnly(), "perPlayer", look.perPlayer(), "permissions", look.permissions(), "switchTicks", look.switchTicks(),
                    "turnRate", look.turnRate().map((LookClose.TurnRate rate) -> List.of(rate.yaw(), rate.pitch())),
                    "random", look.randomLook().map((LookClose.RandomLook random) -> map("active", random.active(), "delayTicks", random.delayTicks(), "yaw", List.of(random.yawMin(), random.yawMax()), "pitch", List.of(random.pitchMin(), random.pitchMax()))))));
        }
        return cases;
    }
    private static LookClose.Candidate<String> candidate(String name, double x, double z, boolean viewing) { return new LookClose.Candidate<>(name, new Vec3(x, 64, z), viewing); }
    private static Map<String, Object> facing(LookClose.Facing facing) { return map("yaw", facing.yaw(), "pitch", facing.pitch()); }

    // ---- walk-speed ----

    public static PreviewCases walkSpeed() {
        PreviewCases cases = new PreviewCases();
        for (boolean player : new boolean[]{true, false}) for (double attribute : new double[]{0, .02, .1, .15, .2, .23, .25, .5, 1})
            cases.add((player ? "player" : "mob") + " with movement_speed " + attribute, map("do", "speed", "attribute", attribute, "player", player), map("speed", MovementSettings.walkSpeed(attribute, player)));
        for (double[] jump : new double[][]{{.42, .08}, {.42, .04}, {.7, .08}, {.42, 0}, {0, .08}, {1, .08}, {.05, .5}, {2, .08}, {.01, 0}, {.6, .001}})
            cases.add("jump " + jump[0] + " under gravity " + jump[1], map("do", "jump", "strength", jump[0], "gravity", jump[1]), map("height", MovementSettings.jumpHeight(jump[0], jump[1])));
        for (double perTick : new double[]{.05, .2, .5}) for (long elapsed : new long[]{0, 1, 2, 4, 30})
            cases.add("a step of " + perTick + " after " + elapsed + " ticks", map("do", "step", "perTick", perTick, "elapsed", elapsed), map("distance", RouteRules.stepDistance(perTick, elapsed)));
        for (String movement : List.of("{}", "{'speed':3,'avoidWater':false,'openDoors':true,'stepHeight':1,'maximumFall':5,'pathRange':40,'arrivalMargin':1.5}", "{'stuck':{}}", "{'stuck':{'afterTicks':20,'teleport':false}}",
                "{'style':'swim','onLand':'avoid','auto':{'swim':false,'crawl':true}}", "{'auto':{'crawl':true}}")) settings(cases, movement, "minecraft:player", "{}");
        settings(cases, "{}", "minecraft:player", "{'movement_speed':0.2,'step_height':2,'safe_fall_distance':4.7}");
        settings(cases, "{}", "minecraft:zombie", "{'movement_speed':0.23,'jump_strength':0.6}");
        settings(cases, "{'speed':2,'stepHeight':0.5,'maximumFall':2}", "minecraft:zombie", "{'movement_speed':0.3,'step_height':1,'safe_fall_distance':20,'gravity':0.02}");
        settings(cases, "{}", "minecraft:zombie", "{'gravity':0.04}");
        for (double fall : new double[]{-3, 0.5, 15.9, 16, 40}) settings(cases, "{}", "minecraft:zombie", "{'safe_fall_distance':" + fall + "}");
        MovementSettings margin = MovementSettings.parse(object("{\"movement\":{\"arrivalMargin\":1.5,\"stuck\":{\"afterTicks\":20}}}"));
        for (double distance : new double[]{0, 1.5, 1.6}) cases.add("arrived " + distance + " away", map("do", "arrived", "margin", 1.5, "distance", distance), map("arrived", margin.arrived(new Vec3(distance, 0, 0), Vec3.ZERO)));
        cases.add("arrived without a margin", map("do", "arrived", "distance", 0), map("arrived", MovementSettings.DEFAULT.arrived(Vec3.ZERO, Vec3.ZERO)));
        for (long idle : new long[]{0, 20, 21}) cases.add("stuck after " + idle, map("do", "stuck", "afterTicks", 20, "idle", idle), map("stuck", margin.stuck(idle)));
        for (MovementStyle style : MovementStyle.values()) for (String type : List.of("minecraft:player", "minecraft:zombie"))
            for (String auto : List.of("{}", "{'crawl':true}", "{'swim':false}")) leg(cases, style, type, auto);
        for (String type : List.of("minecraft:player", "minecraft:zombie", "minecraft:cod", "minecraft:parrot", "minecraft:armor_stand")) for (String movement : List.of("{}", "{'openDoors':true,'stepHeight':1.5,'maximumFall':7}", "{'avoidWater':true,'onLand':'avoid','auto':{'crawl':true}}"))
            for (MovementProfile.Mode mode : MovementProfile.Mode.values()) bodies(cases, type, movement, mode);
        return cases;
    }
    /** What the body of an NPC can do on a leg, in every style. */
    private static void bodies(PreviewCases cases, String type, String movement, MovementProfile.Mode mode) {
        JsonObject definition = new JsonObject();
        definition.addProperty("type", type);
        definition.add("movement", object(movement.replace('\'', '"')));
        MovementSettings of = MovementSettings.parse(definition);
        Map<String, Object> bodies = new java.util.TreeMap<>();
        for (MovementStyle style : MovementStyle.values()) bodies.put(style.key(), profile(StyledLeg.of(of, style, BodyMobility.forRoute(type, .6, 1.8, mode), type).profile()));
        cases.add(type + " to " + mode.name().toLowerCase(java.util.Locale.ROOT) + " by " + movement, map("do", "bodies", "definition", definition, "mode", mode, "width", .6, "height", 1.8), bodies);
    }
    private static Map<String, Object> profile(MovementProfile profile) {
        return map("modes", profile.modes().stream().map((MovementProfile.Mode mode) -> mode.name().toLowerCase(java.util.Locale.ROOT)).sorted().toList(), "height", profile.height(), "step", profile.stepHeight(),
                "jump", profile.jumpHeight(), "fall", profile.maximumFall(), "climbs", profile.climbs(), "doors", profile.opensDoors());
    }
    private static void settings(PreviewCases cases, String movement, String type, String attributes) {
        JsonObject definition = new JsonObject();
        definition.addProperty("type", type);
        definition.add("movement", object(movement.replace('\'', '"')));
        definition.add("attributes", object(attributes.replace('\'', '"')));
        MovementSettings of = MovementSettings.parse(definition);
        cases.add(type + " moving by " + movement + " with " + attributes, map("do", "settings", "definition", definition),
                map("speed", of.speed(), "avoidWater", of.avoidWater(), "openDoors", of.openDoors(), "stepHeight", of.stepHeight(), "maximumFall", of.maximumFall(), "pathRange", of.pathRange(),
                        "arrivalMargin", of.arrivalMargin(), "stuck", of.stuck().map((MovementSettings.Stuck stuck) -> map("afterTicks", stuck.afterTicks(), "teleport", stuck.teleport())), "jumpHeight", of.jumpHeight(),
                        "gravity", of.gravity(), "style", of.style().key(), "onLand", of.onLand().key(), "autoSwim", of.autoSwim(), "autoCrawl", of.autoCrawl()));
    }
    /** One leg on ground, in the air, through water and under a low ceiling: its reach and the pose and gait after each step. */
    private static void leg(PreviewCases cases, MovementStyle style, String type, String auto) {
        JsonObject movement = new JsonObject();
        movement.add("auto", object(auto.replace('\'', '"')));
        JsonObject definition = new JsonObject();
        definition.addProperty("type", type); definition.add("movement", movement);
        MovementProfile walk = BodyMobility.forRoute(type, .6, 1.8, MovementProfile.Mode.WALK);
        double slow = 4, fast = 9;
        StyledLeg leg = StyledLeg.of(MovementSettings.parse(definition), style, walk, type);
        List<Object> seen = new ArrayList<>();
        Object[][] steps = {{MotionValidator.Medium.GROUND, true, false}, {MotionValidator.Medium.GROUND, false, false}, {MotionValidator.Medium.WATER, false, false}, {MotionValidator.Medium.GROUND, true, true}};
        seen.add(map("reach", leg.stepDistance(slow), "look", look(leg.resting(NpcPose.SITTING))));
        for (Object[] step : steps) {
            boolean low = (boolean) step[2];
            PathExecution.Proposal proposal = new PathExecution.Proposal(Vec3.ZERO, new Vec3(.2, 0, 0), (MotionValidator.Medium) step[0], true, false, MotionValidator.Medium.GROUND, (boolean) step[1], 0, false, 0);
            StyledLeg.Look moved = leg.moved(proposal, NpcPose.STANDING, (Vec3 at, double height) -> low);
            seen.add(map("look", look(moved), "resting", look(leg.resting(NpcPose.STANDING)), "finished", look(leg.finished(NpcPose.STANDING)), "reach", leg.stepDistance(slow), "fast", leg.stepDistance(fast)));
        }
        cases.add(type + " on a leg to " + style.key() + " with " + auto, map("do", "leg", "definition", definition, "style", style.key(), "width", .6, "height", 1.8, "slow", slow, "quick", fast,
                "steps", Arrays.stream(steps).map((Object[] step) -> map("water", step[0] == MotionValidator.Medium.WATER, "ground", step[1], "low", step[2])).toList()),
                map("height", leg.height(), "crawls", leg.crawls(), "modes", leg.profile().modes().stream().map((MovementProfile.Mode mode) -> mode.name().toLowerCase(java.util.Locale.ROOT)).sorted().toList(), "seen", seen));
    }
    private static List<String> look(StyledLeg.Look look) {
        String gait = look.motion() == BodyLook.SNEAKING ? "sneaking" : look.motion() == BodyLook.SPRINTING ? "sprinting" : look.motion() == BodyLook.GLIDING ? "gliding" : "plain";
        return List.of(look.pose().name().toLowerCase(java.util.Locale.ROOT), gait);
    }

    // ---- route-order ----

    public static PreviewCases routeOrder() {
        PreviewCases cases = new PreviewCases();
        String four = "{'x':0,'y':64,'z':0},{'x':10,'y':64,'z':0,'waitTicks':[5,9]},{'x':10,'y':64,'z':10,'waitTicks':0},{'x':0,'y':64,'z':10}";
        route(cases, "a sequence once", "{'points':[" + four + "]}", "aaaaa", .5);
        route(cases, "a sequence in a loop", "{'points':[" + four + "],'loop':true,'waitTicks':[10,30]}", "aaaaaa", 0.0, .3, .999, .4, .1, .2, .5);
        route(cases, "a sequence stopped by a failure", "{'points':[" + four + "]}", "afa");
        route(cases, "a sequence of one point", "{'points':[{'x':1,'y':64,'z':2}]}", "aa");
        route(cases, "a loop of one point", "{'points':[{'x':1,'y':64,'z':2}],'loop':true}", "aaa");
        route(cases, "a random start in a sequence", "{'points':[" + four + "],'startOffset':'random','waitTicks':[10,30]}", "aaaa", .5, .6, .4, .3);
        route(cases, "pingpong", "{'order':'pingpong','points':[" + four + "]}", "aaaaaaaa", .1, .2, .3, .4);
        route(cases, "pingpong with a random start", "{'order':'pingpong','startOffset':'random','points':[" + four + "]}", "aaaaa", .1, .999, .3, .4);
        route(cases, "pingpong over one point", "{'order':'pingpong','points':[{'x':1,'y':64,'z':2}]}", "aa");
        route(cases, "pingpong over two points", "{'order':'pingpong','points':[{'x':1,'y':64,'z':2},{'x':5,'y':64,'z':2}]}", "aaaa");
        route(cases, "junctions by weight", "{'loop':true,'points':[{'x':0,'y':64,'z':0,'next':[{'to':1},{'to':2,'weight':3}]},{'x':5,'y':64,'z':0,'next':[{'to':0}]},{'x':0,'y':64,'z':5}]}", "aaaaaa", .2, .0, .3, .99, .24);
        route(cases, "speed set by a point", "{'loop':true,'speed':2,'points':[{'x':0,'y':64,'z':0,'speed':4},{'x':5,'y':64,'z':0},{'x':5,'y':64,'z':5,'speed':1}]}", "aaaa");
        route(cases, "jitter of the route and of a point", "{'jitter':2,'points':[{'x':0,'y':64,'z':0},{'x':10,'y':64,'z':0,'jitter':0},{'x':20,'y':64,'z':0,'jitter':1}]}", "aaa", .0, .0, .5, .99, .0, .0, .34, .67);
        route(cases, "a jittered leg aimed at its exact point", "{'jitter':1,'points':[{'x':0,'y':64,'z':0},{'x':10,'y':64,'z':0}]}", "eeae", .99, .5, .5, .5);
        route(cases, "recording steps", "{'points':[{'x':0,'y':64,'z':0},{'recording':'dance','waitTicks':7},{'recording':'dance','fromTick':10,'toTick':30},{'x':5,'y':64,'z':0}]}", "aaaa");
        String random = "{'order':'random','points':[{'x':0,'y':64,'z':0},{'x':20,'y':64,'z':0,'weight':2},{'x':40,'y':64,'z':0},{'x':60,'y':64,'z':0,'waitTicks':3}],'linkDistance':21}";
        route(cases, "random by links", random, "aaaaaaaa", .99, .0, .5, .99, .3, .7, .2);
        route(cases, "random from afar", "@100,64,0|" + random, "aaa", .0, .0, .99, .5);
        route(cases, "random after failures", random, "fffrarf", .99, .5, .5, .9, .5, .2, .1);
        route(cases, "random over one point", "{'order':'random','points':[{'x':3,'y':64,'z':0}]}", "ara");
        route(cases, "random over guides", "{'order':'random','points':[{'x':0,'y':64,'z':0},{'x':30,'y':64,'z':30}],'guides':[{'x':10,'y':64,'z':2},{'x':20,'y':64,'z':12},{'x':28,'y':64,'z':24}],'linkDistance':15}", "aaaaaaaaa", .99, .5, .5, .5, .5);
        route(cases, "random over guides from afar", "@-50,64,0|{'order':'random','points':[{'x':0,'y':64,'z':0},{'x':30,'y':64,'z':30}],'guides':[{'x':10,'y':64,'z':2},{'x':200,'y':64,'z':12}],'linkDistance':5}", "aaaaaa", .99, .5, .5, .5, .5);
        String grid = "{'order':'random','linkDistance':8,'points':[{'x':0,'y':64,'z':0},{'x':24,'y':64,'z':24}],'guides':[{'x':0,'y':64,'z':6},{'x':6,'y':64,'z':0},{'x':6,'y':64,'z':6},{'x':12,'y':64,'z':5},{'x':5,'y':64,'z':12},{'x':12,'y':64,'z':12},{'x':19,'y':64,'z':11},"
                + "{'x':11,'y':64,'z':18},{'x':18,'y':64,'z':18},{'x':24,'y':64,'z':17}]}";
        route(cases, "random over a grid of guides", grid, "aaaaaaaaaaaaaa", .99, .0, .99);
        route(cases, "random over a grid with a gap", grid.replace("{'x':18,'y':64,'z':18},{'x':24,'y':64,'z':17}", "{'x':30,'y':64,'z':30}"), "aaaaaaaaaaaaaa", .99, .0, .99);
        route(cases, "random over two groups of points", "{'order':'random','linkDistance':5,'points':[{'x':10,'y':64,'z':0},{'x':6,'y':64,'z':0},{'x':2,'y':64,'z':0},{'x':40,'y':64,'z':0},{'x':44,'y':64,'z':0}]}", "aaaaaaaaaaaa", .3, .99, .99, .0, .99, .5, .99);
        route(cases, "random with a recording step", "{'order':'random','points':[{'x':0,'y':64,'z':0},{'recording':'dance'},{'x':9,'y':64,'z':9}],'jitter':1}", "aaaaa", .5, .5, .5, .99, .5, .5, .5, .5, .5, .5, .5, .5, .5, .5, .5, .5);
        route(cases, "random with a random start", "{'order':'random','startOffset':'random','waitTicks':[0,40],'points':[{'x':0,'y':64,'z':0},{'x':9,'y':64,'z':9}]}", "aa", .5, .6, .7, .8, .9, .1);
        route(cases, "wander around home", "{'order':'wander','wander':{'radius':4,'height':1}}", "aafra", .0, .0, .0, .99, .99, .99, .5, .5, .5, .3, .6, .9, .2, .2, .2);
        for (String order : List.of("random", "wander")) route(cases, order + " that fails again and again", "{'order':'" + order + "','points':[{'x':0,'y':64,'z':0},{'x':9,'y':64,'z':9}]}", "f".repeat(19));
        route(cases, "wander by default", "{'order':'wander','waitTicks':[20,60]}", "a", .5, .1, .2, .3, .5, .7, .8, .9);
        route(cases, "wander around centres", "{'order':'wander','points':[{'x':0,'y':64,'z':0},{'x':100.7,'y':70.5,'z':-3.2,'waitTicks':99}],'mode':'fly'}", "affr", .9, .5, .5, .5, .1, .2, .3, .4, .1, .2, .3, .4);
        java.util.Random random26 = new java.util.Random(26);
        for (int at = 0; at < 72; at++) anywhere(cases, at, random26);
        return cases;
    }
    /** Routes thrown together: points and guides on a coarse grid, so that many ways are equally long. */
    private static void anywhere(PreviewCases cases, int number, java.util.Random random) {
        String order = List.of("random", "random", "random", "sequence", "pingpong", "wander").get(number % 6);
        int count = 1 + random.nextInt(5);
        JsonObject route = new JsonObject();
        JsonArray points = new JsonArray(), guides = new JsonArray();
        for (int at = 0; at < count; at++) {
            JsonObject point = new JsonObject();
            boolean records = !order.equals("wander") && random.nextInt(6) == 0;
            if (records) point.addProperty("recording", "dance");
            else {
                place(point, random);
                if (!order.equals("wander") && random.nextInt(3) == 0) point.addProperty("jitter", random.nextInt(3));
                if (!order.equals("wander") && random.nextInt(3) == 0) point.addProperty("speed", 1 + random.nextInt(4));
                if (random.nextInt(3) == 0) point.addProperty("style", MovementStyle.keys().get(random.nextInt(4)));
            }
            if (random.nextInt(3) == 0) point.addProperty("waitTicks", random.nextInt(50));
            if (order.equals("random") && random.nextBoolean()) point.addProperty("weight", 1 + random.nextInt(4));
            if (order.equals("sequence") && random.nextInt(3) == 0) {
                JsonObject next = new JsonObject();
                next.addProperty("to", random.nextInt(count));
                JsonArray ways = new JsonArray();
                ways.add(next);
                point.add("next", ways);
            }
            points.add(point);
        }
        route.addProperty("order", order);
        route.add("points", points);
        if (order.equals("random")) {
            for (int at = random.nextInt(9); at > 0; at--) guides.add(place(new JsonObject(), random));
            if (!guides.isEmpty()) route.add("guides", guides);
            route.addProperty("linkDistance", List.of(4, 6, 8, 12).get(random.nextInt(4)));
        }
        if (order.equals("sequence")) route.addProperty("loop", random.nextBoolean());
        if (!order.equals("wander") && random.nextInt(3) == 0) route.addProperty("startOffset", "random");
        if (!order.equals("wander") && random.nextInt(3) == 0) route.addProperty("jitter", 1 + random.nextInt(2));
        if (random.nextInt(3) == 0) route.addProperty("style", MovementStyle.keys().get(random.nextInt(4)));
        if (random.nextBoolean()) { JsonArray wait = new JsonArray(); wait.add(random.nextInt(5)); wait.add(5 + random.nextInt(40)); route.add("waitTicks", wait); }
        StringBuilder script = new StringBuilder();
        for (int at = 0; at < 14; at++) script.append(random.nextInt(8) == 0 ? 'f' : random.nextInt(8) == 0 ? 'r' : 'a');
        Double[] draws = java.util.stream.Stream.generate(() -> random.nextInt(1000) / 1000d).limit(120).toArray(Double[]::new);
        route(cases, order + " " + number, "@" + 4 * random.nextInt(6) + ",64," + 4 * random.nextInt(4) + "|" + route, script.toString(), draws);
    }
    private static JsonObject place(JsonObject at, java.util.Random random) {
        at.addProperty("x", 4 * random.nextInt(6)); at.addProperty("y", 64); at.addProperty("z", 4 * random.nextInt(4));
        return at;
    }
    /** {@code script}: a arrives where the leg leads, f fails, e asks for the exact point, r resumes after a pause. A route may start with {@code @x,y,z|}. */
    private static void route(PreviewCases cases, String name, String json, String script, Double... draws) {
        Vec3 start = new Vec3(1.25, 64, -2.5), home = new Vec3(8.4, 65.9, -3.1);
        if (json.startsWith("@")) {
            String[] at = json.substring(1, json.indexOf('|')).split(",");
            start = new Vec3(Double.parseDouble(at[0]), Double.parseDouble(at[1]), Double.parseDouble(at[2]));
            json = json.substring(json.indexOf('|') + 1);
        }
        JsonObject route = object(json.replace('\'', '"'));
        JsonObject module = route.deepCopy();
        module.addProperty("enabled", true);
        WaypointSettings settings = WaypointSettings.parse(modules("animus:navigation", module)).orElseThrow();
        Double[] padded = Arrays.copyOf(draws, draws.length + 24);
        for (int at = draws.length; at < padded.length; at++) padded[at] = (at * 7 % 10) / 10.0;
        ListedRandom random = new ListedRandom(padded);
        WaypointProgress progress = new WaypointProgress(settings, home, random);
        Vec3 at = start;
        List<Object> legs = new ArrayList<>();
        Optional<WaypointProgress.Leg> leg = progress.start(at);
        legs.add(leg(leg, progress, settings));
        for (char act : script.toCharArray()) {
            WaypointProgress.Leg now = leg.orElse(null);
            if (now == null) { legs.add(leg(progress.start(at), progress, settings)); break; }
            if (now.goal() != null && act == 'a') at = now.goal();
            Optional<WaypointProgress.Leg> next = switch (act) {
                case 'a' -> now.pause() ? progress.resume(now, at) : progress.arrived(now, at);
                case 'f' -> progress.failed(now);
                case 'e' -> progress.exact(now);
                default -> progress.resume(now, at);
            };
            legs.add(leg(next, progress, settings));
            if (next.isPresent() || act == 'a' || act == 'f') leg = next;
        }
        cases.add(name, map("route", route, "recordingTicks", json.contains("recording") ? DANCE : null, "home", home, "start", start, "script", script, "draws", random.draws().subList(0, random.used())),
                map("legs", legs, "complete", progress.complete(), "endless", settings.endless(), "used", random.used()));
    }
    /** How long the recording is that the steps play. */
    private static final int DANCE = 80;
    private static Object leg(Optional<WaypointProgress.Leg> found, WaypointProgress progress, WaypointSettings settings) {
        return found.map((WaypointProgress.Leg leg) -> map("goal", leg.goal(), "point", leg.point(), "arrival", leg.arrival(), "wait", leg.waitTicks(), "speed", progress.speed(settings.speed()), "style", Optional.ofNullable(settings.styleTo(leg.arrival())).map(MovementStyle::key),
                "step", leg.step() == null ? null : map("recording", leg.step().recording(), "from", leg.step().fromTick(), "end", leg.step().end(DANCE)))).orElse(null);
    }

    // ---- route-pause ----

    public static PreviewCases routePause() {
        PreviewCases cases = new PreviewCases();
        for (String pause : List.of("{}", "{'playerRange':4}", "{'playerRange':3.5,'onClick':true,'ticks':8,'lockoutTicks':20}", "{'onClick':true,'ticks':10,'lockoutTicks':3}")) {
            JsonObject json = object(pause.replace('\'', '"')), module = new JsonObject();
            module.add("pause", json);
            RoutePause settings = RoutePause.parse(modules("animus:navigation", module)).orElseThrow();
            RoutePause.Clock clock = new RoutePause.Clock();
            List<Object> ticks = new ArrayList<>();
            Set<Integer> presses = Set.of(2, 9, 12, 13, 22, 33);
            for (int tick = 0; tick < 48; tick++) {
                boolean due = !clock.paused(tick) && clock.checkDue(tick), pressed = presses.contains(tick) && clock.pause(settings, tick);
                ticks.add(List.of(due ? 1 : 0, pressed ? 1 : 0, clock.paused(tick) ? 1 : 0));
            }
            cases.add("pause " + pause, map("pause", json, "asked", presses.stream().sorted().toList(), "ticks", 48),
                    map("range", settings.playerRange(), "onClick", settings.onClick(), "stands", settings.ticks(), "lockout", settings.lockoutTicks(), "each", ticks));
        }
        return cases;
    }
}

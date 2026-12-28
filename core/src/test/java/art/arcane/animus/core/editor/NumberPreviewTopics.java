package art.arcane.animus.core.editor;

import art.arcane.animus.core.behavior.BehaviorEngine;
import art.arcane.animus.core.behavior.BehaviorExpression;
import art.arcane.animus.core.behavior.BehaviorValues;
import art.arcane.animus.core.behavior.builtin.BuiltinPreviewTopics;
import art.arcane.animus.core.behavior.trigger.ProximityTracker;
import art.arcane.animus.core.behavior.trigger.TriggerKind;
import art.arcane.animus.core.behavior.trigger.TriggerSettings;
import art.arcane.animus.core.config.BuiltinActionSettings;
import art.arcane.animus.core.config.NpcRuntimeSettings;
import art.arcane.animus.core.config.RigSettings;
import art.arcane.animus.core.control.LookClose;
import art.arcane.animus.core.control.RideSettings;
import art.arcane.animus.core.control.SeatModule;
import art.arcane.animus.core.gui.GuiExpression;
import art.arcane.animus.core.gui.HoloService;
import art.arcane.animus.core.mount.MountDeclaration;
import art.arcane.animus.core.navigation.BodyMobility;
import art.arcane.animus.core.navigation.HomeSettings;
import art.arcane.animus.core.navigation.LongLeg;
import art.arcane.animus.core.navigation.MotionValidator;
import art.arcane.animus.core.navigation.MovementProfile;
import art.arcane.animus.core.navigation.MovementSettings;
import art.arcane.animus.core.navigation.MovementStyle;
import art.arcane.animus.core.navigation.PathPlanner;
import art.arcane.animus.core.navigation.RoutePause;
import art.arcane.animus.core.navigation.WaypointSettings;
import art.arcane.animus.core.npc.BossBarSettings;
import art.arcane.animus.core.npc.HologramStyle;
import art.arcane.animus.core.npc.NpcAppearance;
import art.arcane.animus.core.npc.NpcPose;
import art.arcane.animus.core.npc.ViewerFilter;
import art.arcane.animus.core.presentation.BodyRules;
import art.arcane.animus.core.presentation.DisplayEntity;
import art.arcane.animus.core.rig.RigPlayback;
import art.arcane.animus.core.schedule.ScheduleService;
import art.arcane.animus.core.schedule.ScheduleSettings;
import art.arcane.animus.core.virtual.ViewerSession;
import com.google.gson.JsonParser;
import java.util.Arrays;
import java.util.Locale;
import java.util.Map;
import java.util.Optional;
import java.util.OptionalDouble;
import java.util.Set;
import java.util.stream.Stream;
import static art.arcane.animus.core.editor.PreviewCases.map;

/** The cases of {@code numbers}: what the editor holds of the plugin's constants and lists, and what each body can do. */
final class NumberPreviewTopics {
    private NumberPreviewTopics() {}

    static PreviewCases numbers() {
        PreviewCases cases = new PreviewCases();
        ViewerSession.Limits pressing = PluginNumbers.of("runtime.PersistedNpcService", "VIEWER_LIMITS");
        numbers(cases, "pressing", map("reach", pressing.maximumReach(), "ticks", pressing.minimumActionIntervalNanos() / 50_000_000d));
        ProximityTracker.Limits near = TriggerSettings.DEFAULT.proximityLimits();
        numbers(cases, "coming near", map("every", near.intervalTicks(), "most", near.trackedPerViewer()));
        numbers(cases, "looking", map("every", LookClose.INTERVAL_TICKS, "sightChecks", LookClose.SIGHT_CHECKS));
        LookClose unset = LookClose.changed(null, OptionalDouble.empty(), Optional.empty());
        LookClose.RandomLook around = LookClose.parse(JsonParser.parseString("{\"modules\":{\"" + LookClose.MODULE + "\":{\"randomLook\":{}}}}").getAsJsonObject()).flatMap(LookClose::randomLook).orElseThrow();
        numbers(cases, "looking without settings", map("range", unset.range(), "switchTicks", unset.switchTicks(), "active", around.active(), "delayTicks", around.delayTicks(),
                "yaw", java.util.List.of(around.yawMin(), around.yawMax()), "pitch", java.util.List.of(around.pitchMin(), around.pitchMax())));
        numbers(cases, "moving without settings", map("gravity", MovementSettings.DEFAULT.gravity(), "avoidWater", MovementSettings.DEFAULT.avoidWater(), "openDoors", MovementSettings.DEFAULT.openDoors(),
                "style", MovementSettings.DEFAULT.styling().style().key(), "swims", MovementSettings.DEFAULT.styling().autoSwim(), "crawls", MovementSettings.DEFAULT.styling().autoCrawl()));
        numbers(cases, "pausing a route", map("every", RoutePause.CHECK_TICKS));
        numbers(cases, "a route", map("points", WaypointSettings.MAXIMUM_POINTS, "centres", WaypointSettings.MAXIMUM_WANDER_CENTRES, "guides", WaypointSettings.MAXIMUM_GUIDES,
                "coordinates", WaypointSettings.MAXIMUM_NODES, "wait", WaypointSettings.MAXIMUM_WAIT, "jitter", WaypointSettings.MAXIMUM_JITTER, "weight", WaypointSettings.MAXIMUM_WEIGHT,
                "junctions", WaypointSettings.MAXIMUM_JUNCTIONS, "linkDistance", WaypointSettings.DEFAULT_LINK_DISTANCE, "orders", keys(WaypointSettings.Order.values()), "seeds", keys(WaypointSettings.Seed.values()), "starts", keys(WaypointSettings.StartOffset.values()),
                "modes", keys(MovementProfile.Mode.values()), "fields", WaypointSettings.ROUTE_FIELDS.stream().sorted().toList(), "styles", MovementStyle.keys()));
        numbers(cases, "moving", map("slowest", MovementSettings.MINIMUM_SPEED, "fastest", MovementSettings.MAXIMUM_SPEED, "crawlHeight", MovementStyle.CRAWL_HEIGHT,
                "segment", MotionValidator.MAX_SEGMENT, "cells", PluginNumbers.<Integer>of("navigation.PathPlanner", "CELLS")));
        plan(cases, "a way all the way", LongLeg.DIRECT);
        plan(cases, "a way as far as it goes", LongLeg.SEGMENT);
        numbers(cases, "rigs", map("layers", RigPlayback.LAYERS, "sampleTicks", RigSettings.DEFAULT.sampleTicks()));
        numbers(cases, "holograms", map("row", PluginNumbers.<Double>of("gui.MenuLayout", "TEXT_LINE"), "reach", HoloService.HOLOGRAM_REACH, "slack", HoloService.CLICK_SLACK,
                "letter", PluginNumbers.<Double>of("gui.MenuLayout", "CHARACTER"), "menuReach", PluginNumbers.<Double>of("gui.MenuLayout", "REACH"),
                "readEvery", PluginNumbers.<Double>of("gui.MenuSession", "CONTENT_TICKS")));
        DisplayEntity.Style mark = PluginNumbers.of("quest.QuestMarkers", "STYLE");
        numbers(cases, "quest marks", map("lift", PluginNumbers.<Double>of("quest.QuestMarkers", "LIFT"), "range", PluginNumbers.<Double>of("quest.QuestMarkers", "RANGE"), "scale", mark.scaleX(),
                "offer", PluginNumbers.<String>of("quest.QuestMarkers", "OFFER"), "task", PluginNumbers.<String>of("quest.QuestMarkers", "TASK")));
        numbers(cases, "a day", map("ticks", ScheduleSettings.DAY_TICKS, "every", ScheduleService.STEP_TICKS, "retrySeconds", ScheduleService.RETRY_SECONDS,
                "speed", PluginNumbers.<Double>of("schedule.ScheduleService", "DEFAULT_SPEED"), "eyes", PluginNumbers.<Double>of("schedule.ScheduleService", "EYE"),
                "facing", PluginNumbers.<Double>of("schedule.ScheduleService", "LOOK_DISTANCE")));
        numbers(cases, "how far", map("look", java.util.List.of(LookClose.DEFAULT_RANGE, LookClose.MINIMUM_RANGE, LookClose.MAXIMUM_RANGE), "pause", RoutePause.MAXIMUM_RANGE,
                "mount", java.util.List.of(MountDeclaration.DEFAULT_RANGE, MountDeclaration.MAXIMUM_RANGE), "viewers", ViewerFilter.MAX_RANGE,
                "text", java.util.List.of(HologramStyle.MIN_VIEW_RANGE, HologramStyle.MAX_VIEW_RANGE), "bossBar", java.util.List.of(BossBarSettings.DEFAULT_RANGE, BossBarSettings.MAX_RANGE)));
        TriggerSettings starts = TriggerSettings.DEFAULT;
        numbers(cases, "a town", map("viewDistance", NpcRuntimeSettings.DEFAULT.viewDistance(), "wakeTicks", PluginNumbers.<Integer>of("runtime.RouteNavigator", "AWAKE_RECHECK_TICKS"),
                "homeTicks", HomeSettings.CHECK_TICKS, "fightTicks", HomeSettings.FIGHT_TICKS, "atHome", HomeSettings.AT_HOME, "homeSpeed", PluginNumbers.<Double>of("runtime.HomeTurns", "WALK_SPEED"),
                "rideSpeed", RideSettings.DEFAULT_SPEED, "ridePermission", RideSettings.DEFAULT_PERMISSION, "seatPermission", SeatModule.DEFAULT_PERMISSION,
                "answerRange", PluginNumbers.<Double>of("behavior.builtin.BuiltinCapabilities", "CHOICE_RANGE"), "answerSeconds", BuiltinActionSettings.DEFAULT.choiceLifetimeSeconds(),
                "cooldownTicks", starts.defaultCooldownTicks(), "perNpc", starts.concurrentPerNpc(), "perTrigger", starts.concurrentPerTrigger(),
                "waitsPerNpc", starts.queuePerNpc(), "waitsPerTrigger", starts.queuePerTrigger(), "waitTicks", starts.queueLifetimeTicks()));
        BehaviorEngine.Limits run = BehaviorEngine.Limits.defaults();
        numbers(cases, "a behavior", map("executions", run.executions(), "fibers", run.fibers(), "inFlight", run.inFlight(), "workPerTick", run.workPerTick(), "totalSteps", run.totalSteps(),
                "lifetimeTicks", run.lifetimeTicks(), "callDepth", run.callDepth(), "walkTicks", PluginNumbers.<Integer>of("behavior.builtin.BuiltinCapabilities", "DEFAULT_WAIT_TICKS"),
                "npcOnly", PluginNumbers.<Set<String>>of("behavior.builtin.BuiltinCapabilities", "NPC_ONLY").stream().map((String key) -> "animus:" + key).sorted().toList()));
        numbers(cases, "expressions", map("visits", BehaviorExpression.MAX_VISITS, "text", BehaviorExpression.MAX_TEXT, "items", BehaviorValues.MAX_ITEMS, "keyLength", BehaviorValues.MAX_KEY_LENGTH, "nesting", BehaviorValues.MAX_NESTING,
                "valueBytes", BehaviorValues.MAX_STRING_BYTES, "players", BehaviorExpression.MAX_PLAYERS, "npcs", BehaviorExpression.MAX_NPCS, "guiLength", GuiExpression.MAXIMUM_LENGTH, "guiDepth", GuiExpression.MAXIMUM_DEPTH));
        numbers(cases, "text filled into steps", BuiltinPreviewTopics.holes());
        numbers(cases, "events", Arrays.stream(TriggerKind.values()).collect(java.util.stream.Collectors.toMap(TriggerKind::jsonName, TriggerKind::carriesPlayer, (Boolean one, Boolean two) -> one, java.util.TreeMap::new)));
        numbers(cases, "bodies", map("poses", Arrays.stream(NpcPose.values()).map(NpcPose::key).toList(), "living", BodyRules.LIVING.stream().sorted().toList(), "lines", NpcAppearance.MAX_LINES));
        numbers(cases, "babies", map("types", BodyRules.TYPES.stream().filter(BodyRules::canBeBaby).sorted().toList()));
        for (String type : BodyRules.TYPES.stream().sorted().toList()) for (double width : new double[]{.6, 1, 1.4}) {
            if (width >= 1 && !type.endsWith("horse")) continue;
            cases.add(type.substring(10) + ", " + width + " wide", map("do", "body", "type", type, "width", width, "height", 1.8),
                    map("own", profile(BodyMobility.forBody(type, width, 1.8)), "routes", Stream.of(MovementProfile.Mode.values()).map((MovementProfile.Mode mode) -> profile(BodyMobility.forRoute(type, width, 1.8, mode))).toList(),
                            "falls", BodyMobility.falls(type), "sinks", BodyMobility.sinks(type)));
        }
        return cases;
    }

    private static void numbers(PreviewCases cases, String name, Object out) { cases.add(name, map("do", "numbers"), out); }
    private static void plan(PreviewCases cases, String name, PathPlanner.Limits limits) {
        numbers(cases, name, map("visited", limits.maximumVisitedNodes(), "frontier", limits.maximumFrontier(), "length", limits.maximumPathLength(), "partial", limits.partial()));
    }
    private static java.util.List<String> keys(Enum<?>[] values) { return Arrays.stream(values).map((Enum<?> value) -> value.name().toLowerCase(Locale.ROOT)).toList(); }
    private static Map<String, Object> profile(MovementProfile profile) {
        return map("modes", profile.modes().stream().map((MovementProfile.Mode mode) -> mode.name().toLowerCase(Locale.ROOT)).sorted().toList(), "step", profile.stepHeight(), "jump", profile.jumpHeight(),
                "fall", profile.maximumFall(), "diagonals", profile.diagonals(), "climbs", profile.climbs(), "doors", profile.opensDoors());
    }
}

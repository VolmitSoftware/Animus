package art.arcane.animus.core.behavior.trigger;

import art.arcane.animus.core.control.SeatModule;
import art.arcane.animus.core.editor.PreviewCases;
import art.arcane.animus.core.gui.GuiBinding;
import art.arcane.animus.core.runtime.ClickOrder;
import art.arcane.animus.core.shop.ShopBinding;
import art.arcane.animus.core.virtual.SpatialNpcIndex;
import art.arcane.animus.core.virtual.Vec3;
import art.arcane.animus.core.virtual.VirtualNpcState;
import art.arcane.animus.core.virtual.WorldPosition;
import com.google.gson.JsonParser;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import static art.arcane.animus.core.editor.PreviewCases.map;

/** The cases of {@code click-order}, who gets a click on an NPC, and {@code proximity}, who comes near one. */
public final class TriggerPreviewTopics {
    private static final UUID VIEWER = new UUID(0, 1);
    private TriggerPreviewTopics() {}

    public static PreviewCases clickOrder() {
        PreviewCases cases = new PreviewCases();
        for (int more = 0; more < 16; more++) {
            boolean attack = (more & 1) != 0, sneaking = (more & 2) != 0, offHand = (more & 4) != 0, handedOn = (more & 8) != 0;
            cases.add((sneaking ? "a sneaking " : "a ") + (attack ? "left" : "right") + " click" + (offHand ? " of the off hand" : "") + (handedOn ? " handed to another NPC" : ""),
                    map("do", "order", "attack", attack, "sneaking", sneaking, "mainHand", !offHand, "own", !handedOn), map("takers", ClickOrder.of(attack, sneaking, !offHand, !handedOn)));
        }
        for (TriggerBinding.InteractionFilter filter : TriggerBinding.InteractionFilter.values()) {
            List<String> accepted = new ArrayList<>();
            for (TriggerEvent.Action action : TriggerEvent.Action.values()) for (boolean sneaking : new boolean[]{false, true})
                if (filter.accepts(new TriggerEvent.Interaction(new UUID(0, 2), VIEWER, action, sneaking, TriggerEvent.Hand.MAIN_HAND))) accepted.add((sneaking ? "sneaking " : "") + action.name().toLowerCase(Locale.ROOT));
            cases.add("a trigger for " + filter, map("do", "trigger", "action", filter), map("accepts", accepted));
        }
        for (String side : List.of("", "right", "left", "both")) for (boolean attack : new boolean[]{false, true}) {
            String openOn = side.isEmpty() ? "" : ",\"openOn\":\"" + side + "\"";
            String npc = "{\"modules\":{\"animus:shop\":{\"shop\":\"town:bakery\"" + openOn + "},\"animus:gui\":{\"open\":{\"kind\":\"inventory\",\"id\":\"town:board\"" + openOn + "}}}}";
            cases.add("a shop and a GUI for " + (side.isEmpty() ? "no side" : side) + (attack ? ", left" : ", right"), map("do", "opens", "npc", JsonParser.parseString(npc), "attack", attack),
                    map("shop", ShopBinding.parse(JsonParser.parseString(npc).getAsJsonObject()).orElseThrow().opensOn(attack), "gui", GuiBinding.parse(JsonParser.parseString(npc).getAsJsonObject()).orElseThrow().open().orElseThrow().opensOn(attack)));
        }
        for (String seat : List.of("{}", "{\"click\":\"right\"}", "{\"click\":\"sneak-right\"}", "{\"enabled\":false}")) for (boolean sneaking : new boolean[]{false, true}) {
            String npc = "{\"modules\":{\"animus:seat\":" + seat + "}}";
            cases.add("the seat " + seat + (sneaking ? " sneaking" : ""), map("do", "sits", "npc", JsonParser.parseString(npc), "sneaking", sneaking), map("sits", SeatModule.parse(JsonParser.parseString(npc).getAsJsonObject()).orElseThrow().sitsOn(sneaking)));
        }
        return cases;
    }

    private static final ProximityTracker.Limits LIMITS = new ProximityTracker.Limits(1, 16, 32, 8);
    private static final TriggerBinding.Phase ENTER = TriggerBinding.Phase.ENTER, LEAVE = TriggerBinding.Phase.LEAVE;

    public static PreviewCases proximity() {
        PreviewCases cases = new PreviewCases();
        ProximityTracker.Binding near = new ProximityTracker.Binding("near", ENTER, 8), gone = new ProximityTracker.Binding("gone", LEAVE, 8), close = new ProximityTracker.Binding("close", ENTER, 3);
        near(cases, "in and out around the radius", LIMITS, List.of(near, gone), Set.of(), 20, 8.01, 8, 8.4, 8.5, 7, 8.51, 8.2, 8);
        near(cases, "through two circles", LIMITS, List.of(near, close, gone), Set.of(), 10, 5, 3, 3.6, 2.9, 9);
        near(cases, "a pass every third tick", new ProximityTracker.Limits(3, 16, 32, 8), List.of(near, gone), Set.of(), 5, 20, 20, 20, 5, 5, 5);
        near(cases, "hidden for a while", LIMITS, List.of(near, gone), Set.of(2, 3), 5, 5, 5, 5, 5, 20);
        near(cases, "one circle too many", new ProximityTracker.Limits(1, 16, 32, 1), List.of(near, close, gone), Set.of(), 2, 2, 20, 2);
        near(cases, "only leaving", LIMITS, List.of(gone), Set.of(), 5, 20, 20, 5);
        near(cases, "nothing to notice", LIMITS, List.of(), Set.of(), 5, 20);
        near(cases, "above and below", LIMITS, List.of(near), Set.of(), -8, -8.6, -7.9);
        return cases;
    }
    /** The places are blocks east of the NPC; a negative one is above it. */
    private static void near(PreviewCases cases, String name, ProximityTracker.Limits limits, List<ProximityTracker.Binding> bindings, Set<Integer> hidden, double... places) {
        UUID npc = new UUID(0, 9);
        SpatialNpcIndex index = new SpatialNpcIndex(8);
        VirtualNpcState state = new VirtualNpcState(npc, new WorldPosition("world", new Vec3(0, 64, 0)), .6, 1.8, 20);
        state.spawn();
        index.upsert(state.snapshot());
        int[] tick = {0};
        ProximityTracker tracker = new ProximityTracker(limits, index, (UUID viewer, UUID other) -> hidden.contains(tick[0]));
        Map<UUID, List<ProximityTracker.Binding>> npcs = new LinkedHashMap<>();
        if (!bindings.isEmpty()) npcs.put(npc, bindings);
        ProximityTracker.Plan plan = new ProximityTracker.Plan(npcs, bindings.stream().mapToDouble(ProximityTracker.Binding::radius).max().orElse(0));
        List<Object> events = new ArrayList<>(), at = new ArrayList<>();
        for (double place : places) {
            Vec3 stands = place < 0 ? new Vec3(0, 64 - place, 0) : new Vec3(place, 64, 0);
            List<String> now = new ArrayList<>();
            tracker.tick(plan, List.of(VIEWER), (UUID viewer) -> Optional.of(new WorldPosition("world", stands)), (TriggerEvent event) -> now.add(((TriggerEvent.Proximity) event).binding()));
            events.add(now);
            at.add(stands);
            tick[0]++;
        }
        cases.add(name, map("circles", bindings.stream().map((ProximityTracker.Binding binding) -> map("key", binding.key(), "phase", binding.phase(), "radius", binding.radius())).toList(), "every", limits.intervalTicks(),
                "tracked", limits.trackedPerViewer(), "npc", new Vec3(0, 64, 0), "hidden", hidden.stream().sorted().toList(), "player", at), map("events", events));
    }
}

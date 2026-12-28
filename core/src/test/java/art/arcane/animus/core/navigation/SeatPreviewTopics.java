package art.arcane.animus.core.navigation;

import art.arcane.animus.core.control.RideSteering;
import art.arcane.animus.core.editor.PluginNumbers;
import art.arcane.animus.core.editor.PreviewCases;
import art.arcane.animus.core.mount.SeatGeometry;
import art.arcane.animus.core.navigation.PathPreviewTopics.Blocks;
import art.arcane.animus.core.navigation.VoxelSnapshot.Cell;
import art.arcane.animus.core.npc.NpcPose;
import art.arcane.animus.core.presentation.BodyPose;
import art.arcane.animus.core.presentation.RestingPlacement;
import art.arcane.animus.core.virtual.Vec3;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Random;
import java.util.Set;
import static art.arcane.animus.core.editor.PreviewCases.map;
import static art.arcane.animus.core.navigation.PathPreviewTopics.GROUND;
import static art.arcane.animus.core.navigation.PathPreviewTopics.fill;

/** The cases of {@code ride}, a body that carries another, and of {@code resting}, a body that sits or lies. */
public final class SeatPreviewTopics {
    private static final int CELLS = PluginNumbers.of("runtime.RiderService", "MOTION_CELLS"), STAND_CELLS = PluginNumbers.of("runtime.RiderService", "STAND_CELLS");
    private static final double PLAYER_WIDTH = PluginNumbers.of("runtime.RiderService", "PLAYER_WIDTH"), PLAYER_HEIGHT = PluginNumbers.of("runtime.RiderService", "PLAYER_HEIGHT");
    /** A server tells the plugin where a player is held; so the case says it. */
    private static final double PLAYER_ATTACHMENT = .6;

    private SeatPreviewTopics() {}

    public static PreviewCases ride() {
        PreviewCases cases = new PreviewCases();
        SeatGeometry horse = new SeatGeometry(0, 1.44375, 0, 0), camel = new SeatGeometry(0, 1.745, .5, 0), beside = new SeatGeometry(-.4, .9, -.3, .25);
        for (Map.Entry<String, SeatGeometry> seat : List.of(Map.entry("a horse", horse), Map.entry("a camel", camel), Map.entry("a seat beside", beside))) {
            for (float yaw : new float[]{0, 45, 90, -135, 180, 725}) {
                Vec3 at = new Vec3(3.5, 64, -2.25);
                cases.add("the seat of " + seat.getKey() + " facing " + (int) yaw, map("do", "seat", "seat", seat(seat.getValue()), "at", at, "yaw", yaw, "attachment", PLAYER_ATTACHMENT),
                        map("at", seat.getValue().passengerFeet(at, yaw, PLAYER_ATTACHMENT)));
            }
            for (double height : new double[]{.5, 1.6, 3.2, 9})
                cases.add("the height with a rider on " + seat.getKey() + " " + height + " high", map("do", "height", "seat", seat(seat.getValue()), "height", height, "attachment", PLAYER_ATTACHMENT, "rider", 1.8),
                        map("height", seat.getValue().riderClearance(height, PLAYER_ATTACHMENT, 1.8)));
        }
        cases.add("the height of a rider on a tower", map("do", "height", "seat", List.of(0, 7, 0, 0), "height", 2, "attachment", .6, "rider", 1.8), map("height", new SeatGeometry(0, 7, 0, 0).riderClearance(2, .6, 1.8)));

        MovementProfile walk = new MovementProfile(PathPreviewTopics.WALK, 1.4, 1.6, 1, 1.25, 3, true, false, false), low = new MovementProfile(PathPreviewTopics.WALK, .6, 1.8, .6, .4, 3, true, false, false),
                swim = PathPreviewTopics.body(PathPreviewTopics.SWIM), dive = PathPreviewTopics.body(PathPreviewTopics.DIVE), fly = new MovementProfile(PathPreviewTopics.FLY, .9, .9, .6, 0, 3, true, false, false);
        Vec3 from = new Vec3(.5, 64, .5), to = new Vec3(1.1, 64, .5);
        List<Blocks> flat = List.of(GROUND), east = List.of(GROUND, fill("STONE", 10, 62, -3, 15, 63, 3));
        step(cases, "over level ground", flat, from, to, walk);
        step(cases, "nowhere", flat, from, from, walk);
        step(cases, "up a block by a jump", List.of(GROUND, fill("STONE", 2, 64, -3, 9, 64, 3)), new Vec3(1.2, 64, .5), new Vec3(1.8, 64, .5), walk);
        step(cases, "a block too high for the step", List.of(GROUND, fill("STONE", 1, 64, -3, 9, 64, 3)), from, to, low);
        step(cases, "a slab by the step", List.of(GROUND, fill("OAK_SLAB", 1, 64, -3, 9, 64, 3)), from, to, low);
        step(cases, "against two blocks", List.of(GROUND, fill("STONE", 2, 64, -3, 9, 65, 3)), new Vec3(1.2, 64, .5), new Vec3(1.8, 64, .5), walk);
        step(cases, "up under a low ceiling", List.of(GROUND, fill("STONE", 1, 64, -3, 9, 64, 3), fill("STONE", -2, 66, -3, 0, 66, 3)), new Vec3(.6, 64, .5), new Vec3(1.4, 64, .5), new MovementProfile(PathPreviewTopics.WALK, .6, 1.8, .6, 1.25, 3, true, false, false));
        List<Blocks> cliff = List.of(fill("STONE", -2, 61, -3, 9, 61, 3), fill("STONE", -2, 61, -3, 0, 64, 3)), deep = List.of(fill("STONE", -2, 60, -3, 9, 60, 3), fill("STONE", -2, 61, -3, 0, 64, 3));
        step(cases, "down three blocks", cliff, new Vec3(.5, 65, .5), new Vec3(1.4, 65, .5), low);
        step(cases, "not down four blocks", deep, new Vec3(.5, 65, .5), new Vec3(1.4, 65, .5), low);
        List<Blocks> magma = List.of(GROUND, fill("MAGMA_BLOCK", 1, 63, -3, 1, 63, 3));
        step(cases, "not onto magma", magma, from, new Vec3(1.1, 64, .5), low);
        step(cases, "along magma it stands on", magma, new Vec3(1.5, 64, .5), new Vec3(1.55, 64, .6), low);
        step(cases, "from magma onto more of it", List.of(GROUND, fill("MAGMA_BLOCK", 1, 63, -3, 3, 63, 3)), new Vec3(1.5, 64, .5), new Vec3(2.1, 64, .5), low);
        List<Blocks> pond = List.of(GROUND, fill("WATER", 1, 62, -3, 6, 63, 3));
        step(cases, "a swimmer into the water", pond, from, new Vec3(1.5, 64, .5), swim);
        step(cases, "a swimmer through the water", pond, new Vec3(2.5, 63, .5), new Vec3(3.1, 63, .5), swim);
        step(cases, "a swimmer onto the land", pond, new Vec3(1.5, 63, .5), new Vec3(.6, 63, .5), swim);
        step(cases, "a walker stops at deep water", pond, from, new Vec3(1.5, 64, .5), low);
        step(cases, "a fish through the water", pond, new Vec3(2.5, 63, .5), new Vec3(3.1, 63, .5), dive);
        step(cases, "a fish stays in the water", List.of(GROUND, fill("WATER", 1, 63, -3, 6, 63, 3)), new Vec3(1.6, 63, .5), new Vec3(.6, 64, .5), dive);
        away(cases, "walking to a chunk that is not loaded", east, new Vec3(15.2, 64, .5), new Vec3(15.9, 64, .5), low);
        step(cases, "through the air", flat, new Vec3(.5, 66, .5), new Vec3(1.2, 66.3, .8), fly);
        step(cases, "in the air along the ground", flat, from, to, fly);
        step(cases, "flying down onto the ground", flat, new Vec3(.5, 64.3, .5), new Vec3(1, 63.8, .5), fly);
        step(cases, "flying down onto a slab", List.of(GROUND, fill("OAK_SLAB", 1, 64, -3, 9, 64, 3)), new Vec3(1.4, 64.6, .5), new Vec3(1.8, 64.4, .5), fly);
        step(cases, "flying against the edge of a slab", List.of(GROUND, fill("OAK_SLAB", 1, 64, -3, 9, 64, 3)), new Vec3(.4, 64.2, .5), new Vec3(1.1, 64.2, .5), fly);
        step(cases, "flying against a wall", List.of(GROUND, fill("STONE", 2, 64, -3, 9, 67, 3)), new Vec3(1.2, 65, .5), new Vec3(1.9, 65, .5), fly);
        step(cases, "flying against a wall from the ground", List.of(GROUND, fill("STONE", 2, 64, -3, 9, 67, 3)), new Vec3(1.2, 64, .5), new Vec3(1.9, 64, .5), fly);
        step(cases, "flying up to a ceiling", List.of(GROUND, fill("STONE", -2, 66, -3, 9, 66, 3)), new Vec3(.5, 65, .5), new Vec3(.5, 65.3, .5), fly);
        step(cases, "flying into the water", pond, new Vec3(2.5, 64.2, .5), new Vec3(2.5, 63.8, .5), fly);
        away(cases, "flying to a chunk that is not loaded", east, new Vec3(15.2, 66, .5), new Vec3(15.9, 66, .5), fly);

        for (float yaw : new float[]{0, 90, -30})
            cases.add("places to get off facing " + (int) yaw, map("do", "off", "at", from, "yaw", yaw, "half", .7), map("places", RideSteering.dismountCandidates(from, yaw, .7)));
        List<Blocks> fence = List.of(GROUND, fill("OAK_FENCE", 1, 64, -3, 1, 65, 3)), slab = List.of(GROUND, fill("OAK_SLAB", 1, 64, -3, 9, 64, 3));
        reach(cases, "to an open place", flat, from, new Vec3(1.9, 64, .5), PLAYER_HEIGHT);
        reach(cases, "through a fence", fence, from, new Vec3(1.9, 64, .5), PLAYER_HEIGHT);
        reach(cases, "over a slab", slab, from, new Vec3(1.9, 64.5, .5), PLAYER_HEIGHT);
        for (double high : new double[]{.55, .75}) reach(cases, "over a ledge " + high + " high", List.of(GROUND, new Blocks(new int[]{1, 64, -3, 1, 64, 3}, "CHEST", List.of(new Cell.Box(0, 0, 0, 1, high, 1)), false, null)), from, new Vec3(2.4, 64, .5), PLAYER_HEIGHT);
        reach(cases, "over a slab as a small body", slab, from, new Vec3(1.9, 64, .5), .8);
        Random random = new Random(4);
        for (int room = 0; room < 24; room++) rides(cases, room, List.of(walk, low, swim, dive, fly, new MovementProfile(PathPreviewTopics.WALK, .6, 1.8, .5, 2, 3, true, false, false)), random);
        return cases;
    }
    /** Steps and dismounts all over a room of blocks thrown together. */
    private static void rides(PreviewCases cases, int room, List<MovementProfile> bodies, Random random) {
        List<Blocks> blocks = PathPreviewTopics.thrown(random);
        List<Object> steps = new ArrayList<>(), found = new ArrayList<>(), offs = new ArrayList<>(), reached = new ArrayList<>();
        for (int at = 0; at < 48; at++) {
            MovementProfile body = bodies.get(at % bodies.size());
            Vec3 from = PathPreviewTopics.spot(random, false);
            Vec3 to = from.add(new Vec3((random.nextInt(9) - 4) / 6d, body.supports(MovementProfile.Mode.FLY) ? (random.nextInt(5) - 2) / 5d : 0, (random.nextInt(9) - 4) / 6d));
            RideSteering.Result result = RideSteering.probe(body, CELLS, PathPreviewTopics.room(blocks, false)::cell).check(from, to);
            steps.add(List.of(from, to, at % bodies.size()));
            found.add(List.of(result.outcome(), result.position(), result.grounded()));
        }
        cases.add("steps in room " + room, map("do", "steps", "blocks", json(blocks), "bodies", bodies.stream().map(SeatPreviewTopics::body).toList(), "steps", steps), map("found", found));
        for (int at = 0; at < 24; at++) {
            Vec3 from = PathPreviewTopics.spot(random, false), to = from.add(new Vec3((random.nextInt(9) - 4) / 3d, (random.nextInt(5) - 2) / 4d, (random.nextInt(9) - 4) / 3d));
            double height = List.of(PLAYER_HEIGHT, .8, 1.2).get(at % 3);
            offs.add(List.of(from, to, height));
            reached.add(RideSteering.reachable(from, to, PLAYER_WIDTH, height, STAND_CELLS, PathPreviewTopics.room(blocks, false)::cell));
        }
        cases.add("getting off in room " + room, map("do", "reaches", "blocks", json(blocks), "width", PLAYER_WIDTH, "offs", offs), map("reached", reached));
    }
    private static Map<String, Object> body(MovementProfile body) {
        return map("modes", body.modes().stream().sorted().toList(), "width", body.width(), "height", body.height(), "step", body.stepHeight(), "jump", body.jumpHeight());
    }

    private static List<Double> seat(SeatGeometry seat) { return List.of(seat.seatX(), seat.seatY(), seat.seatZ(), seat.vehicleAttachmentY()); }

    private static void step(PreviewCases cases, String name, List<Blocks> blocks, Vec3 from, Vec3 to, MovementProfile body) { step(cases, name, blocks, false, from, to, body); }
    private static void away(PreviewCases cases, String name, List<Blocks> blocks, Vec3 from, Vec3 to, MovementProfile body) { step(cases, name, blocks, true, from, to, body); }
    private static void step(PreviewCases cases, String name, List<Blocks> blocks, boolean missing, Vec3 from, Vec3 to, MovementProfile body) {
        RideSteering.Result result = RideSteering.probe(body, CELLS, PathPreviewTopics.room(blocks, missing)::cell).check(from, to);
        Set<MovementProfile.Mode> modes = body.modes();
        cases.add(name, map("do", "step", "blocks", json(blocks), "missing", missing ? true : null, "from", from, "to", to, "modes", modes.stream().sorted().toList(), "width", body.width(), "height", body.height(),
                "step", body.stepHeight(), "jump", body.jumpHeight()), map("outcome", result.outcome(), "at", result.position(), "grounded", result.grounded()));
    }
    private static void reach(PreviewCases cases, String name, List<Blocks> blocks, Vec3 from, Vec3 to, double height) {
        cases.add(name, map("do", "reach", "blocks", json(blocks), "from", from, "to", to, "width", PLAYER_WIDTH, "height", height),
                map("reaches", RideSteering.reachable(from, to, PLAYER_WIDTH, height, STAND_CELLS, PathPreviewTopics.room(blocks, false)::cell)));
    }
    private static List<Map<String, Object>> json(List<Blocks> blocks) { return blocks.stream().map(Blocks::json).toList(); }

    private static final Cell.Box SLAB = new Cell.Box(0, 0, 0, 1, .5, 1);
    private static Blocks stair(Cell.Box... raised) {
        List<Cell.Box> boxes = new java.util.ArrayList<>(List.of(SLAB));
        boxes.addAll(List.of(raised));
        return new Blocks(new int[]{0, 64, 0, 0, 64, 0}, "OAK_STAIRS", boxes, false, null);
    }

    public static PreviewCases resting() {
        PreviewCases cases = new PreviewCases();
        Vec3 feet = new Vec3(.3, 64, .6), inside = new Vec3(.3, 64.5, .6), top = new Vec3(.3, 65, .6);
        sit(cases, "on the ground", List.of(GROUND), feet);
        sit(cases, "a little over the ground", List.of(GROUND), new Vec3(.3, 64.4, .6));
        sit(cases, "high over the ground", List.of(GROUND), new Vec3(.3, 64.7, .6));
        sit(cases, "in the air", List.of(GROUND), new Vec3(.3, 66, .6));
        sit(cases, "on a slab", List.of(GROUND, fill("OAK_SLAB", 0, 64, 0)), inside);
        sit(cases, "on a carpet", List.of(GROUND, fill("WHITE_CARPET", 0, 64, 0)), new Vec3(.3, 64.0625, .6));
        sit(cases, "in a fence", List.of(GROUND, fill("OAK_FENCE", 0, 64, 0)), feet);
        sit(cases, "on a fence", List.of(GROUND, fill("OAK_FENCE", 0, 64, 0)), new Vec3(.3, 65.5, .6));
        sit(cases, "on a ladder", List.of(GROUND, fill("LADDER", 0, 64, 0)), feet);
        sit(cases, "in water", List.of(GROUND, fill("WATER", 0, 64, 0)), feet);
        Map<String, Blocks> stairs = Map.of("raised to the east", stair(new Cell.Box(.5, .5, 0, 1, 1, 1)), "raised to the west", stair(new Cell.Box(0, .5, 0, .5, 1, 1)),
                "raised to the south", stair(new Cell.Box(0, .5, .5, 1, 1, 1)), "raised to the north", stair(new Cell.Box(0, .5, 0, 1, 1, .5)),
                "raised in one corner", stair(new Cell.Box(0, .5, 0, .5, 1, .5)), "raised in three corners", stair(new Cell.Box(.5, .5, 0, 1, 1, 1), new Cell.Box(0, .5, .5, .5, 1, 1)),
                "raised in two far corners", stair(new Cell.Box(0, .5, 0, .5, 1, .5), new Cell.Box(.5, .5, .5, 1, 1, 1)));
        stairs.entrySet().stream().sorted(Map.Entry.comparingByKey()).forEach((Map.Entry<String, Blocks> stair) -> {
            sit(cases, "on a stair " + stair.getKey(), List.of(GROUND, stair.getValue()), inside);
            sit(cases, "on top of a stair " + stair.getKey(), List.of(GROUND, stair.getValue()), top);
        });
        Blocks hanging = new Blocks(new int[]{0, 64, 0, 0, 64, 0}, "OAK_STAIRS", List.of(new Cell.Box(0, .5, 0, 1, 1, 1), new Cell.Box(.5, 0, 0, 1, .5, 1)), false, null),
                split = new Blocks(new int[]{0, 64, 0, 0, 64, 0}, "OAK_STAIRS", List.of(new Cell.Box(.5, .5, 0, 1, 1, 1), new Cell.Box(0, 0, 0, .5, .5, 1), new Cell.Box(.5, 0, 0, 1, .5, 1)), false, null),
                odd = new Blocks(new int[]{0, 64, 0, 0, 64, 0}, "OAK_STAIRS", List.of(SLAB, new Cell.Box(.5, .5, 0, 1, .8, 1)), false, null);
        sit(cases, "on a stair upside down", List.of(GROUND, hanging), top);
        sit(cases, "on a stair in other boxes", List.of(GROUND, split), inside);
        sit(cases, "on a step that is no stair", List.of(GROUND, odd), new Vec3(.3, 64.8, .6));
        Vec3 away = new Vec3(16.5, 64, .5);
        cases.add("sitting where no chunk is loaded", map("do", "seat", "blocks", json(List.of(GROUND)), "missing", true, "feet", away), seat(RestingPlacement.seat(away, PathPreviewTopics.room(List.of(GROUND), true)::cell)));

        BodyPose base = new BodyPose("world", 1.5, 64, -2.5, 30, 75, 12, true);
        Map<String, RestingPlacement.Seat> seats = Map.of("a seat", new RestingPlacement.Seat(new Vec3(1.5, 64.025, -2.5), false, 0), "a stair", new RestingPlacement.Seat(new Vec3(1.623, 64.525, -2.5), true, -90));
        for (NpcPose pose : NpcPose.values()) {
            for (double scale : new double[]{1, 2.5}) shown(cases, pose + " at scale " + scale, pose, base, scale, null);
            seats.entrySet().stream().sorted(Map.Entry.comparingByKey()).forEach((Map.Entry<String, RestingPlacement.Seat> seat) -> shown(cases, pose + " with " + seat.getKey(), pose, base, 1, seat.getValue()));
        }
        return cases;
    }

    private static void sit(PreviewCases cases, String name, List<Blocks> blocks, Vec3 feet) {
        cases.add("sitting " + name, map("do", "seat", "blocks", json(blocks), "feet", feet), seat(RestingPlacement.seat(feet, PathPreviewTopics.room(blocks, false)::cell)));
    }
    private static Map<String, Object> seat(RestingPlacement.Seat seat) { return map("at", seat.at(), "yaw", seat.turned() ? seat.yaw() : null); }
    private static void shown(PreviewCases cases, String name, NpcPose pose, BodyPose base, double scale, RestingPlacement.Seat seat) {
        BodyPose shown = RestingPlacement.shown(pose, base, scale, seat);
        cases.add(name, map("do", "shown", "pose", pose, "at", new Vec3(base.x(), base.y(), base.z()), "yaw", base.yaw(), "head", base.headYaw(), "pitch", base.pitch(), "scale", scale,
                "seat", seat == null ? null : seat(seat)), map("at", new Vec3(shown.x(), shown.y(), shown.z()), "yaw", shown.yaw(), "head", shown.headYaw(), "pitch", shown.pitch()));
    }
}

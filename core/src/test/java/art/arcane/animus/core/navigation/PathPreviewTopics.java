package art.arcane.animus.core.navigation;

import art.arcane.animus.core.editor.PluginNumbers;
import art.arcane.animus.core.editor.PreviewCases;
import art.arcane.animus.core.navigation.VoxelSnapshot.Cell;
import art.arcane.animus.core.runtime.RouteRules;
import art.arcane.animus.core.virtual.Vec3;
import art.arcane.animus.core.virtual.WorldPosition;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Random;
import java.util.Set;
import static art.arcane.animus.core.editor.PreviewCases.map;

/** The cases of the topic {@code path}: the way over blocks and the steps along it. */
public final class PathPreviewTopics {
    private PathPreviewTopics() {}

    static final Set<MovementProfile.Mode> WALK = Set.of(MovementProfile.Mode.WALK), SWIM = Set.of(MovementProfile.Mode.WALK, MovementProfile.Mode.SWIM),
            DIVE = Set.of(MovementProfile.Mode.SWIM), FLY = Set.of(MovementProfile.Mode.FLY);
    private static final PathPlanner.Limits LIMITS = LongLeg.DIRECT;

    /** Blocks of one kind filling a box; {@code open} is their shape once opened. */
    record Blocks(int[] at, String block, List<Cell.Box> boxes, boolean waterlogged, List<Cell.Box> open) {
        Map<String, Object> json() { return map("at", at, "block", block, "boxes", boxes(boxes), "waterlogged", waterlogged ? true : null, "open", open == null ? null : boxes(open)); }
        private static List<double[]> boxes(List<Cell.Box> boxes) { return boxes.stream().map((Cell.Box box) -> new double[]{box.minX(), box.minY(), box.minZ(), box.maxX(), box.maxY(), box.maxZ()}).toList(); }
    }
    private static final Cell.Box FULL = new Cell.Box(0, 0, 0, 1, 1, 1), SLAB = new Cell.Box(0, 0, 0, 1, .5, 1);

    static Blocks fill(String block, int... at) {
        List<Cell.Box> boxes = switch (block) {
            case "WATER", "LAVA", "AIR", "FIRE" -> List.of();
            case "OAK_SLAB" -> List.of(SLAB);
            case "OAK_STAIRS" -> List.of(SLAB, new Cell.Box(.5, .5, 0, 1, 1, 1));
            case "OAK_FENCE" -> List.of(new Cell.Box(.375, 0, .375, .625, 1.5, .625));
            case "WHITE_CARPET" -> List.of(new Cell.Box(0, 0, 0, 1, .0625, 1));
            case "LADDER" -> List.of(new Cell.Box(0, 0, 0, .1875, 1, 1));
            case "OAK_DOOR", "IRON_DOOR" -> List.of(new Cell.Box(0, 0, 0, .1875, 1, 1));
            case "OAK_TRAPDOOR" -> List.of(new Cell.Box(0, 0, 0, 1, .1875, 1));
            case "SCAFFOLDING" -> List.of(FULL);
            default -> List.of(FULL);
        };
        List<Cell.Box> open = CollisionCells.opening(block).map((CollisionCells.Opening kind) -> CollisionCells.openShape(kind, "EAST", false)).orElse(null);
        int[] box = at.length == 6 ? at : new int[]{at[0], at[1], at[2], at[0], at[1], at[2]};
        return new Blocks(box, block, boxes, false, open);
    }
    static final Blocks GROUND = fill("STONE", -2, 61, -3, 9, 63, 3);

    /** A room of 12 by 16 by 7 blocks from -2 58 -3; {@code missing} leaves the chunk east of it out. */
    static VoxelSnapshot room(List<Blocks> blocks, boolean missing) {
        VoxelSnapshot.Builder builder = new VoxelSnapshot.Builder("world", -2, 58, -3, missing ? 20 : 12, 16, 7).fill(Cell.AIR);
        for (int x = -1; x <= (missing ? 1 : 0); x++) for (int z = -1; z <= 0; z++) if (x < 1) builder.availableChunk(x, z);
        for (Blocks fill : blocks) {
            Cell cell = CollisionCells.classify(fill.block(), fill.boxes(), fill.waterlogged(), fill.open());
            for (int x = fill.at()[0]; x <= fill.at()[3]; x++) for (int y = fill.at()[1]; y <= fill.at()[4]; y++) for (int z = fill.at()[2]; z <= fill.at()[5]; z++) builder.set(x, y, z, cell);
        }
        return builder.build();
    }
    static MovementProfile body(Set<MovementProfile.Mode> modes) { return new MovementProfile(modes, .6, 1.8, .6, 1.25, 3, true, modes.contains(MovementProfile.Mode.WALK), false); }

    public static PreviewCases path() {
        PreviewCases cases = new PreviewCases();
        MovementProfile walk = body(WALK), swim = body(SWIM), dive = body(DIVE), fly = body(FLY);
        MovementProfile doors = new MovementProfile(WALK, .6, 1.8, .6, 1.25, 3, true, true, true), horse = new MovementProfile(WALK, 1.4, 1.6, 1, 1.25, 3, true, true, false),
                crawl = new MovementProfile(WALK, .6, .6, .6, 1.25, 3, true, true, false), straight = new MovementProfile(WALK, .6, 1.8, .6, 1.25, 3, false, false, false),
                daring = new MovementProfile(WALK, .6, 1.8, .6, 1.25, 5, true, true, false), stiff = new MovementProfile(WALK, .6, 1.8, .6, 0, 0, true, false, false);
        Vec3 from = new Vec3(.5, 64, .5), to = new Vec3(5.5, 64, .5);
        List<Blocks> flat = List.of(GROUND);
        plan(cases, "level ground", flat, from, to, walk, LIMITS, .2);
        plan(cases, "the place itself", flat, from, from, walk, LIMITS, .2);
        plan(cases, "from beside the middle of a block", flat, new Vec3(.2, 64, .9), new Vec3(5.1, 64, 2.7), walk, LIMITS, .25);
        plan(cases, "a corner to corner way", flat, from, new Vec3(3.5, 64, 2.5), walk, LIMITS, .3);
        plan(cases, "without diagonals", flat, from, new Vec3(3.5, 64, 2.5), straight, LIMITS, 1);
        List<Blocks> wall = List.of(GROUND, fill("STONE", 3, 64, -3, 3, 66, 1));
        plan(cases, "around a wall", wall, from, to, walk, LIMITS, .2);
        plan(cases, "over a wall by flying", wall, from, to, fly, LIMITS, .4);
        plan(cases, "a closed wall", List.of(GROUND, fill("STONE", 3, 64, -3, 3, 68, 3)), from, to, walk, LIMITS, .2);
        List<Blocks> block = List.of(GROUND, fill("STONE", 3, 64, -3, 9, 64, 3));
        plan(cases, "up one block", block, from, new Vec3(5.5, 65, .5), walk, LIMITS, .2);
        plan(cases, "down one block", block, new Vec3(5.5, 65, .5), from, walk, LIMITS, .2);
        plan(cases, "up one block with a long step", block, from, new Vec3(5.5, 65, .5), horse, LIMITS, .2);
        plan(cases, "up one block without a jump", block, from, new Vec3(5.5, 65, .5), stiff, LIMITS, .2);
        plan(cases, "up under a low ceiling", List.of(GROUND, fill("STONE", 3, 64, -3, 9, 64, 3), fill("STONE", -2, 66, -3, 3, 66, 3)), from, new Vec3(5.5, 65, .5), walk, LIMITS, .2);
        List<Blocks> stairs = List.of(GROUND, fill("OAK_SLAB", 2, 64, -3, 2, 64, 3), fill("OAK_STAIRS", 3, 64, -3, 3, 64, 3), fill("STONE", 4, 64, -3, 9, 64, 3), fill("WHITE_CARPET", 5, 65, -3, 6, 65, 3));
        plan(cases, "over a slab, a stair and a carpet", stairs, from, new Vec3(6.5, 65, .5), walk, LIMITS, .2);
        plan(cases, "down over them", stairs, new Vec3(6.5, 65.0625, .5), from, walk, LIMITS, .2);
        plan(cases, "ending on a slab", stairs, from, new Vec3(2.5, 64, .5), walk, LIMITS, .3);
        plan(cases, "from inside a slab", stairs, new Vec3(2.3, 64, .5), new Vec3(5.5, 65, .5), walk, LIMITS, .2);
        plan(cases, "from a little above the ground", flat, new Vec3(.3, 64.4, .5), to, walk, LIMITS, .2);
        List<Blocks> cliff = List.of(fill("STONE", -2, 61, -3, 9, 61, 3), fill("STONE", -2, 62, -3, 2, 64, 3));
        plan(cases, "down three blocks", cliff, new Vec3(.5, 65, .5), new Vec3(5.5, 62, .5), walk, LIMITS, .5);
        List<Blocks> high = List.of(fill("STONE", -2, 61, -3, 9, 61, 3), fill("STONE", -2, 62, -3, 2, 65, 3));
        plan(cases, "a drop of four blocks is too far", high, new Vec3(.5, 66, .5), new Vec3(5.5, 62, .5), walk, LIMITS, .5);
        plan(cases, "a drop of four blocks for the daring", high, new Vec3(.5, 66, .5), new Vec3(5.5, 62, .5), daring, LIMITS, .5);
        List<Blocks> slabs = List.of(fill("STONE", -2, 61, -3, 2, 64, 3), fill("OAK_SLAB", 3, 61, -3, 9, 61, 3));
        plan(cases, "down three blocks and a half", slabs, new Vec3(.5, 65, .5), new Vec3(5.5, 61, .5), walk, LIMITS, .5);
        plan(cases, "down four blocks and a half", List.of(fill("STONE", -2, 61, -3, 2, 65, 3), fill("OAK_SLAB", 3, 61, -3, 9, 61, 3)), new Vec3(.5, 66, .5), new Vec3(5.5, 61, .5), walk, LIMITS, .5);
        plan(cases, "a fence is too high", List.of(GROUND, fill("OAK_FENCE", 3, 64, -3, 3, 64, 3), fill("STONE", 3, 63, -3, 3, 63, 3)), from, to, horse, LIMITS, .2);
        List<Blocks> river = List.of(GROUND, fill("WATER", 2, 62, -3, 4, 63, 3));
        plan(cases, "a river stops a walker", river, from, to, walk, LIMITS, .2);
        plan(cases, "a swimmer crosses it", river, from, to, swim, LIMITS, .2);
        plan(cases, "wading through one layer", List.of(GROUND, fill("WATER", 2, 63, -3, 4, 63, 3)), from, to, walk, LIMITS, .2);
        plan(cases, "under water", List.of(fill("WATER", -2, 62, -3, 9, 66, 3), fill("STONE", 2, 62, -3, 2, 64, 3)), new Vec3(.5, 63, .5), new Vec3(5.5, 63, .5), dive, LIMITS, .2);
        plan(cases, "a fish on land", flat, from, to, dive, LIMITS, .2);
        plan(cases, "flying onto a slab", List.of(GROUND, fill("OAK_SLAB", 3, 64, 0)), new Vec3(.5, 66, .5), new Vec3(3.5, 64.5, .5), fly, LIMITS, .4);
        plan(cases, "flying around water", List.of(GROUND, fill("WATER", 2, 64, -3, 3, 65, 3)), from, to, fly, LIMITS, .4);
        List<Blocks> ladder = List.of(GROUND, fill("STONE", 3, 64, -3, 9, 66, 3), fill("LADDER", 2, 64, 0, 2, 66, 0));
        plan(cases, "up a ladder", ladder, from, new Vec3(5.5, 67, .5), walk, LIMITS, .2);
        plan(cases, "down a ladder", ladder, new Vec3(5.5, 67, .5), from, walk, LIMITS, .2);
        plan(cases, "holding a ladder at the end", ladder, from, new Vec3(2.5, 65, .5), walk, LIMITS, .2);
        plan(cases, "a ladder for one who does not climb", ladder, from, new Vec3(5.5, 67, .5), straight, LIMITS, .2);
        List<Blocks> tower = List.of(GROUND, fill("STONE", -2, 64, -3, 2, 68, 0)), pool = List.of(GROUND, fill("STONE", -2, 64, -3, 2, 68, 3), fill("WATER", 0, 67, -1, 2, 68, 1));
        Vec3 up = new Vec3(.5, 69, .5), down = new Vec3(6.5, 64, .5);
        for (int side = 0; side <= 1; side++) for (Map.Entry<String, MovementProfile> one : List.of(Map.entry("a climber", walk), Map.entry("one who does not climb", stiff), Map.entry("a swimmer", swim)))
            plan(cases, one.getKey() + " off a tower with a ladder " + (side == 0 ? "beside" : "across the corner"), with(tower, fill("LADDER", 3, 64, side, 3, 69, side)), up, down, one.getValue(), LIMITS, .3);
        for (int top = 67; top <= 69; top++)
            plan(cases, "out of a pool with a ladder up to " + top, with(pool, fill("LADDER", 3, 64, 0, 3, top, 0)), new Vec3(1.5, 67, .5), down, swim, LIMITS, .3);
        plan(cases, "up scaffolding", List.of(GROUND, fill("SCAFFOLDING", 2, 64, 0, 2, 65, 0)), from, new Vec3(2.5, 66, .5), walk, LIMITS, .2);
        for (String door : List.of("OAK_DOOR", "IRON_DOOR")) {
            List<Blocks> house = List.of(GROUND, fill("STONE", 3, 64, -3, 3, 67, 3), fill(door, 3, 64, 0, 3, 65, 0));
            plan(cases, "through " + door + " opening doors", house, from, to, doors, LIMITS, .2);
            plan(cases, "through " + door + " without opening", house, from, to, walk, LIMITS, .2);
        }
        plan(cases, "over a trapdoor", List.of(GROUND, fill("OAK_TRAPDOOR", 3, 64, -3, 3, 64, 3)), from, to, walk, LIMITS, .2);
        plan(cases, "around magma", List.of(GROUND, fill("MAGMA_BLOCK", 2, 63, -3, 3, 63, 1)), from, to, walk, LIMITS, .2);
        plan(cases, "out of magma", List.of(GROUND, fill("MAGMA_BLOCK", 0, 63, 0, 1, 63, 0)), from, to, walk, LIMITS, .2);
        plan(cases, "into fire", List.of(GROUND, fill("FIRE", 5, 64, 0)), from, to, walk, LIMITS, .2);
        plan(cases, "crawling through a gap", List.of(GROUND, fill("STONE", 2, 65, -3, 4, 68, 3)), from, to, crawl, LIMITS, .1);
        plan(cases, "the same gap standing", List.of(GROUND, fill("STONE", 2, 65, -3, 4, 68, 3)), from, to, walk, LIMITS, .1);
        plan(cases, "a wide body in a narrow gap", List.of(GROUND, fill("STONE", 3, 64, -3, 3, 67, -1), fill("STONE", 3, 64, 1, 3, 67, 3)), from, to, horse, LIMITS, .2);
        plan(cases, "a goal that names the ground", flat, from, new Vec3(5.5, 63, .5), walk, LIMITS, .2);
        plan(cases, "a goal in the air", flat, from, new Vec3(5.5, 66, .5), walk, LIMITS, .2);
        plan(cases, "a start in a wall", List.of(GROUND, fill("STONE", 0, 64, 0, 0, 65, 0)), from, to, walk, LIMITS, .2);
        plan(cases, "few places to visit", wall, from, to, walk, new PathPlanner.Limits(5, 2000, 200), .2);
        plan(cases, "few places to remember", flat, from, to, walk, new PathPlanner.Limits(2000, 6, 200), .2);
        plan(cases, "a short way at most", flat, from, to, walk, new PathPlanner.Limits(2000, 2000, 4), .2);
        PathPlanner.Limits partial = LongLeg.SEGMENT, few = new PathPlanner.Limits(5, 2000, 200, true);
        plan(cases, "toward a goal outside", flat, from, new Vec3(40.5, 64, .5), walk, partial, .5);
        plan(cases, "toward a goal behind a closed wall", List.of(GROUND, fill("STONE", 3, 64, -3, 3, 68, 3)), from, to, walk, partial, .5);
        plan(cases, "toward a goal with few places to visit", flat, from, to, walk, few, .5);
        plan(cases, "nowhere to go", List.of(GROUND, fill("STONE", -1, 64, -1, 1, 66, 1), fill("AIR", 0, 64, 0, 0, 65, 0)), from, to, walk, partial, .5);
        planned(cases, "a chunk that is not loaded", room(List.of(GROUND, fill("STONE", 10, 62, -3, 15, 63, 3)), true), List.of(GROUND, fill("STONE", 10, 62, -3, 15, 63, 3)), true, from, new Vec3(17.5, 64, .5), walk, LIMITS, .5);
        planned(cases, "toward a chunk that is not loaded", room(List.of(GROUND, fill("STONE", 10, 62, -3, 15, 63, 3)), true), List.of(GROUND, fill("STONE", 10, 62, -3, 15, 63, 3)), true, from, new Vec3(17.5, 64, .5), walk, partial, .5);

        for (double pace : new double[]{.7, 1}) {
            plan(cases, "level ground in steps of " + pace, flat, new Vec3(.2, 64, .9), new Vec3(5.1, 64, 2.7), walk, LIMITS, pace);
            plan(cases, "over a slab, a stair and a carpet in steps of " + pace, stairs, from, new Vec3(6.5, 65, .5), walk, LIMITS, pace);
            plan(cases, "down three blocks in steps of " + pace, cliff, new Vec3(.5, 65, .5), new Vec3(5.5, 62, .5), walk, LIMITS, pace);
        }
        towns(cases, List.of(walk, swim, doors, horse, crawl, straight, daring, stiff, fly, dive));
        pools(cases, List.of(swim, dive, walk));
        edges(cases, List.of(walk, fly, doors, swim, crawl));
        MovementProfile level = new MovementProfile(FLY, .6, 1.8, .6, 1.25, 3, false, false, false), small = new MovementProfile(FLY, .4, .6, .6, 1.25, 3, true, false, false),
                still = new MovementProfile(SWIM, .6, 1.8, .6, 1.25, 3, false, true, false), leaper = new MovementProfile(WALK, .6, 1.8, .5, 2.25, 1, true, true, false),
                heavy = new MovementProfile(WALK, .6, 1.8, .6, .6, 2, true, true, false), strider = new MovementProfile(WALK, .6, 1.8, 1, 1.25, 0, true, true, false);
        hills(cases, "ladders", List.of("LADDER", "LADDER", "SCAFFOLDING", "WATER", "STONE"), List.of(walk, swim, still, leaper));
        hills(cases, "slabs", List.of("OAK_SLAB", "OAK_SLAB", "WHITE_CARPET", "OAK_TRAPDOOR", "OAK_FENCE", "STONE"), List.of(fly, small, level, leaper));
        hills(cases, "fire", List.of("MAGMA_BLOCK", "MAGMA_BLOCK", "FIRE", "FIRE", "OAK_SLAB", "LAVA"), List.of(walk, small, swim, strider));
        hills(cases, "ledges", List.of("STONE", "OAK_SLAB", "OAK_STAIRS", "WHITE_CARPET", "OAK_TRAPDOOR", "AIR"), List.of(walk, leaper, heavy, strider, daring, stiff));
        List<Object> deep = new ArrayList<>();
        for (int drop = 1; drop <= 200; drop++) deep.add(List.of("rest", new Vec3(.3, 64, .3), 4.0, 1.8, false, .6, drop, false));
        for (int drop = 230; drop <= 270; drop++) deep.add(List.of("rest", new Vec3(0, 64, 0), 4.0, 1.8, false, .6, drop, false));
        rests(cases, "how deep a wide body looks", flat, false, deep);

        Random odd = new Random(16);
        for (int count : new int[]{Cell.MAX_BOXES - 1, Cell.MAX_BOXES + 4}) for (int cell = 0; cell < 4; cell++) {
            List<Cell.Box> bits = new ArrayList<>();
            for (int at = 0; at < count; at++) {
                double x = (3 + odd.nextInt(6)) / 16d, y = (3 + odd.nextInt(6)) / 16d, z = (3 + odd.nextInt(6)) / 16d;
                bits.add(new Cell.Box(x, y, z, x + (1 + odd.nextInt(4)) / 16d, y + (1 + odd.nextInt(4)) / 16d, z + (1 + odd.nextInt(4)) / 16d));
            }
            List<Blocks> chain = List.of(GROUND, new Blocks(new int[]{3, 65, 0, 3, 65, 0}, "CHAIN", bits, false, null));
            List<Object> past = new ArrayList<>();
            for (int at = 0; at < 60; at++) {
                Vec3 near = new Vec3(3 + odd.nextInt(17) / 16d, 65 + (odd.nextInt(20) - 2) / 16d, odd.nextInt(17) / 16d);
                past.add(List.of(near, near.add(new Vec3((odd.nextInt(5) - 2) / 16d, (odd.nextInt(5) - 2) / 16d, (odd.nextInt(5) - 2) / 16d)), .125, .125, MotionValidator.Medium.AIR, false));
            }
            moves(cases, "past " + count + " small boxes, " + cell, chain, false, past);
        }
        List<Object> strange = new ArrayList<>();
        for (double[] hull : new double[][]{{0, 1.8}, {-1, 1.8}, {.6, 0}, {.6, -1}, {4, 1}, {4.01, 1}, {.6, 4}, {.6, 8.01}, {.01, .01}})
            strange.add(List.of(from, new Vec3(1.5, 64, .5), hull[0], hull[1], MotionValidator.Medium.GROUND, true));
        for (double far : new double[]{MotionValidator.MAX_SEGMENT - .01, MotionValidator.MAX_SEGMENT, MotionValidator.MAX_SEGMENT + .01})
            strange.add(List.of(from, from.add(new Vec3(far, 0, 0)), .6, 1.8, MotionValidator.Medium.GROUND, true));
        moves(cases, "bodies and steps of odd sizes", flat, false, strange);

        for (int far : new int[]{2, 9}) {
            List<PathPlanner.Step> path = new PathPlanner().plan(room(flat, false), BlockPos.containing(from), new BlockPos(far, 64, 0), walk, LIMITS, () -> false).path();
            for (double at : far == 2 ? new double[]{.5, 1.7, 2.5, 4} : new double[]{.5, 1, 1.1, 2, 2.4, 5.5, 7.4, 9, 9.5}) {
                List<PathPlanner.Step> ahead = RouteRules.ahead(path, new Vec3(at, 64, .5));
                cases.add("ahead of a body at " + at + " of " + far, map("do", "ahead", "path", path.stream().map(PathPlanner.Step::point).toList(), "at", new Vec3(at, 64, .5)), map("from", path.size() - ahead.size()));
            }
        }
        for (MovementProfile.Mode mode : MovementProfile.Mode.values()) for (int[] at : new int[][]{{0, 64, 0}, {0, 63, 0}, {3, 62, 0}, {5, 64, 0}, {7, 64, 0}, {20, 64, 0}}) {
            List<Blocks> ground = List.of(GROUND, fill("STONE", 3, 62, 0, 3, 65, 0), fill("OAK_SLAB", 5, 64, 0), fill("WATER", 7, 64, 0, 7, 66, 0));
            Vec3 goal = new Vec3(at[0] + .5, at[1], at[2] + .5);
            WorldPosition target = RouteRules.stuckTarget(new WorldPosition("world", goal), mode, .6, 1.8, room(ground, false)::cell);
            cases.add("a stuck " + mode + " body sent to " + at[0] + " " + at[1], map("do", "stuck", "mode", mode, "blocks", json(ground), "goal", goal), map("to", target.point()));
        }
        for (int count : new int[]{2, Cell.MAX_BOXES, Cell.MAX_BOXES + 1}) {
            List<Cell.Box> sides = new ArrayList<>();
            for (int at = 0; at < count; at++) sides.add(new Cell.Box(at % 2 == 0 ? 0 : .9375, at / 2 / 16d, 0, at % 2 == 0 ? .0625 : 1, at / 2 / 16d + .0625, 1));
            List<Blocks> gap = List.of(GROUND, new Blocks(new int[]{3, 64, 0, 3, 65, 0}, "CAULDRON", sides, false, null));
            moves(cases, "between " + count + " boxes", gap, false, List.of(List.of(new Vec3(3.5, 65, .5), new Vec3(3.5, 64, .5), .6, 1.8, MotionValidator.Medium.GROUND, false)));
        }
        for (int height = 8; height <= 11; height++) {
            List<Blocks> column = List.of(fill("STONE", 3, 59, 0, 3, 58 + height, 0));
            Vec3 goal = new Vec3(3.5, 59, .5);
            WorldPosition target = RouteRules.stuckTarget(new WorldPosition("world", goal), MovementProfile.Mode.WALK, .6, 1.8, room(column, false)::cell);
            cases.add("a stuck body buried under " + height + " blocks", map("do", "stuck", "mode", MovementProfile.Mode.WALK, "blocks", json(column), "goal", goal), map("to", target.point()));
        }
        return cases;
    }

    private static final List<String> TOWN = List.of("STONE", "STONE", "STONE", "OAK_SLAB", "OAK_SLAB", "OAK_STAIRS", "OAK_FENCE", "WHITE_CARPET", "LADDER", "OAK_DOOR", "OAK_TRAPDOOR", "SCAFFOLDING", "WATER", "WATER", "LAVA", "FIRE", "MAGMA_BLOCK", "AIR");

    static List<Blocks> thrown(Random random) {
        List<Blocks> blocks = new ArrayList<>(List.of(GROUND));
        for (int at = 0; at < 18; at++) {
            int x = 1 + random.nextInt(8), y = 62 + random.nextInt(5), z = random.nextInt(6) - 3, top = Math.min(68, y + random.nextInt(3));
            blocks.add(fill(TOWN.get(random.nextInt(TOWN.size())), x, y, z, Math.min(9, x + random.nextInt(2)), top, Math.min(3, z + random.nextInt(3))));
        }
        return blocks;
    }
    /** Blocks thrown together, so that shapes meet in ways nobody thought of; the way, single moves and places of rest among them. */
    private static void towns(PreviewCases cases, List<MovementProfile> bodies) {
        Random random = new Random(26);
        for (int town = 0; town < 32; town++) {
            List<Blocks> blocks = thrown(random);
            Vec3 from = new Vec3(.5, 64, .5), to = new Vec3(3.5 + random.nextInt(6), 63 + random.nextInt(4), random.nextInt(6) - 2.5);
            plan(cases, "town " + town, blocks, from, to, bodies.get(town % bodies.size()), town % 3 == 0 ? LongLeg.SEGMENT : LIMITS, .45);
            boolean missing = town % 4 == 0;
            if (missing) blocks.add(fill("STONE", 10, 62, -3, 15, 63, 3));
            moves(cases, "moves in town " + town, blocks, missing, random);
            rests(cases, "places of rest in town " + town, blocks, missing, random);
        }
    }
    /** Ground of uneven height with {@code kinds} of blocks on it, from a random place to another. */
    private static void hills(PreviewCases cases, String name, List<String> kinds, List<MovementProfile> bodies) {
        Random random = new Random(name.length());
        for (int hill = 0; hill < 24; hill++) {
            List<Blocks> blocks = new ArrayList<>(List.of(fill("STONE", -2, 59, -3, 9, 60, 3)));
            int[][] tops = new int[6][4];
            for (int x = 0; x < 6; x++) for (int z = 0; z < 4; z++) {
                int west = 2 * x - 2, north = 2 * z - 3, south = Math.min(3, north + 1);
                tops[x][z] = 61 + random.nextInt(4);
                blocks.add(fill("STONE", west, 61, north, west + 1, tops[x][z], south));
                if (random.nextInt(3) > 0) blocks.add(fill(kinds.get(random.nextInt(kinds.size())), west + random.nextInt(2), tops[x][z] + 1, north, west + 1, tops[x][z] + 1 + random.nextInt(2), south));
            }
            int[] a = {random.nextInt(2), random.nextInt(4)}, b = {3 + random.nextInt(3), random.nextInt(4)};
            plan(cases, name + " " + hill, blocks, new Vec3(2 * a[0] - 1.5, tops[a[0]][a[1]] + 1, 2 * a[1] - 2.5), new Vec3(2 * b[0] - 1.5, tops[b[0]][b[1]] + 1 + random.nextInt(2), 2 * b[1] - 2.5),
                    bodies.get(hill % bodies.size()), hill % 3 == 2 ? LongLeg.SEGMENT : LIMITS, .45);
        }
    }
    /** Closed and open rooms beside a chunk that is not loaded: only a search that read it may say that the terrain is missing. */
    private static void edges(PreviewCases cases, List<MovementProfile> bodies) {
        Random random = new Random(7);
        for (int edge = 0; edge < 40; edge++) {
            int wall = 3 + random.nextInt(6);
            List<Blocks> blocks = new ArrayList<>(List.of(GROUND, fill("STONE", 10, 62, -3, 15, 63, 3), fill("STONE", -2, 68, -3, 15, 68, 3)));
            for (int at = 0; at < 8; at++) {
                int x = 1 + random.nextInt(14), y = 64 + random.nextInt(3), z = random.nextInt(6) - 3;
                blocks.add(fill(TOWN.get(random.nextInt(TOWN.size())), x, y, z, Math.min(15, x + random.nextInt(2)), Math.min(67, y + random.nextInt(2)), Math.min(3, z + random.nextInt(3))));
            }
            if (edge % 4 != 3) for (int[] side : new int[][]{{-2, -3, -2, 3}, {-2, -3, wall, -3}, {-2, 3, wall, 3}, {wall, -3, wall, 3}}) blocks.add(fill("STONE", side[0], 63, side[1], side[2], 68, side[3]));
            if (edge % 4 == 2) blocks.add(fill("LADDER", wall, 64, 0, wall, 67, 0));
            int goal = edge % 8 == 7 ? 16 + random.nextInt(2) : wall + 1 + random.nextInt(4);
            Vec3 from = new Vec3(edge % 16 == 11 ? 16.5 : .5, 64, .5), to = new Vec3(goal + .5, 64, random.nextInt(5) - 1.5);
            planned(cases, "edge " + edge, room(blocks, true), blocks, true, from, to, bodies.get(edge % bodies.size()), edge % 5 == 4 ? LongLeg.SEGMENT : LIMITS, .45);
        }
    }
    private static List<Blocks> with(List<Blocks> blocks, Blocks more) {
        List<Blocks> all = new ArrayList<>(blocks);
        all.add(more);
        return all;
    }
    private static final double[] SIDES = {.25, .5, .5, .5, .75, .3, 0}, RISES = {0, 0, 0, .5, .0625, .1875, 1, -.005, -.02};
    static Vec3 spot(Random random, boolean missing) {
        return new Vec3(random.nextInt(missing ? 17 : 9) + SIDES[random.nextInt(SIDES.length)], 62 + random.nextInt(6) + RISES[random.nextInt(RISES.length)], random.nextInt(5) - 2 + SIDES[random.nextInt(SIDES.length)]);
    }
    private static final double[][] HULLS = {{.6, 1.8}, {.6, 1.8}, {.6, .6}, {1.4, 1.6}, {.25, .25}, {4, 8}, {4.1, 1}, {1, 8.1}};
    private static void moves(PreviewCases cases, String name, List<Blocks> blocks, boolean missing, Random random) {
        List<Object> moves = new ArrayList<>();
        for (int at = 0; at < 48; at++) {
            Vec3 from = spot(random, missing);
            Vec3 by = new Vec3((random.nextInt(9) - 4) / 4d, (random.nextInt(9) - 4) / 8d, (random.nextInt(9) - 4) / 4d);
            Vec3 to = at % 5 == 0 ? from : at % 7 == 0 ? from.add(by.multiply(2)) : from.add(by);
            double[] hull = HULLS[random.nextInt(HULLS.length)];
            MotionValidator.Medium medium = MotionValidator.Medium.values()[random.nextInt(5)];
            boolean support = random.nextBoolean();
            moves.add(List.of(from, to, hull[0], hull[1], medium, support));
        }
        moves(cases, name, blocks, missing, moves);
    }
    private static void moves(PreviewCases cases, String name, List<Blocks> blocks, boolean missing, List<Object> moves) {
        VoxelSnapshot room = room(blocks, missing);
        int cells = PluginNumbers.of("navigation.PathPlanner", "CELLS");
        List<Object> found = new ArrayList<>();
        for (Object each : moves) {
            List<?> one = (List<?>) each;
            found.add(MotionValidator.check((Vec3) one.get(0), (Vec3) one.get(1), (double) one.get(2), (double) one.get(3), (MotionValidator.Medium) one.get(4), (boolean) one.get(5), cells, room::cell).status());
        }
        cases.add(name, map("do", "moves", "blocks", json(blocks), "missing", missing ? true : null, "moves", moves), map("found", found));
    }
    private static void rests(PreviewCases cases, String name, List<Blocks> blocks, boolean missing, Random random) {
        List<Object> asked = new ArrayList<>();
        for (int at = 0; at < 40; at++) {
            double[] hull = HULLS[random.nextInt(5)];
            Vec3 feet = spot(random, missing);
            boolean swims = random.nextBoolean(), hazards = random.nextInt(4) == 0;
            double climb = new double[]{0, .6, 1, 1.25}[random.nextInt(4)], drop = new double[]{0, .5, 1, 3, 8}[random.nextInt(5)];
            asked.add(List.of(at % 4 == 0 ? "footing" : "rest", feet, hull[0], hull[1], swims, climb, drop, hazards));
        }
        rests(cases, name, blocks, missing, asked);
    }
    private static void rests(PreviewCases cases, String name, List<Blocks> blocks, boolean missing, List<Object> asked) {
        VoxelSnapshot room = room(blocks, missing);
        int cells = PluginNumbers.of("navigation.PathPlanner", "CELLS");
        List<Object> found = new ArrayList<>();
        for (Object each : asked) {
            List<?> one = (List<?>) each;
            Vec3 feet = (Vec3) one.get(1);
            BodyTerrain body = new BodyTerrain((double) one.get(2), (double) one.get(3), (boolean) one.get(4), cells, room::cell);
            BodyTerrain.Rest rest = one.get(0).equals("footing") ? body.footing(feet.x(), feet.z(), (int) Math.floor(feet.y()))
                    : body.rest(feet.x(), feet.z(), feet.y(), (double) one.get(5), ((Number) one.get(6)).doubleValue(), (boolean) one.get(7));
            found.add(List.of(rest.kind(), rest.feet()));
        }
        cases.add(name, map("do", "rests", "blocks", json(blocks), "missing", missing ? true : null, "rests", asked), map("found", found));
    }

    private static final List<String> POOL = List.of("STONE", "STONE", "OAK_SLAB", "OAK_STAIRS", "WATER", "WATER", "AIR", "AIR", "LADDER", "MAGMA_BLOCK", "FIRE");

    /** Water over an uneven bed, with things in it and on it. */
    private static void pools(PreviewCases cases, List<MovementProfile> bodies) {
        Random random = new Random(63);
        for (int pool = 0; pool < 24; pool++) {
            List<Blocks> blocks = new ArrayList<>(List.of(fill("STONE", -2, 58, -3, 9, 59 + random.nextInt(3), 3), fill("WATER", -1, 60 + random.nextInt(3), -3, 9, 64 + random.nextInt(4), 3)));
            for (int at = 0; at < 14; at++) {
                int x = random.nextInt(9), y = 60 + random.nextInt(8), z = random.nextInt(6) - 3;
                Blocks some = fill(POOL.get(random.nextInt(POOL.size())), x, y, z, Math.min(9, x + random.nextInt(3)), y + random.nextInt(2), Math.min(3, z + random.nextInt(3)));
                blocks.add(random.nextBoolean() ? new Blocks(some.at(), some.block(), some.boxes(), some.block().equals("OAK_SLAB") || some.block().equals("OAK_STAIRS"), some.open()) : some);
            }
            List<Object> asked = new ArrayList<>();
            for (int at = 0; at < 60; at++) {
                double[] hull = HULLS[random.nextInt(5)];
                asked.add(List.of(at % 5 == 0 ? "footing" : "rest", spot(random, false).add(new Vec3(0, -1, 0)), hull[0], hull[1], random.nextInt(4) > 0,
                        new double[]{0, .6, 1, 1.25}[random.nextInt(4)], new double[]{0, .5, 1, 2, 3}[random.nextInt(5)], random.nextInt(4) == 0));
            }
            rests(cases, "places of rest in pool " + pool, blocks, false, asked);
            plan(cases, "pool " + pool, blocks, new Vec3(.5, 62 + random.nextInt(4), .5), new Vec3(4.5 + random.nextInt(5), 61 + random.nextInt(6), random.nextInt(6) - 2.5), bodies.get(pool % bodies.size()), pool % 2 == 0 ? LongLeg.SEGMENT : LIMITS, .45);
        }
    }
    private static List<Map<String, Object>> json(List<Blocks> blocks) { return blocks.stream().map(Blocks::json).toList(); }

    private static void plan(PreviewCases cases, String name, List<Blocks> blocks, Vec3 from, Vec3 to, MovementProfile profile, PathPlanner.Limits limits, double pace) {
        planned(cases, name, room(blocks, false), blocks, false, from, to, profile, limits, pace);
    }
    private static void planned(PreviewCases cases, String name, VoxelSnapshot room, List<Blocks> blocks, boolean missing, Vec3 from, Vec3 to, MovementProfile profile, PathPlanner.Limits limits, double pace) {
        PathPlanner.Result result = new PathPlanner().plan(room, BlockPos.containing(from), BlockPos.containing(to), profile, limits, () -> false);
        List<Object> moves = new ArrayList<>();
        if (!result.path().isEmpty()) {
            PathExecution execution = new PathExecution(from, result.path(), to, profile);
            for (int tick = 0; tick < 400; tick++) {
                Optional<PathExecution.Proposal> next = execution.next(pace);
                if (next.isEmpty()) break;
                execution.commit(next.get());
                PathExecution.Proposal step = next.get();
                moves.add(List.of(step.to().x(), step.to().y(), step.to().z(), step.medium(), step.onGround() ? 1 : 0));
            }
        }
        cases.add(name, map("do", "plan", "blocks", json(blocks), "missing", missing ? true : null, "from", from, "to", to,
                "profile", map("modes", profile.modes().stream().map((MovementProfile.Mode mode) -> mode.name().toLowerCase(java.util.Locale.ROOT)).sorted().toList(), "width", profile.width(), "height", profile.height(),
                        "step", profile.stepHeight(), "jump", profile.jumpHeight(), "fall", profile.maximumFall(), "diagonals", profile.diagonals(), "climbs", profile.climbs(), "doors", profile.opensDoors()),
                "limits", List.of(limits.maximumVisitedNodes(), limits.maximumFrontier(), limits.maximumPathLength()), "partial", limits.partial() ? true : null, "pace", pace),
                map("status", result.status(), "visited", result.visitedNodes(), "path", result.path().stream().map((PathPlanner.Step step) ->
                        List.of(step.feet().x(), step.feet().y(), step.feet().z(), step.y(), step.peak(), step.motion(), step.swimming() ? 1 : 0)).toList(), "moves", moves));
    }
}

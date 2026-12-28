package art.arcane.animus.core.navigation;

import art.arcane.animus.core.editor.PreviewCases;
import art.arcane.animus.core.navigation.PathPreviewTopics.Blocks;
import art.arcane.animus.core.navigation.VoxelSnapshot.Cell;
import art.arcane.animus.core.virtual.Vec3;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.OptionalDouble;
import java.util.Random;
import static art.arcane.animus.core.editor.PreviewCases.map;
import static art.arcane.animus.core.navigation.PathPreviewTopics.body;
import static art.arcane.animus.core.navigation.PathPreviewTopics.fill;

/** The cases of the topic {@code long-leg}: which parts of the world a leg of any length is planned in, and what comes of each plan. */
public final class LongLegPreviewTopics {
    private LongLegPreviewTopics() {}

    /** Plans of one leg that are kept; a longer one shows nothing new. */
    private static final int MOST = 60;
    private static final Vec3 START = new Vec3(.5, 64, .5);

    /** Solid ground below 64 and air above it, with {@code blocks} in it; the chunks from {@code end} on are not loaded. */
    private record World(List<Blocks> blocks, int end) {
        Cell at(int x, int y, int z) {
            for (int index = blocks.size() - 1; index >= 0; index--) {
                Blocks fill = blocks.get(index);
                int[] at = fill.at();
                if (x >= at[0] && x <= at[3] && y >= at[1] && y <= at[4] && z >= at[2] && z <= at[5])
                    return CollisionCells.classify(fill.block(), fill.boxes(), fill.waterlogged(), fill.open());
            }
            return y < 64 ? Cell.SOLID : Cell.AIR;
        }
        VoxelSnapshot capture(CaptureBounds bounds) {
            VoxelSnapshot.Builder builder = new VoxelSnapshot.Builder("world", bounds.minX(), bounds.minY(), bounds.minZ(), bounds.sizeX(), bounds.sizeY(), bounds.sizeZ());
            for (int cx = Math.floorDiv(bounds.minX(), 16); cx <= Math.floorDiv(bounds.minX() + bounds.sizeX() - 1, 16); cx++)
                for (int cz = Math.floorDiv(bounds.minZ(), 16); cz <= Math.floorDiv(bounds.minZ() + bounds.sizeZ() - 1, 16); cz++)
                    if (cx < end) builder.availableChunk(cx, cz);
            for (int x = bounds.minX(); x < bounds.minX() + bounds.sizeX(); x++) for (int y = bounds.minY(); y < bounds.minY() + bounds.sizeY(); y++)
                for (int z = bounds.minZ(); z < bounds.minZ() + bounds.sizeZ(); z++) builder.set(x, y, z, at(x, y, z));
            return builder.build();
        }
    }

    public static PreviewCases legs() {
        PreviewCases cases = new PreviewCases();
        MovementProfile walk = body(PathPreviewTopics.WALK), swim = body(PathPreviewTopics.SWIM), fly = body(PathPreviewTopics.FLY);
        MovementProfile horse = new MovementProfile(PathPreviewTopics.WALK, 1.4, 1.6, 1, 1.25, 3, true, true, false);
        leg(cases, "a few blocks", List.of(), at(5, 64, 0), walk, null);
        leg(cases, "to where it stands", List.of(), START, walk, null);
        leg(cases, "across open ground", List.of(), at(-61, 64, 45), walk, null);
        leg(cases, "at the edge of one capture", List.of(), at(20, 64, 14), walk, null);
        leg(cases, "one block over one capture", List.of(), at(21, 64, 14), walk, null);
        leg(cases, "a wide body across open ground", List.of(), at(40, 64, 3), horse, null);
        leg(cases, "with a short reach", List.of(), at(38, 64, 9), walk, 10.0);
        leg(cases, "with a reach of a block", List.of(), at(4, 64, 0), walk, 1.0);
        leg(cases, "a flier straight up", List.of(), new Vec3(.5, 94, .5), fly, null);
        leg(cases, "a flier far across and down", List.of(fill("AIR", -70, 40, -30, 70, 63, 30)), at(-50, 48, 11), fly, null);
        List<Blocks> stairs = new ArrayList<>();
        for (int step = 0; step < 30; step++) stairs.add(fill("STONE", 10 + step, 64 + step, -20, 60, 64 + step, 20));
        leg(cases, "up a hillside", stairs, at(45, 94, 0), walk, null);
        leg(cases, "a wall to go round", List.of(fill("STONE", 30, 64, -60, 30, 69, 11)), at(60, 64, 0), walk, null);
        leg(cases, "a cliff longer than one capture", List.of(fill("STONE", 30, 64, -90, 34, 75, 45)), at(70, 64, 0), walk, null);
        leg(cases, "a door in a far corner", List.of(fill("STONE", 3, 64, -60, 3, 66, 60), fill("AIR", 3, 64, 30, 3, 66, 30), fill("STONE", -60, 64, -3, 2, 66, -3)), at(6, 64, 0), walk, null);
        List<Blocks> pillar = List.of(fill("STONE", 12, 64, 0, 12, 68, 0));
        leg(cases, "beside the top of a pillar", List.of(fill("STONE", 12, 64, 0, 12, 65, 0)), at(12, 66, 0), walk, null);
        leg(cases, "the top of a high pillar", pillar, at(12, 69, 0), walk, null);
        leg(cases, "a closed cell", List.of(fill("STONE", 8, 64, -3, 14, 68, 3), fill("AIR", 9, 64, -2, 13, 66, 2)), at(11, 64, 0), walk, null);
        List<Blocks> lake = List.of(fill("WATER", 20, 56, -40, 50, 63, 40));
        leg(cases, "over a lake by swimming", lake, at(70, 64, 0), swim, null);
        leg(cases, "round a lake", lake, at(70, 64, 0), walk, null);
        leg(cases, "a trench nobody crosses", List.of(fill("AIR", 20, 40, -200, 24, 63, 200)), at(60, 64, 0), walk, null);
        leg(cases, "into chunks that are not loaded", List.of(), at(90, 64, 0), walk, null, 4);
        leg(cases, "to a goal that is not loaded", List.of(), at(20, 64, 0), walk, null, 1);
        for (int number = 0; number < 24; number++) {
            Random random = new Random(900 + number);
            List<Blocks> town = new ArrayList<>();
            for (int count = 14 + random.nextInt(20); count > 0; count--) {
                int x = random.nextInt(70) - 8, z = random.nextInt(50) - 25;
                town.add(fill(random.nextInt(5) == 0 ? "WATER" : "STONE", x, 64 - random.nextInt(2), z, x + random.nextInt(9), 63 + random.nextInt(4), z + random.nextInt(9)));
            }
            town.add(fill("AIR", -1, 64, -1, 1, 70, 1));
            leg(cases, "thrown together " + number, town, at(20 + random.nextInt(40), 64 + random.nextInt(3), random.nextInt(40) - 20),
                    List.of(walk, swim, horse).get(number % 3), number % 4 == 3 ? 8.0 + number : null);
        }
        return cases;
    }
    private static Vec3 at(int x, int y, int z) { return new Vec3(x + .5, y, z + .5); }

    private static void leg(PreviewCases cases, String name, List<Blocks> blocks, Vec3 goal, MovementProfile profile, Double range) { leg(cases, name, blocks, goal, profile, range, 1000); }
    private static void leg(PreviewCases cases, String name, List<Blocks> blocks, Vec3 goal, MovementProfile profile, Double range, int end) {
        Map<String, Object> in = map("blocks", blocks.stream().map(Blocks::json).toList(), "to", goal, "modes", profile.modes().stream().sorted().toList(),
                "width", profile.width(), "height", profile.height(), "step", profile.stepHeight(), "climbs", profile.climbs(), "range", range, "end", end == 1000 ? null : end);
        cases.add(name, in, walked(new World(blocks, end), goal, profile, range));
    }
    /** What {@link LongLegTest} does to walk a leg, with each plan written down. */
    private static Map<String, Object> walked(World world, Vec3 goal, MovementProfile profile, Double range) {
        LongLeg leg = new LongLeg(START, goal, profile.width(), profile.height(), range == null ? OptionalDouble.empty() : OptionalDouble.of(range));
        Vec3 at = START;
        List<Object> plans = new ArrayList<>();
        while (plans.size() < MOST) {
            LongLeg.Request request = leg.request(at);
            CaptureBounds bounds = request.bounds();
            PathPlanner.Result result = new PathPlanner().plan(world.capture(bounds), BlockPos.containing(at), request.aim(), profile, request.limits(), () -> false);
            boolean waits = result.status() == PathPlanner.Status.UNAVAILABLE_TERRAIN;
            LongLeg.Next next = waits ? null : leg.planned(result);
            if (next == LongLeg.Next.FINAL || next == LongLeg.Next.SEGMENT || next == LongLeg.Next.ARRIVE) {
                PathExecution execution = new PathExecution(at, result.path(), next == LongLeg.Next.FINAL ? goal : result.path().getLast().point(), profile);
                while (!execution.finished()) execution.commit(execution.next(1).orElseThrow());
                at = execution.position();
            }
            plans.add(map("box", new int[]{bounds.minX(), bounds.minY(), bounds.minZ(), bounds.sizeX(), bounds.sizeY(), bounds.sizeZ()},
                    "aim", new int[]{request.aim().x(), request.aim().y(), request.aim().z()}, "visits", request.limits().maximumVisitedNodes(), "partial", request.limits().partial(),
                    "status", result.status(), "steps", result.path().size(), "next", next == null ? "waits" : next, "tries", leg.attempts(), "terrain", leg.terrainBlocks(), "at", at));
            if (waits || next == LongLeg.Next.FINAL || next == LongLeg.Next.ARRIVE || next == LongLeg.Next.BLOCKED) break;
        }
        return map("plans", plans);
    }
}

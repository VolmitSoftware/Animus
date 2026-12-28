package art.arcane.animus.core.editor;

import java.util.Arrays;
import java.util.List;
import java.util.random.RandomGenerator;

/**
 * Drawn numbers from a list instead of a generator, each a share of its range, so that a preview file can hold them and
 * the web editor can draw the same.
 */
public final class ListedRandom implements RandomGenerator {
    private final List<Double> draws;
    private int next;

    public ListedRandom(Double... draws) { this.draws = Arrays.asList(draws); }

    public List<Double> draws() { return draws; }
    /** How many of the list were used. */
    public int used() { return next; }

    private double draw() {
        if (next >= draws.size()) throw new IllegalStateException("The case draws more numbers than it lists");
        return draws.get(next++);
    }
    @Override public long nextLong() { throw new UnsupportedOperationException("A preview case draws from a range"); }
    @Override public double nextDouble() { return draw(); }
    @Override public float nextFloat() { return (float) draw(); }
    @Override public int nextInt(int bound) { return (int) (draw() * bound); }
    @Override public int nextInt(int origin, int bound) { return origin + (int) Math.floor(draw() * ((double) bound - origin)); }
    @Override public long nextLong(long bound) { return (long) (draw() * bound); }
    @Override public long nextLong(long origin, long bound) { return origin + (long) Math.floor(draw() * ((double) bound - origin)); }
    @Override public double nextDouble(double origin, double bound) { return origin + draw() * (bound - origin); }
}

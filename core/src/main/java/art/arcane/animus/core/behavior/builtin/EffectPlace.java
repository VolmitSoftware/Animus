package art.arcane.animus.core.behavior.builtin;

import art.arcane.animus.core.virtual.Vec3;
import java.util.OptionalDouble;

/** Where a behavior's sounds and particles come from: the middle of a body, or a height above its feet. */
public final class EffectPlace {
    private EffectPlace() {}

    /**
     * @param position the body's own position, which gives x and z
     * @param bottom the lowest point of its box, and {@code top} the highest
     */
    public static Vec3 at(Vec3 position, double bottom, double top, OptionalDouble height) {
        return new Vec3(position.x(), height.isPresent() ? bottom + height.getAsDouble() : (bottom + top) / 2, position.z());
    }
}

package art.arcane.animus.bukkit.packet;

import java.lang.reflect.Constructor;
import java.lang.reflect.Method;
import java.lang.reflect.Modifier;

/**
 * The position sync packet, built from the constructor this server's packet has: a path with head yaw (26.4), a path
 * without it (26.3), or position and rotation values before that. It carries no velocity.
 */
final class PositionSync {
    private final Constructor<?> packet;
    /** PositionPath.of, or null where the packet carries PositionMoveRotation. */
    private final Method path;
    /** PositionMoveRotation's constructor, or null where the packet carries a path. */
    private final Constructor<?> values;
    private final Object zeroVelocity;
    private final boolean headYaw;

    private PositionSync(Constructor<?> packet, Method path, Constructor<?> values, Object zeroVelocity, boolean headYaw) {
        this.packet = packet; this.path = path; this.values = values; this.zeroVelocity = zeroVelocity; this.headYaw = headYaw;
    }

    static PositionSync bind(Class<?> packet, Class<?> vector, Object zeroVelocity) throws NoSuchMethodException {
        PositionSync withoutHead = null, fromValues = null;
        for (Constructor<?> candidate : packet.getConstructors()) {
            Class<?>[] parameters = candidate.getParameterTypes();
            if (parameters.length < 3 || parameters[0] != int.class || parameters[parameters.length - 1] != boolean.class) continue;
            if (parameters.length == 6 && rotations(parameters, 3)) {
                Method of = pathOf(parameters[1], vector);
                if (of != null) return new PositionSync(candidate, of, null, zeroVelocity, true);
            } else if (parameters.length == 5 && rotations(parameters, 2)) {
                Method of = pathOf(parameters[1], vector);
                if (of != null) withoutHead = new PositionSync(candidate, of, null, zeroVelocity, false);
            } else if (parameters.length == 3) {
                try { fromValues = new PositionSync(candidate, null, parameters[1].getConstructor(vector, vector, float.class, float.class), zeroVelocity, false); }
                catch (NoSuchMethodException other) { /* Not a position and rotation carrier. */ }
            }
        }
        if (withoutHead != null) return withoutHead;
        if (fromValues != null) return fromValues;
        throw new NoSuchMethodException("No known constructor on " + packet.getName());
    }

    /** {@code position} is the server's own vector. */
    Object packet(int id, Object position, float yaw, float pitch, float headYaw, boolean onGround) throws ReflectiveOperationException {
        if (path == null) return packet.newInstance(id, values.newInstance(position, zeroVelocity, yaw, pitch), onGround);
        Object carried = path.invoke(null, position);
        return this.headYaw ? packet.newInstance(id, carried, yaw, pitch, headYaw, onGround) : packet.newInstance(id, carried, yaw, pitch, onGround);
    }

    private static boolean rotations(Class<?>[] parameters, int count) {
        for (int i = 2; i < 2 + count; i++) if (parameters[i] != float.class) return false;
        return true;
    }

    private static Method pathOf(Class<?> carrier, Class<?> vector) {
        try {
            Method of = carrier.getMethod("of", vector);
            return Modifier.isStatic(of.getModifiers()) && carrier.isAssignableFrom(of.getReturnType()) ? of : null;
        } catch (NoSuchMethodException other) { return null; }
    }
}

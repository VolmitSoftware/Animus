package art.arcane.animus.bukkit.packet;

import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

/** The position sync packet is built from whichever constructor shape the server's packet has. */
class PositionSyncTest {
    public record Vector(double x, double y, double z) {}
    public record Path(Vector at) { public static Path of(Vector at) { return new Path(at); } }
    public record Values(Vector position, Vector velocity, float yaw, float pitch) {}
    /** 26.4: a path, then body yaw, pitch and head yaw. */
    public record HeadPacket(int id, Path path, float yaw, float pitch, float headYaw, boolean onGround) {}
    /** 26.3: a path, without head yaw. */
    public record PathPacket(int id, Path path, float yaw, float pitch, boolean onGround) {}
    /** Before 26.3: position and rotation values. */
    public record ValuesPacket(int id, Values values, boolean onGround) {}
    public record UnknownPacket(int id, String path, boolean onGround) {}
    public static final class BothPacket {
        final float headYaw;
        public BothPacket(int id, Path path, float yaw, float pitch, boolean onGround) { headYaw = Float.NaN; }
        public BothPacket(int id, Path path, float yaw, float pitch, float headYaw, boolean onGround) { this.headYaw = headYaw; }
    }

    private static final Vector ZERO = new Vector(0, 0, 0);
    private static final Vector AT = new Vector(1, 2, 3);

    @Test
    void sixArgumentPacketCarriesTheHeadYaw() throws ReflectiveOperationException {
        Object packet = PositionSync.bind(HeadPacket.class, Vector.class, ZERO).packet(7, AT, 10f, 20f, 30f, true);
        assertEquals(new HeadPacket(7, new Path(AT), 10f, 20f, 30f, true), packet);
    }

    @Test
    void fiveArgumentPacketSendsThePathWithoutHeadYaw() throws ReflectiveOperationException {
        Object packet = PositionSync.bind(PathPacket.class, Vector.class, ZERO).packet(7, AT, 10f, 20f, 30f, false);
        assertEquals(new PathPacket(7, new Path(AT), 10f, 20f, false), packet);
    }

    @Test
    void valuesPacketCarriesNoVelocity() throws ReflectiveOperationException {
        Object packet = PositionSync.bind(ValuesPacket.class, Vector.class, ZERO).packet(7, AT, 10f, 20f, 30f, true);
        assertEquals(new ValuesPacket(7, new Values(AT, ZERO, 10f, 20f), true), packet);
    }

    @Test
    void headYawShapeWinsWhenBothArePresent() throws ReflectiveOperationException {
        BothPacket packet = (BothPacket) PositionSync.bind(BothPacket.class, Vector.class, ZERO).packet(7, AT, 10f, 20f, 30f, true);
        assertEquals(30f, packet.headYaw);
    }

    @Test
    void unknownShapeRefusesToBind() {
        assertThrows(NoSuchMethodException.class, () -> PositionSync.bind(UnknownPacket.class, Vector.class, ZERO));
    }
}

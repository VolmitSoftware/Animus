package art.arcane.animus.mod;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertInstanceOf;

import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.RecordComponent;
import java.util.Arrays;
import java.util.Optional;
import net.minecraft.network.protocol.game.ClientboundEntityPositionSyncPacket;
import org.junit.jupiter.api.Test;

/**
 * Where the absolute position packet carries the head yaw (26.4 and later), a body move sends the body's own head yaw,
 * not its body yaw. The component is found by probing the record so the test compiles and holds on every target.
 */
class BodyMotionTest {
    @Test void aMoveCarriesTheHeadYawWhereThePacketHasOne() throws ReflectiveOperationException {
        ClientboundEntityPositionSyncPacket packet = assertInstanceOf(ClientboundEntityPositionSyncPacket.class, BodyMotion.move(77, 0, 0, 0, 90f, 0f, 135f, false));
        Optional<RecordComponent> headYaw = Arrays.stream(ClientboundEntityPositionSyncPacket.class.getRecordComponents())
                .filter((RecordComponent component) -> component.getName().equals("yHeadRot")).findFirst();
        if (headYaw.isEmpty()) return;
        try {
            assertEquals(135f, headYaw.get().getAccessor().invoke(packet));
        } catch (InvocationTargetException failure) {
            throw new AssertionError(failure.getCause());
        }
    }
}

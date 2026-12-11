import java.util.List;
import java.util.Map;
import java.util.function.Consumer;
import net.minecraft.core.Registry;
import net.minecraft.core.particles.ParticleOptions;
import net.minecraft.resources.ResourceKey;
import net.minecraft.tags.TagNetworkSerialization;
import net.minecraft.network.protocol.common.ClientboundUpdateTagsPacket;
import net.minecraft.network.chat.Component;
import net.minecraft.network.chat.Style;
import net.minecraft.network.protocol.Packet;
import net.minecraft.network.protocol.game.*;
import net.minecraft.network.protocol.login.*;
import net.minecraft.world.entity.PositionMoveRotation;
import net.minecraft.world.phys.Vec3;

/** Exact 26.4 native API. Wire IDs and codecs still come from its own jar. */
final class ProtocolRevision {
    /** 26.4 keeps the 26.3 swing: a punch with no hand. */
    static Packet<?> swing() { return ServerboundPunchPacket.INSTANCE; }
    /** 26.4 keeps the 26.3 arm swing packet, with the hand and the swing animation; null for any other packet. */
    static Object[] armSwing(Packet<?> packet) {
        return packet instanceof ClientboundSwingAnimationPacket p
                ? new Object[]{"id", p.entityId(), "hand", p.hand().name(), "animation", p.animation().type().getSerializedName()} : null;
    }
    static List<Packet<?>> acknowledgments(int id, PositionMoveRotation position) {
        Vec3 v = position.position();
        // Unchanged from 26.3 ClientPacketListener.handleMovePlayer: the
        // acknowledgment embeds position, with no following movement packet.
        return List.of(new ServerboundAcceptTeleportationPacket(id, v.x, v.y, v.z, position.yRot(), position.xRot()));
    }
    static int[] removed(ClientboundRemoveEntitiesPacket packet) { return packet.entityIds().toIntArray(); }
    static Vec3 position(ClientboundEntityPositionSyncPacket packet) { return packet.position().endPosition(); }
    static float yaw(ClientboundEntityPositionSyncPacket packet) { return packet.yRot(); }
    static Map<ResourceKey<? extends Registry<?>>, TagNetworkSerialization.NetworkPayload> tags(ClientboundUpdateTagsPacket packet) { return packet.tags(); }
    static ParticleOptions particle(ClientboundLevelParticlesPacket packet) { return packet.particle(); }
    static int particleCount(ClientboundLevelParticlesPacket packet) { return packet.count(); }
    /** 26.4 announces the threshold first; compression starts once the login-finished packet asks for it,
     * inbound before the acknowledgment and outbound after it (ClientHandshakePacketListenerImpl). */
    static final boolean COMPRESSION_AT_ANNOUNCEMENT = false;
    static int announcedCompression(Packet<?> packet) { return packet instanceof ClientboundSetupCompressionPacket p ? p.compressionThreshold() : -1; }
    static boolean compressionAfterAcknowledgment(ClientboundLoginFinishedPacket packet) { return ConnectionOptionsPacket.isCompression(packet.options()); }
    static boolean encryptionRequest(Packet<?> packet) { return packet instanceof ClientboundKeyPacket || packet instanceof ClientboundApplyOptionsPacket; }
    /** Every styled run of a component with its inherited style, without 26.4's default iteration bound. */
    static void styles(Component root, Consumer<Style> each) {
        root.visitUnbounded((style, text) -> { each.accept(style); return java.util.Optional.empty(); }, Style.EMPTY);
    }
    static Float headYaw(ClientboundEntityPositionSyncPacket packet) { return packet.yHeadRot(); }
}

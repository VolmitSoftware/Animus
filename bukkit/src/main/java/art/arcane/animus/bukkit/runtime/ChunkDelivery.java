package art.arcane.animus.bukkit.runtime;

import art.arcane.animus.core.BuildIdentity;
import art.arcane.animus.core.virtual.ChunkPosition;
import java.lang.reflect.*;
import org.bukkit.entity.Player;
import org.bukkit.plugin.java.JavaPlugin;

/**
 * Bound once. Tests server delivery state, never desired distance or server-loaded state alone, and reads the view
 * distance the server's entity tracker clamps each player's tracking range to.
 */
final class ChunkDelivery {
    private final Method paperSent, paperViewDistance, handle, trackingView, contains, pending;
    private final Field connection, sender;
    private ChunkDelivery(Method paperSent, Method paperViewDistance, Method handle, Method trackingView, Method contains,
                          Field connection, Field sender, Method pending) {
        this.paperSent = paperSent; this.paperViewDistance = paperViewDistance; this.handle = handle; this.trackingView = trackingView;
        this.contains = contains; this.connection = connection; this.sender = sender; this.pending = pending;
    }
    static ChunkDelivery bind(JavaPlugin plugin, String version) throws ReflectiveOperationException {
        if (!BuildIdentity.MINECRAFT_VERSIONS.contains(version)) throw new IllegalArgumentException("Unvalidated chunk delivery adapter");
        try {
            return new ChunkDelivery(Player.class.getMethod("isChunkSent", long.class), Player.class.getMethod("getSendViewDistance"), null, null, null, null, null, null);
        } catch (NoSuchMethodException absent) {
            ClassLoader loader = plugin.getServer().getClass().getClassLoader();
            Class<?> craft = Class.forName(plugin.getServer().getClass().getPackageName() + ".entity.CraftPlayer", false, loader);
            Method handle = craft.getMethod("getHandle");
            Method tracking = handle.getReturnType().getMethod("getChunkTrackingView");
            Field connection = handle.getReturnType().getField("connection");
            Field sender = connection.getType().getField("chunkSender");
            return new ChunkDelivery(null, null, handle, tracking, tracking.getReturnType().getMethod("contains", int.class, int.class),
                    connection, sender, sender.getType().getMethod("isPending", long.class));
        }
    }
    boolean sent(Player player, int x, int z) {
        try {
            if (paperSent != null) return (boolean) paperSent.invoke(player, ChunkPosition.key(x, z));
            Object nativePlayer = handle.invoke(player);
            return (boolean) contains.invoke(trackingView.invoke(nativePlayer), x, z)
                    && !(boolean) pending.invoke(sender.get(connection.get(nativePlayer)), ChunkPosition.key(x, z));
        } catch (ReflectiveOperationException failure) { throw new IllegalStateException("Chunk delivery capability failed", failure); }
    }
    /**
     * Paper's tracker clamps to the send view distance. Spigot's is vanilla's: the client's requested distance clamped
     * to 2 and the world's view distance.
     */
    int viewDistance(Player player) {
        try {
            if (paperViewDistance != null) return (int) paperViewDistance.invoke(player);
            return Math.max(2, Math.min(player.getClientViewDistance(), player.getWorld().getViewDistance()));
        } catch (ReflectiveOperationException failure) { throw new IllegalStateException("Chunk delivery capability failed", failure); }
    }
    String implementation() { return paperSent != null ? "Paper isChunkSent" : "native tracked-and-not-pending"; }
}

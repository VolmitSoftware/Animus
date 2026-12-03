package art.arcane.animus.bukkit.runtime;

import art.arcane.animus.core.npc.BossBarSettings;
import art.arcane.animus.core.npc.NpcDefinition;
import art.arcane.animus.core.npc.NpcRepository;
import art.arcane.animus.core.presentation.NpcBossBars;
import art.arcane.animus.core.runtime.NpcRuntime;
import art.arcane.animus.core.virtual.Vec3;
import art.arcane.animus.core.virtual.VirtualNpcState;
import art.arcane.animus.core.virtual.WorldPosition;
import java.util.ArrayList;
import java.util.Collection;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ConcurrentMap;
import java.util.function.Function;
import java.util.function.Supplier;
import org.bukkit.Bukkit;
import org.bukkit.Location;
import org.bukkit.World;
import org.bukkit.boss.BarColor;
import org.bukkit.boss.BarFlag;
import org.bukkit.boss.BarStyle;
import org.bukkit.boss.BossBar;
import org.bukkit.entity.Player;
import org.bukkit.inventory.ItemStack;

/**
 * NPC boss bars drawn as Bukkit boss bars, on the runtime's owner tick. On Folia the owner tick reads no player: each
 * player near a bar's NPC, by the positions players publish, gets its own bars, updated on the player's own thread.
 */
public final class BukkitBossBars implements NpcBossBars.Host<Player> {
    /** Players one bar reaches on Folia. */
    private static final int REACH = 1024;
    private final Supplier<NpcRepository> npcs;
    private final NpcRuntime<Player, ItemStack> living;
    private final boolean regionized;
    private final NpcBossBars<Player> bars = new NpcBossBars<>(this);
    /** Folia: each player's own bars, touched on that player's thread only. */
    private final ConcurrentMap<UUID, Own> owned = new ConcurrentHashMap<>();
    private record Own(Player player, NpcBossBars<Player> bars) {}
    private long ticks;

    public BukkitBossBars(Supplier<NpcRepository> npcs, NpcRuntime<Player, ItemStack> living, boolean regionized) {
        this.npcs = npcs; this.living = living; this.regionized = regionized;
    }

    /** Owner tick: updates every {@link NpcBossBars#INTERVAL} ticks. */
    public void tick() {
        if (ticks++ % NpcBossBars.INTERVAL != 0) return;
        if (!regionized) { bars.update(npcs.get().snapshot().values(), this::active); return; }
        Map<UUID, NpcBossBars.Active> actives = new HashMap<>();
        Map<UUID, List<NpcDefinition>> reached = new HashMap<>();
        for (UUID holder : owned.keySet()) reached.put(holder, new ArrayList<>());
        for (NpcDefinition definition : npcs.get().snapshot().values()) {
            Optional<BossBarSettings> declared = definition.bossBar();
            if (declared.isEmpty()) continue;
            Optional<NpcBossBars.Active> where = active(definition.uuid());
            if (where.isEmpty()) continue;
            actives.put(definition.uuid(), where.get());
            for (UUID player : living.players().elsewhereNear(new WorldPosition(where.get().world(), where.get().point()), declared.get().range(), REACH))
                reached.computeIfAbsent(player, (UUID id) -> new ArrayList<>()).add(definition);
        }
        Function<UUID, Optional<NpcBossBars.Active>> placed = (UUID npc) -> Optional.ofNullable(actives.get(npc));
        for (Map.Entry<UUID, List<NpcDefinition>> player : reached.entrySet()) {
            UUID id = player.getKey();
            List<NpcDefinition> near = player.getValue();
            if (!living.players().deliver(id, (Player online) -> update(online, near, placed))) owned.remove(id);
        }
    }

    /** On the player's thread: shows the bars of {@code near} that reach it and removes the rest. */
    private void update(Player player, Collection<NpcDefinition> near, Function<UUID, Optional<NpcBossBars.Active>> placed) {
        UUID id = player.getUniqueId();
        Own own = owned.get(id);
        if (own != null && (own.player() != player || near.isEmpty())) { own.bars().close(); owned.remove(id, own); own = null; }
        if (near.isEmpty()) return;
        if (own == null) { own = new Own(player, new NpcBossBars<>(new One(player))); owned.put(id, own); }
        own.bars().update(near, placed);
    }

    private Optional<NpcBossBars.Active> active(UUID npc) {
        return living.active(npc).map(NpcRuntime.ActiveNpc::state).filter(VirtualNpcState.Snapshot::active)
                .map((VirtualNpcState.Snapshot state) -> new NpcBossBars.Active(state.position().world(), state.position().point(), state.health()));
    }

    public void close() {
        bars.close();
        for (Own own : owned.values()) own.bars().close();
        owned.clear();
    }

    @Override public NpcBossBars.Bar<Player> create(BossBarSettings settings) {
        BarFlag[] flags = settings.flags().stream().map((String flag) -> BarFlag.valueOf(flag.toUpperCase(Locale.ROOT))).toArray(BarFlag[]::new);
        BossBar bar = Bukkit.createBossBar("", BarColor.valueOf(settings.color().toUpperCase(Locale.ROOT)), BarStyle.valueOf(settings.style().toUpperCase(Locale.ROOT)), flags);
        return new NpcBossBars.Bar<>() {
            @Override public void title(String text) { if (!text.equals(bar.getTitle())) bar.setTitle(text); }
            @Override public void progress(double fill) { if (bar.getProgress() != fill) bar.setProgress(fill); }
            @Override public void show(Player player) { bar.addPlayer(player); }
            @Override public void hide(Player player) { bar.removePlayer(player); }
            @Override public Set<Player> viewers() { return Set.copyOf(bar.getPlayers()); }
            @Override public void close() { bar.removeAll(); }
        };
    }

    @Override public List<Player> players(String world) {
        World found;
        try { found = Bukkit.getWorld(UUID.fromString(world)); }
        catch (IllegalArgumentException named) { found = Bukkit.getWorld(world); }
        return found == null ? List.of() : found.getPlayers();
    }

    @Override public UUID id(Player player) { return player.getUniqueId(); }

    @Override public Vec3 position(Player player) {
        Location at = player.getLocation();
        return new Vec3(at.getX(), at.getY(), at.getZ());
    }

    @Override public boolean permitted(Player player, String node) { return player.hasPermission(node); }
    @Override public boolean granted(Player player, String node) { return BukkitRuntimeHost.setAndHeld(player, node); }

    /** One player's bars on Folia: the world holds that player alone, read on its own thread. */
    private final class One implements NpcBossBars.Host<Player> {
        private final Player player;
        private One(Player player) { this.player = player; }
        @Override public NpcBossBars.Bar<Player> create(BossBarSettings settings) { return BukkitBossBars.this.create(settings); }
        @Override public List<Player> players(String world) {
            World in = player.getWorld();
            return (world.equals(in.getUID().toString()) || world.equals(in.getName())) ? List.of(player) : List.of();
        }
        @Override public UUID id(Player viewer) { return viewer.getUniqueId(); }
        @Override public Vec3 position(Player viewer) { return BukkitBossBars.this.position(viewer); }
        @Override public boolean permitted(Player viewer, String node) { return viewer.hasPermission(node); }
        @Override public boolean granted(Player viewer, String node) { return BukkitRuntimeHost.setAndHeld(viewer, node); }
    }
}

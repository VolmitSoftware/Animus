package art.arcane.animus.bukkit.runtime;

import art.arcane.animus.bukkit.BukkitChat;
import art.arcane.animus.bukkit.BukkitWorldLookup;
import art.arcane.animus.core.presentation.BodyRules;
import art.arcane.animus.core.config.CombatBudgets;
import art.arcane.animus.core.metrics.AnimusMetrics;
import art.arcane.animus.core.metrics.RuntimeGauges;
import art.arcane.animus.core.config.NavigationSettings;
import art.arcane.animus.core.config.PluginSettings;
import art.arcane.animus.core.config.RigSettings;
import art.arcane.animus.core.runtime.NavigationPressure;
import art.arcane.animus.core.runtime.NearbyPlayers;
import art.arcane.animus.core.runtime.NpcPresentation;
import art.arcane.animus.core.runtime.DefinitionSpec;
import art.arcane.animus.core.runtime.ActivationWarnings;
import art.arcane.animus.core.runtime.PersistedNpcService;
import art.arcane.animus.core.runtime.RuntimeFailures;
import art.arcane.animus.core.runtime.NpcRuntime;
import art.arcane.animus.core.presentation.BodySkin;
import art.arcane.animus.core.runtime.DefinitionQueue;
import art.arcane.animus.core.runtime.SkinDocuments;
import art.arcane.animus.core.runtime.ViewerPreviews;

import art.arcane.animus.bukkit.folia.FoliaRegions;
import art.arcane.animus.bukkit.navigation.BukkitDoors;
import art.arcane.animus.bukkit.protection.RegionRideEntry;
import art.arcane.animus.core.control.RideEntry;
import art.arcane.animus.core.control.SeatToggles;
import art.arcane.animus.bukkit.integration.gsit.GSitSeats;
import art.arcane.animus.bukkit.navigation.BukkitNavigationBridge;
import art.arcane.animus.bukkit.navigation.TerrainChanges;
import art.arcane.animus.core.navigation.BlockPos;
import art.arcane.animus.core.navigation.IdleFall;
import art.arcane.animus.bukkit.packet.NativePacketAdapter;
import art.arcane.animus.bukkit.packet.NativeViewerEpoch;
import art.arcane.animus.core.AnimusRuntime;
import art.arcane.animus.core.npc.EquipmentSlot;
import art.arcane.animus.core.behavior.trigger.TriggerDispatcher;
import art.arcane.animus.core.behavior.trigger.TriggerEvent;
import art.arcane.animus.core.navigation.MovementProfile;
import art.arcane.animus.core.npc.NpcDefinition;
import art.arcane.animus.core.npc.NpcPose;
import art.arcane.animus.core.npc.NpcRepository;
import art.arcane.animus.core.mount.MountDeclaration;
import art.arcane.animus.core.mount.MountRelations;
import art.arcane.animus.core.virtual.ChunkPosition;
import art.arcane.animus.core.virtual.SpatialNpcIndex;
import art.arcane.animus.core.virtual.Vec3;
import art.arcane.animus.core.virtual.VirtualNpcState;
import art.arcane.animus.core.virtual.WorldPosition;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Deque;
import java.util.EnumMap;
import java.util.HashMap;
import java.util.Iterator;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.util.concurrent.Executor;
import java.util.concurrent.RejectedExecutionException;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;
import java.util.function.Consumer;
import org.bukkit.Location;
import org.bukkit.World;
import org.bukkit.entity.Player;
import org.bukkit.event.EventHandler;
import org.bukkit.event.EventPriority;
import org.bukkit.event.HandlerList;
import org.bukkit.event.Listener;
import org.bukkit.event.entity.PlayerDeathEvent;
import org.bukkit.event.player.PlayerChangedWorldEvent;
import org.bukkit.event.player.PlayerJoinEvent;
import org.bukkit.event.player.PlayerQuitEvent;
import org.bukkit.event.player.PlayerRespawnEvent;
import org.bukkit.event.player.PlayerTeleportEvent;
import org.bukkit.event.world.ChunkLoadEvent;
import org.bukkit.event.world.ChunkUnloadEvent;
import org.bukkit.inventory.ItemStack;
import org.bukkit.plugin.java.JavaPlugin;

/**
 * Persisted NPCs on Folia. Each NPC is owned by the region that owns its chunk ({@link RegionActor}); each viewer runs
 * on its own entity scheduler ({@link RegionViewer}). The global region thread only reconciles definitions, admits
 * file reads, expires lost handoffs and asks loaded chunks to wake dormant NPCs; it never reads a player, block or
 * live NPC state. A dormant NPC starts on its region when its chunk loads or a player nearby is on the same region.
 * A mounted group has one owner, the region of its root vehicle; a ride runs on the NPC's owner, which also holds the
 * rider standing at its feet.
 * <p>
 * A hotload of {@code config.toml} publishes the {@code [npcs]}, {@code [navigation]} and {@code [rigs]} tables; each
 * region adopts them, with the region budgets they set, at its own next region tick. Lowered caps hold back only new
 * work. {@code [npcs] enabled} needs a restart here: actors and viewers retire asynchronously on their own regions with
 * no global barrier, so turning the runtime off and on again could race a retiring owner of the same NPC.
 */
public final class RegionNpcRuntime implements NpcRuntime<Player, ItemStack>, Listener {
    static final int MAX_ISSUED_IDS = 8192;
    private static final int MAX_DEFINITIONS = NpcRepository.MAX_DEFINITIONS + NpcRepository.MAX_TEMPORARIES, MAX_ACTIVE = 10_000, RECONCILE_WORK = 64, MAX_READS = 8, WAKES_PER_TICK = 64, ADMISSIONS_PER_PASS = 16;
    record Geometry(double width, double height, int ids, art.arcane.animus.core.mount.SeatGeometry seat) {}
    private static final RegionActor.Desired REMOVED = new RegionActor.Desired(null, null);

    final JavaPlugin plugin;
    final AnimusRuntime runtime;
    final Executor io;
    /** The tables of config.toml a hotload may replace here. */
    record Live(PersistedNpcService.Settings npcs, NavigationSettings navigation, RigSettings rigs, art.arcane.animus.core.config.RecordingSettings recordings,
                art.arcane.animus.core.config.SeatSettings seats) {}
    final FoliaRegions regions;
    /** Doors change on the region that owns their chunk; a door left behind in another region is closed by its owner. */
    final BukkitDoors doors;
    /** WorldGuard's entry flag for each block a ride steps into; riding fires no movement event for region plugins to see. */
    final RideEntry.Rule rideEntry;
    final RegionBudget budget;
    private final RegionPickup<Live> live;
    private final AutoCloseable settingsSubscription;
    /** Global region thread only: the navigation limits last given to the shared planner. */
    private NavigationSettings appliedNavigation;
    /** The metrics of the server start that built this runtime. */
    final AnimusMetrics metrics = AnimusMetrics.current();
    /** Global region thread only: whether route turns were refused for a while across regions. */
    private final NavigationPressure navigationPressure = new NavigationPressure();
    private volatile String navigationPressureStatus = "none";
    final SpatialNpcIndex index = new SpatialNpcIndex(MAX_ACTIVE);
    final Map<String, RegionActor> actors = new ConcurrentHashMap<>();
    final Map<UUID, RegionActor> byUuid = new ConcurrentHashMap<>();
    final Set<RegionActor> transfers = ConcurrentHashMap.newKeySet();
    final Map<UUID, String> selections = new ConcurrentHashMap<>();
    /** Passenger relations of every spawned definition, recomputed on the global region thread when definitions change. */
    volatile MountRelations.Resolution mounts = MountRelations.Resolution.EMPTY;
    final RegionRides<RegionActor> rides = new RegionRides<>();
    /** Players sitting on NPCs, server-wide; each seat itself lives on its NPC's owner. */
    final RegionSeats<RegionActor> seats = new RegionSeats<>();
    /** Players who turned sitting on NPCs off with {@code /animus seat toggle}. */
    final SeatToggles seatToggles;
    /** GSit's player-sit rules, asked on the region that holds the player. */
    final GSitSeats gsit;
    /** The real entities NPCs ride, each by one NPC across every region: entity UUID to NPC UUID. */
    final Map<UUID, UUID> realVehicles = new ConcurrentHashMap<>();
    /** The combat module, when the server configuration enables it. */
    volatile RegionCombat combat;
    /** Hears each projectile region combat stops in an NPC's body, on the projectile's region. */
    volatile art.arcane.animus.bukkit.combat.ProjectileStrikes strikes = art.arcane.animus.bukkit.combat.ProjectileStrikes.NONE;
    private final AtomicBoolean mountsDirty = new AtomicBoolean(true);
    private Map<String, NpcDefinition> mountSnapshot;
    final AtomicLong accepted = new AtomicLong(), rejected = new AtomicLong();
    final ViewerPreviews previews;
    volatile NativePacketAdapter packets;
    volatile NativeViewerEpoch epochs;
    volatile BukkitNavigationBridge navigation;
    volatile TriggerDispatcher triggers;
    private volatile art.arcane.animus.core.rig.NpcRig.Events animationEvents;
    volatile InteractionListener<Player> interactions;
    volatile InteractionObserver observer;
    private final Map<String, Geometry> geometries = new HashMap<>();
    private final Map<ChunkPosition, Set<RegionActor>> resting = new ConcurrentHashMap<>(), anchored = new ConcurrentHashMap<>();
    private final Set<ChunkPosition> loaded = ConcurrentHashMap.newKeySet();
    private final Set<RegionActor> wakeRequests = ConcurrentHashMap.newKeySet();
    private final Set<String> rechecks = ConcurrentHashMap.newKeySet();
    private final Map<UUID, RegionViewer> viewers = new ConcurrentHashMap<>();
    /** Where each viewer stood at its last turn, for speech from another region. */
    final PublishedPlayers published = new PublishedPlayers();
    private final Map<UUID, Player> online = new ConcurrentHashMap<>();
    private final Map<UUID, String> viewerFailures = new ConcurrentHashMap<>();
    private final Map<String, String> definitionErrors = new ConcurrentHashMap<>();
    private final ActivationWarnings activationWarnings = new ActivationWarnings(this::warnActivation);
    /** Admitted viewers; admission stops at {@code maximumViewers}, which a hotload may lower below this count. */
    private final AtomicInteger viewerSlots = new AtomicInteger();
    private final AtomicInteger reads = new AtomicInteger();
    private final AtomicBoolean refresh = new AtomicBoolean(true);
    // Global region thread only.
    private final DefinitionQueue definitions = new DefinitionQueue();
    private final Deque<DefinitionQueue.Change> changes = new ArrayDeque<>();
    private final Map<String, SkinRead> skinReads = new ConcurrentHashMap<>();
    private final ConcurrentLinkedQueue<SkinRead> skinCompletions = new ConcurrentLinkedQueue<>();
    private long controlTicks;
    private AutoCloseable control;
    private volatile String unavailable;
    private final RuntimeFailures failures;
    private volatile boolean closed;

    public RegionNpcRuntime(JavaPlugin plugin, AnimusRuntime runtime, String minecraftVersion, Executor io, PersistedNpcService.Settings settings, FoliaRegions regions) {
        this.plugin = Objects.requireNonNull(plugin); this.runtime = Objects.requireNonNull(runtime);
        failures = new RuntimeFailures(plugin.getLogger()::warning);
        this.io = Objects.requireNonNull(io); this.regions = Objects.requireNonNull(regions);
        doors = BukkitDoors.bind(plugin, runtime, new BukkitDoors.Owners() {
            @Override public boolean owns(World world, int chunkX, int chunkZ) { return regions.owns(world, chunkX, chunkZ, chunkX, chunkZ); }
            @Override public void run(World world, int chunkX, int chunkZ, Runnable work) { regions.execute(new ChunkPosition(world.getUID().toString(), chunkX, chunkZ), work); }
        });
        rideEntry = RegionRideEntry.bind(plugin.getServer());
        gsit = new GSitSeats(plugin.getServer().getPluginManager(), plugin.getLogger()::warning);
        try { seatToggles = new SeatToggles(runtime.documents().resolve("state/seats/toggles.json"), io, plugin.getLogger()::warning); }
        catch (java.io.IOException | RuntimeException failure) { throw new IllegalStateException("Cannot open the seat toggles: " + failure.getMessage(), failure); }
        previews = new ViewerPreviews(io, runtime.documents());
        Live initial = new Live(Objects.requireNonNull(settings),
                runtime.isRunning() ? runtime.navigationSettings() : NavigationSettings.DEFAULT,
                runtime.isRunning() ? runtime.rigSettings() : RigSettings.DEFAULT,
                runtime.isRunning() ? runtime.recordingSettings() : art.arcane.animus.core.config.RecordingSettings.DEFAULT,
                runtime.isRunning() ? runtime.seatSettings() : art.arcane.animus.core.config.SeatSettings.DEFAULT);
        CombatBudgets combatBudgets = runtime.isRunning() ? runtime.combatBudgets() : CombatBudgets.DEFAULT;
        live = new RegionPickup<>(regions, initial);
        budget = new RegionBudget(regions, limits(initial, combatBudgets));
        budget.interval(settings.degradedIntervalTicks());
        budget.backlog(() -> { TriggerDispatcher dispatcher = triggers; return dispatcher != null && dispatcher.backlogged(); });
        appliedNavigation = initial.navigation();
        settingsSubscription = runtime.onSettings(this::published);
        if (!settings.enabled()) { unavailable = "disabled in config.toml"; return; }
        try {
            epochs = NativeViewerEpoch.bind(plugin, minecraftVersion);
            packets = NativePacketAdapter.bind(plugin, minecraftVersion);
            navigation = BukkitNavigationBridge.regionOwned(initial.navigation().limits());
            for (String type : packets.capabilities().entityTypes()) {
                NativePacketAdapter.Body body = packets.createBody(UUID.randomUUID(), type, "Animus", null);
                // Displays have no size of their own; their NPCs still need a hitbox to be placed and found.
                geometries.put(type, new Geometry(Math.max(BodyRules.MINIMUM_SIZE, body.width()), Math.max(BodyRules.MINIMUM_SIZE, body.height()), body.entityIds().length, body.seat()));
            }
            runtime.bodyTypes(packets.capabilities().entityTypes());
            plugin.getServer().getPluginManager().registerEvents(this, plugin);
            plugin.getServer().getPluginManager().registerEvents(new TerrainChanges(this::terrainChanged), plugin);
            control = regions.globalTicks(this::controlTick);
            metrics.gauges(this::gauges);
            for (Player player : plugin.getServer().getOnlinePlayers()) {
                online.put(player.getUniqueId(), player);
                regions.execute(player, () -> admit(player), () -> {});
            }
        } catch (ReflectiveOperationException | RuntimeException | LinkageError failure) {
            unavailable = "unavailable: " + PersistedNpcService.concise(failure);
            if (packets != null) packets.close();
            packets = null;
            if (navigation != null) navigation.close();
            HandlerList.unregisterAll(this);
            plugin.getLogger().warning("NPC runtime " + unavailable);
        }
    }

    @Override public boolean available() { return !closed && packets != null; }

    /** The {@code [npcs]} budgets this region tick uses; any thread. */
    PersistedNpcService.Settings settings() { return live.current().npcs(); }
    NavigationSettings navigationSettings() { return live.current().navigation(); }
    RigSettings rigs() { return live.current().rigs(); }
    art.arcane.animus.core.config.RecordingSettings recordings() { return live.current().recordings(); }
    art.arcane.animus.core.config.SeatSettings seatSettings() { return live.current().seats(); }

    /** On the file lane after a hotload: publishes only; each region adopts the new settings at its next region tick. */
    private void published(PluginSettings next) {
        Live adopted = new Live(PersistedNpcService.Settings.from(next.npcs()), next.navigation(), next.rigs(), next.recordings(), next.seats());
        budget.limits(limits(adopted, next.combat()));
        budget.interval(adopted.npcs().degradedIntervalTicks());
        live.publish(adopted);
    }

    /** Region budgets from the live tables, combat included, so one hotload sets them all together. */
    private static Map<RegionBudget.Kind, Integer> limits(Live settings, CombatBudgets combatBudgets) {
        Map<RegionBudget.Kind, Integer> limits = new EnumMap<>(RegionBudget.Kind.class);
        NavigationSettings navigation = settings.navigation();
        PersistedNpcService.Settings npcs = settings.npcs();
        limits.put(RegionBudget.Kind.OWNER_WORK, 64); limits.put(RegionBudget.Kind.ROUTES, navigation.routesPerTick());
        limits.put(RegionBudget.Kind.MOTION_CELLS, navigation.motionCellsPerTick()); limits.put(RegionBudget.Kind.ROUTE_PLANS, navigation.planningStartsPerTick());
        limits.put(RegionBudget.Kind.CAPTURE, navigation.captureReadsPerTick()); limits.put(RegionBudget.Kind.VIEWERS, npcs.updatesPerTick());
        limits.put(RegionBudget.Kind.PACKETS, npcs.packetsPerTick()); limits.put(RegionBudget.Kind.WAKES, 16); limits.put(RegionBudget.Kind.LOOKS, npcs.lookUpdatesPerTick());
        limits.put(RegionBudget.Kind.RIG_PLANS, settings.rigs().plansPerTick()); limits.put(RegionBudget.Kind.SIMULATION, npcs.simulationPerTick());
        limits.put(RegionBudget.Kind.COMBAT_BRAINS, combatBudgets.brainsPerTick()); limits.put(RegionBudget.Kind.COMBAT_SCANS, combatBudgets.targetScansPerTick());
        limits.put(RegionBudget.Kind.COMBAT_PATHS, combatBudgets.pathRequestsPerTick()); limits.put(RegionBudget.Kind.COMBAT_ALERTS, combatBudgets.squadAlertsPerTick());
        limits.put(RegionBudget.Kind.COMBAT_HELPERS, combatBudgets.helperUpdatesPerTick());
        return limits;
    }
    @Override public void interactions(InteractionListener<Player> listener) { interactions = listener; }
    @Override public void observeInteractions(InteractionObserver observer) { this.observer = observer; }
    private volatile java.util.function.Consumer<UUID> spawns = (UUID npc) -> {}, despawns = (UUID npc) -> {};
    @Override public void observeSpawns(java.util.function.Consumer<UUID> observer) { spawns = Objects.requireNonNull(observer); }
    @Override public void observeDespawns(java.util.function.Consumer<UUID> observer) { despawns = Objects.requireNonNull(observer); }
    /** On the player's region, which must also own the NPC, as a click on a seat is. */
    @Override public java.util.concurrent.CompletionStage<Optional<String>> seat(UUID player, UUID npc) {
        java.util.concurrent.CompletableFuture<Optional<String>> result = new java.util.concurrent.CompletableFuture<>();
        if (!available()) { result.complete(Optional.of("seats are unavailable")); return result; }
        boolean accepted = players.deliver(player, (Player online) -> {
            try {
                RegionViewer viewer = viewers.get(online.getUniqueId());
                result.complete(viewer == null || viewer.player != online ? Optional.of("the player is not seeing NPCs yet") : Optional.ofNullable(viewer.seat(npc)));
            } catch (RuntimeException failure) { result.complete(Optional.of(String.valueOf(failure.getMessage()))); }
        });
        if (!accepted) result.complete(Optional.of("the player is not online"));
        return result;
    }
    @Override public boolean pressed(Player player, TriggerEvent.Action key) {
        RegionViewer viewer = viewers.get(player.getUniqueId());
        return viewer != null && viewer.player == player && viewer.pressed(key);
    }
    @Override public boolean switchesLive() { return false; }
    @Override public boolean drawsModels() { return false; }
    @Override public void bindTriggers(TriggerDispatcher dispatcher) { dispatcher.hide(hidden()); triggers = dispatcher; }
    @Override public void animationEvents(art.arcane.animus.core.rig.NpcRig.Events events) { animationEvents = events; }
    @Override public void refresh() { refresh.set(true); }
    @Override public PlayerAccess<Player> players() { return players; }
    @Override public ViewerPreviews previews() { return previews; }
    /** Previews, plugin hiding and each NPC's viewers filter; thread-safe, since every actor publishes its spec and position. */
    @Override public art.arcane.animus.core.behavior.trigger.HiddenNpcs hidden() { return this::hiddenFrom; }
    boolean hiddenFrom(UUID viewer, String id, UUID npc) { return previews.hides(viewer, id, npc) || filtered(viewer, npc); }
    private boolean filtered(UUID viewer, UUID npc) {
        RegionActor actor = byUuid.get(npc);
        RegionActor.Publication now = actor == null ? null : actor.publication;
        if (now == null || now.spec().viewers() == art.arcane.animus.core.npc.ViewerFilter.NONE) return false;
        Player player = plugin.getServer().getPlayer(viewer);
        if (player == null) return false;
        double distance = 0;
        if (now.spec().viewers().range().isPresent()) {
            Location at = player.getLocation();
            WorldPosition npcAt = now.snapshot().position();
            distance = !npcAt.world().equals(at.getWorld().getUID().toString()) ? Double.POSITIVE_INFINITY : npcAt.point().distance(new Vec3(at.getX(), at.getY(), at.getZ()));
        }
        return now.spec().viewers().hides(viewer, distance, player::hasPermission, (String node) -> BukkitRuntimeHost.setAndHeld(player, node));
    }
    /** A preview candidate checked against this server, on the viewer's region. */
    DefinitionSpec<ItemStack> previewSpec(NpcDefinition definition) { return DefinitionSpec.parse(definition, geometries.keySet(), this::worldKey, DefinitionItems::stack); }

    /** Per region: false while this region's NPC moves and despawns wait for packet budget. */
    @Override public boolean cosmeticAllowed() { return budget.cosmeticAllowed(); }
    @Override public String status() {
        if (!available()) return "NPC runtime " + (closed ? "closed" : unavailable)
                + (!closed && packets == null && settings().enabled() && "disabled in config.toml".equals(unavailable) ? "; enabling it on Folia needs a restart" : "");
        int visible = 0;
        for (RegionViewer viewer : viewers.values()) visible += viewer.shown.get();
        int sleeping = 0;
        int playing = 0;
        for (RegionActor actor : actors.values()) { if (actor.routeSleeping) sleeping++; if (actor.performance.playing) playing++; }
        return "NPC runtime ready on Folia regions | active=" + index.size() + " | waiting=" + Math.max(0, actors.size() - index.size())
                + " | routes-sleeping=" + sleeping + " | recordings=" + playing + " | navigation-pressure=" + navigationPressureStatus
                + " | viewers=" + viewers.size() + " | visible=" + visible + " | handoffs=" + transfers.size() + " | file-reads=" + reads.get()
                + " | accepted=" + accepted.get() + " | rejected=" + rejected.get() + " | path-jobs=" + navigation.outstandingJobs()
                + " | mounted=" + (mounts.vehicleOf().size() + realVehicles.size()) + " | mount-problems=" + mounts.diagnostics().size() + " | riders=" + rides.size()
                + " | seated=" + seats.size()
                + (settings().enabled() ? "" : " | enabled=false applies after a restart on Folia")
                + (failures.last() == null ? "" : " | last-error=" + failures.last());
    }

    /** Any thread: concurrent maps and published views only. Presentation strain is reported when any region was short in the last second. */
    RuntimeGauges gauges() {
        if (!available()) return RuntimeGauges.NONE;
        int visible = 0, sleeping = 0;
        for (RegionViewer viewer : viewers.values()) visible += viewer.shown.get();
        List<RuntimeGauges.NpcPlace> places = new ArrayList<>();
        for (RegionActor actor : actors.values()) {
            if (actor.routeSleeping) sleeping++;
            RegionActor.Publication view = actor.publication;
            if (view == null || !view.live()) continue;
            ChunkPosition chunk = view.snapshot().position().chunk();
            places.add(new RuntimeGauges.NpcPlace(actor.uuid, chunk.world(), chunk.x(), chunk.z()));
        }
        int active = index.size();
        return new RuntimeGauges("Folia regions", runtime.npcs().snapshot().size(), active, Math.max(0, actors.size() - active), sleeping,
                viewers.size(), visible, 0, navigationPressure.lastDeferred(), navigation.outstandingJobs(), navigationPressure.pressured(),
                budget.recentlyShortOfPackets(), 0, navigationPressure.lastDeferred() > 0 ? 100 : 0, budget.recentlyShortOfPackets() ? 100 : 0, places);
    }

    @Override public String inspect(String id) {
        if (!available()) return "Runtime " + id + ": " + (closed ? "closed" : unavailable);
        NpcDefinition definition = runtime.npcs().snapshot().get(id);
        if (definition == null) return "Runtime " + id + ": unknown";
        if (!DefinitionSpec.spawned(definition)) return "Runtime " + id + ": despawned; /animus spawn " + id + " shows it";
        RegionActor actor = actors.get(id);
        String error = definitionErrors.get(id);
        if (actor == null) return "Runtime " + id + ": " + (skinReads.containsKey(id) ? "loading skin" : error == null ? "spawned, waiting to become active (at most " + MAX_ACTIVE + " active)" : "unavailable; " + error);
        RegionActor.Publication view = actor.publication;
        NpcOwnership.Phase phase = actor.owner.ownership().state().phase();
        String owner = phase == NpcOwnership.Phase.DORMANT ? "waiting" : phase.name().toLowerCase(java.util.Locale.ROOT);
        String state = view.live() ? "active" : actor.quarantined() ? "stopped until its definition changes or the NPCs reload"
                : phase == NpcOwnership.Phase.DORMANT ? "waiting for its chunk to load or a player nearby" : owner;
        return "Runtime " + id + ": " + state + "; uuid=" + actor.uuid + "; revision=" + definition.revision() + "; owner=" + owner
                + "; health=" + view.snapshot().health() + "; position=" + view.snapshot().position().point() + "; navigation=" + view.navigation()
                + NpcPresentation.describe(view.spec(), view.equipment().size(), packets.presentationAvailable())
                + actor.mountStatus() + (view.ride() ? "; ride=" + actor.rideSummary() : "")
                + actor.rigStatus()
                + (actor.error == null ? "" : "; last-valid-retained=true; " + actor.error);
    }
    @Override public List<String> validateActivation(NpcDefinition definition) {
        if (!available()) return List.of("NPC runtime " + (closed ? "closed" : unavailable));
        List<String> errors = new ArrayList<>(DefinitionSpec.validate(Objects.requireNonNull(definition), geometries.keySet(), this::worldKey, DefinitionItems::stack));
        errors.addAll(mountBlockers(definition));
        return List.copyOf(errors);
    }
    /** Structural mount problems stop an edit; a missing or dormant vehicle does not. Any thread: reads published definitions. */
    private List<String> mountBlockers(NpcDefinition definition) {
        Map<String, NpcDefinition> snapshot = runtime.npcs().snapshot();
        Map<String, MountRelations.Node> nodes = new HashMap<>();
        for (RegionActor actor : actors.values()) {
            DefinitionSpec<ItemStack> spec = actor.desired.spec();
            if (spec != null) nodes.put(actor.id, node(actor.id, actor.uuid, spec.definition()));
        }
        nodes.put(definition.id(), node(definition.id(), definition.uuid(), definition));
        return MountRelations.resolve(nodes.values(), (String id) -> uuidOf(snapshot, id)).diagnostics().stream()
                .filter((MountRelations.Diagnostic problem) -> problem.code().blocksActivation() && problem.id().equals(definition.id()))
                .map((MountRelations.Diagnostic problem) -> problem.field() + ": " + problem.message()).toList();
    }
    private static MountRelations.Node node(String id, UUID uuid, NpcDefinition definition) {
        return new MountRelations.Node(id, uuid, MountDeclaration.parse(definition.json()).orElse(null));
    }
    private static UUID uuidOf(Map<String, NpcDefinition> snapshot, String id) { NpcDefinition known = snapshot.get(id); return known == null ? null : known.uuid(); }
    /** Global region thread: passenger relations follow definition changes. */
    private void resolveMounts(Map<String, NpcDefinition> snapshot) {
        if (snapshot == mountSnapshot && !mountsDirty.getAndSet(false)) return;
        mountSnapshot = snapshot;
        // Relations follow the published definitions, so an edit counts as soon as it is published.
        List<MountRelations.Node> nodes = new ArrayList<>();
        for (RegionActor actor : actors.values()) {
            NpcDefinition definition = snapshot.get(actor.id);
            if (DefinitionSpec.spawned(definition) && definition.uuid().equals(actor.uuid)) nodes.add(node(actor.id, actor.uuid, definition));
        }
        MountRelations.Resolution next = MountRelations.resolve(nodes, (String id) -> uuidOf(snapshot, id), (MountRelations.Node node) -> {
            NpcDefinition current = snapshot.get(node.id());
            return !DefinitionSpec.spawned(current) || !current.uuid().equals(node.uuid());
        });
        List<MountRelations.Diagnostic> reported = new ArrayList<>(next.diagnostics());
        reported.removeAll(mounts.diagnostics());
        reported.stream().limit(20).forEach((MountRelations.Diagnostic problem) -> plugin.getLogger().warning("NPC mount: " + problem));
        mounts = next;
    }

    @Override public String rideStatus() {
        if (!available()) return "Players cannot ride NPCs: NPC runtime " + (closed ? "closed" : unavailable);
        if (packets.riderUnavailable() != null) return "Players cannot ride NPCs: " + packets.riderUnavailable();
        List<String> lines = new ArrayList<>();
        for (RegionRides.Lease<RegionActor> lease : rides.leases()) { String line = lease.actor().rideLine(); if (line != null) lines.add(line); }
        return "Riders " + rides.size() + "/" + art.arcane.animus.core.control.RideLedger.MAX_RIDERS + (lines.isEmpty() ? "" : " | " + String.join(" | ", lines));
    }
    /** Any thread: the ride's or seat's end runs on the NPC's owner. */
    @Override public boolean stopRider(String playerName) {
        if (!available()) throw new IllegalStateException("NPC runtime " + (closed ? "closed" : unavailable));
        for (RegionRides.Lease<RegionActor> lease : rides.leases()) {
            Player rider = online.get(lease.player());
            if (rider != null && rider.getName().equalsIgnoreCase(playerName))
                return endRide(lease, "stopped by administrator", ActorRide.Exit.RESTORE_POSITION);
        }
        for (RegionSeats.Lease<RegionActor> lease : seats.leases()) {
            Player seated = online.get(lease.player());
            if (seated != null && seated.getName().equalsIgnoreCase(playerName))
                return endSeat(lease, "stopped by administrator", ActorSeats.Exit.RESTORE_POSITION);
        }
        return false;
    }
    /** Any thread: who sits where, from each NPC's publication. */
    @Override public String seatStatus() {
        if (!available()) return "Seats unavailable: NPC runtime " + (closed ? "closed" : unavailable);
        List<String> lines = new ArrayList<>();
        for (RegionSeats.Lease<RegionActor> lease : seats.leases()) {
            List<RegionActor.Sitter> sitters = lease.actor().publication.sitters();
            for (int level = 0; level < sitters.size(); level++) {
                RegionActor.Sitter sitter = sitters.get(level);
                if (!sitter.player().getUniqueId().equals(lease.player())) continue;
                lines.add(sitter.player().getName() + " on " + lease.actor().id + (level == 0 ? "" : ", seat " + (level + 1)) + ": " + (sitter.attached() ? "seated" : "attaching"));
            }
        }
        return "Seated " + seats.size() + "/" + seatSettings().maximum() + (lines.isEmpty() ? "" : " | " + String.join(" | ", lines));
    }
    /** Any thread: turning sitting off gets the player off any NPC, on that NPC's owner. */
    @Override public boolean seatToggle(UUID player, Optional<Boolean> on) {
        boolean now = seatToggles.set(player, on.orElse(null));
        RegionSeats.Lease<RegionActor> lease = now ? null : seats.of(player);
        if (lease != null) endSeat(lease, "sitting-turned-off", ActorSeats.Exit.LEAVE_POSITION);
        return now;
    }
    /** Hands the end of a seat to the NPC's owner with the seat's generation; a dormant NPC's lease simply ends. */
    private boolean endSeat(RegionSeats.Lease<RegionActor> lease, String reason, ActorSeats.Exit exit) {
        RegionActor actor = lease.actor();
        boolean queued = actor.owner.submit(new OwnerMailbox.Work() {
            @Override public void run() { actor.endSeat(lease.generation(), reason, exit); }
            @Override public void refuse(String why) { seats.release(lease); }
        });
        if (!queued) seats.release(lease);
        return true;
    }
    /** Hands the end of a ride to the NPC's owner with the ride's epoch; a dormant NPC's lease simply ends. */
    private boolean endRide(RegionRides.Lease<RegionActor> lease, String reason, ActorRide.Exit exit) {
        RegionActor actor = lease.actor();
        boolean queued = actor.owner.submit(new OwnerMailbox.Work() {
            @Override public void run() { actor.endRide(lease.generation(), reason, exit); }
            @Override public void refuse(String why) { rides.release(lease); }
        });
        if (!queued) rides.release(lease);
        return true;
    }
    /** Owner of the player: the rider's viewer presents this NPC now. */
    boolean presents(Player player, UUID npc) {
        RegionViewer viewer = viewers.get(player.getUniqueId());
        return viewer != null && viewer.player == player && viewer.presents(npc);
    }
    /**
     * After a ride ended on the NPC's owner: on the rider's own scheduler, the detach reaches the rider's client before
     * the dismount teleport, then the player is told why.
     */
    void dismounted(Player player, RegionActor actor, WorldPosition target, String message) {
        if (!available()) return;
        players.deliver(player.getUniqueId(), (Player rider) -> {
            RegionViewer viewer = viewers.get(rider.getUniqueId());
            if (viewer != null && viewer.player == rider) viewer.detach(actor);
            if (target != null && rider.isOnline() && !rider.isDead()) {
                World world = world(target.world());
                org.bukkit.Location place = new org.bukkit.Location(world, target.point().x(), target.point().y(), target.point().z(), rider.getLocation().getYaw(), rider.getLocation().getPitch());
                if (world != null) regions.teleport(rider, place);
            }
            if (message != null && rider.isOnline()) BukkitChat.send(rider, message);
        });
    }
    @Override public Optional<String> selection(UUID viewer) {
        String id = selections.get(viewer);
        return id != null && runtime.npcs().snapshot().containsKey(id) ? Optional.of(id) : Optional.empty();
    }
    /** On the player's region: the looked-at or nearest NPC this player sees. */
    @Override public Optional<String> pick(UUID viewer) {
        RegionViewer seen = viewers.get(viewer);
        return seen == null || !regions.owns(seen.player) ? Optional.empty() : seen.pick();
    }
    /** On the player's region: the glow is viewer-private metadata, ended by the viewer's own tick. */
    @Override public boolean highlight(UUID viewer, String id, int ticks) {
        RegionViewer seen = viewers.get(viewer);
        return seen != null && regions.owns(seen.player) && seen.highlight(id, ticks);
    }
    @Override public void select(UUID viewer, String id) {
        if (!available()) throw new IllegalStateException("NPC runtime " + (closed ? "closed" : unavailable));
        if (!runtime.npcs().snapshot().containsKey(id)) throw new IllegalArgumentException("Unknown NPC: " + id);
        if (!selections.containsKey(viewer) && selections.size() >= settings().maximumViewers()) throw new IllegalStateException("Selection capacity reached; raise [npcs] maximumViewers in config.toml");
        selections.put(viewer, id);
    }
    /**
     * Starts combat on every NPC's owner. Null when it runs, otherwise why it cannot. Call once during startup, before
     * definitions activate; each NPC opens its own engine on its next owner turn. Routing starts even while
     * {@code [combat] enabled} is false, so a hotload can turn combat on.
     */
    public String enableCombat(art.arcane.animus.core.combat.ProtectionAdapter protection, String protectionName) {
        if (!available()) return "unavailable because the NPC runtime is: " + status();
        if (combat == null) combat = new RegionCombat(this, runtime.combatBudgets(), protection, protectionName);
        return null;
    }
    public String combatStatus() { RegionCombat module = combat; return module == null ? null : module.status(); }
    /**
     * On the projectile's region: region combat follows this projectile and stops it in the NPC's body, as it decides from
     * the NPC's published view.
     */
    public boolean combatStops(org.bukkit.entity.Projectile projectile, UUID npc) { RegionCombat module = combat; return module != null && module.stops(projectile, npc); }
    /** Owner of the NPC: the real entities that move with it; empty off its owner. */
    @Override public java.util.Set<UUID> attached(UUID npc) {
        RegionActor actor = available() ? byUuid.get(npc) : null;
        return actor == null || !actor.owner.owned() ? java.util.Set.of() : actor.attached();
    }
    /** On the entity's owner: this entity stands in for an NPC body, as a decoy that mobs fight. */
    public boolean combatStandIn(org.bukkit.entity.Entity entity) { RegionCombat module = combat; return module != null && module.decoy(entity); }
    public void combatStrikes(art.arcane.animus.bukkit.combat.ProjectileStrikes listener) { strikes = listener; }
    public String combatCommand(String id, art.arcane.animus.core.command.CombatControl.Operation operation, Optional<UUID> target) {
        return Objects.requireNonNull(combat, "Combat is not running").command(id, operation, target);
    }
    public String combatOperate(UUID npc, art.arcane.animus.core.behavior.builtin.BehaviorPlatform.CombatOperation operation, Optional<UUID> target) {
        RegionCombat module = combat;
        if (module == null) throw new art.arcane.animus.core.extension.CapabilityRefusal(art.arcane.animus.api.Outcome.Status.UNAVAILABLE, "combat-unavailable", "Combat is not running");
        return module.operate(npc, operation, target);
    }
    public art.arcane.animus.core.hire.HireDesk.Guarding combatGuarding() { return Objects.requireNonNull(combat, "Combat is not running").guarding(); }
    /** A combat NPC that has died while its definition stays spawned is still a combatant, so its death routine can speak. */
    @Override public Optional<ActiveNpc> combatant(UUID npc) {
        RegionActor actor = available() ? byUuid.get(npc) : null;
        RegionActor.Publication view = actor == null ? null : actor.publication;
        if (view == null || view.combat() == null || !DefinitionSpec.spawned(runtime.npcs().snapshot().get(actor.id))) return active(npc);
        return Optional.of(new ActiveNpc(actor.id, view.name(), view.snapshot()));
    }
    Player onlinePlayer(UUID id) { return online.get(id); }
    /** On the NPC's region owner: damage and death triggers, and the death event when health reached zero. */
    void damaged(UUID npc, String id, double amount, VirtualNpcState.Snapshot after, Optional<TriggerEvent.Attacker> attacker) {
        boolean died = after.health() == 0;
        TriggerDispatcher dispatcher = triggers;
        if (dispatcher != null) {
            dispatcher.publish(new TriggerEvent.Damage(npc, amount, attacker));
            if (died) { dispatcher.publish(new TriggerEvent.Death(npc, attacker)); dispatcher.dead(npc); }
        }
        if (died) NpcEvents.died(plugin.getServer(), npc, id, after.position(), attacker);
    }
    @Override public Optional<ActiveNpc> active(UUID npc) {
        RegionActor actor = available() ? byUuid.get(npc) : null;
        RegionActor.Publication view = actor == null ? null : actor.publication;
        return view == null || !view.live() ? Optional.empty() : Optional.of(new ActiveNpc(actor.id, view.name(), view.snapshot()));
    }
    @Override public SpatialNpcIndex.Scan nearbyNpcs(WorldPosition center, double radius, SpatialNpcIndex.Budget budget) {
        return index.scan(new SpatialNpcIndex.Query(center, radius), null, budget, (art.arcane.animus.core.virtual.ChunkPosition chunk) -> true);
    }
    /** Any thread: viewers mark the NPCs within their view distance every second, on whichever region owns them. */
    @Override public boolean watched(UUID npc) {
        RegionActor actor = available() ? byUuid.get(npc) : null;
        return actor != null && actor.watched();
    }
    @Override public String navigationStatus(String id) {
        if (!available()) return "Navigation " + id + ": " + (closed ? "closed" : unavailable);
        RegionActor actor = actors.get(id);
        RegionActor.Publication view = actor == null ? null : actor.publication;
        return "Navigation " + id + ": " + (view == null || !view.live() ? "not active" : view.navigation() + "; position=" + view.snapshot().position().point() + "; arrivals=" + view.arrivals());
    }

    @Override public boolean onOwner(UUID npc, Runnable work, Consumer<String> refused) { return submit(available() ? byUuid.get(npc) : null, work, refused); }
    @Override public boolean onOwner(String id, Runnable work, Consumer<String> refused) { return submit(available() ? actors.get(id) : null, work, refused); }
    private static boolean submit(RegionActor actor, Runnable work, Consumer<String> refused) {
        return actor != null && actor.owner.submit(new OwnerMailbox.Work() {
            @Override public void run() { work.run(); }
            @Override public void refuse(String reason) { refused.accept(reason); }
        });
    }

    @Override public WorldPosition navigationOrigin(String id) { return navigable(id).position(); }
    @Override public UUID navigate(String id, WorldPosition destination, MovementProfile.Mode mode, double blocksPerSecond) {
        RegionActor actor = navigable(id); Objects.requireNonNull(destination); Objects.requireNonNull(mode);
        return actor.navigate(destination, mode, blocksPerSecond);
    }
    @Override public boolean stopNavigation(String id) {
        RegionActor actor = owned(id);
        return actor != null && actor.stopNavigation();
    }
    /**
     * On the NPC's region: moves it at once onto clear, supported ground that region holds, as the menu's Bring here and
     * Stand still do. The destination may name its world as an NPC file does; false leaves the NPC where it is.
     */
    /**
     * On the NPC's region: a plugin's teleport within the NPC's world. A destination another region holds is checked there
     * and the NPC is handed over like any chunk crossing; the stage hears whether it moved.
     */
    public java.util.concurrent.CompletionStage<Boolean> teleport(String id, WorldPosition destination, float yaw, float pitch) {
        java.util.concurrent.CompletableFuture<Boolean> moved = new java.util.concurrent.CompletableFuture<>();
        RegionActor actor = available() ? actors.get(id) : null;
        String world = worldKey(destination.world());
        if (actor == null || world == null || !actor.owner.owned() || !actor.teleport(new WorldPosition(world, destination.point()), yaw, pitch, moved::complete)) moved.complete(false);
        return moved;
    }
    public boolean relocate(String id, WorldPosition destination) {
        RegionActor actor = available() ? actors.get(id) : null;
        String world = worldKey(destination.world());
        return actor != null && actor.owner.owned() && world != null && actor.relocate(new WorldPosition(world, destination.point()));
    }
    @Override public void lookAt(String id, WorldPosition target) { navigable(id).lookAt(Objects.requireNonNull(target)); }
    @Override public void pose(String id, String pose) { navigable(id).pose(Objects.requireNonNull(pose)); }
    @Override public void animate(String id, art.arcane.animus.core.npc.NpcAnimation animation) { navigable(id).animate(Objects.requireNonNull(animation)); }
    @Override public art.arcane.animus.core.npc.NpcAnchors.Anchor anchor(String id, String name) {
        return art.arcane.animus.core.npc.NpcAnchors.parse(navigable(id).spec.definition().json()).find(name)
                .orElseThrow(() -> new IllegalArgumentException("The NPC has no anchor named " + name));
    }
    @Override public void followRoute(String id, String route) { navigable(id).followRoute(route); }
    @Override public CompletableFuture<Void> awaitRoute(String id) { return navigable(id).awaitRoute(); }
    @Override public void playRecording(String id, String recording, Optional<art.arcane.animus.core.recording.Playback> playback) { navigable(id).playRecording(recording, playback); }
    @Override public boolean resumePatrol(String id) { return navigable(id).resumePatrol(); }
    @Override public void setAppearance(String id, Optional<String> name, Optional<String> skin, boolean reset) { navigable(id).setAppearance(name, skin, reset); }
    @Override public void bubble(String id, String text, int ticks) { navigable(id).bubble(text, ticks); }
    @Override public void setEquipment(String id, EquipmentSlot slot, ItemStack item) { navigable(id).setEquipment(slot, item); }
    @Override public void rest(String id, NpcPose pose) { navigable(id).rest(pose); }
    @Override public void setAttribute(String id, String attribute, java.util.OptionalDouble value) { navigable(id).setAttribute(attribute, value); }
    @Override public void setLookClose(String id, boolean enabled, java.util.OptionalDouble range, java.util.Optional<Boolean> lineOfSight) { navigable(id).setLookClose(enabled, range, lineOfSight); }
    @Override public void playAnimation(String id, String animation, double speed, Optional<String> loop, int layer) { navigable(id).playAnimation(animation, speed, loop, layer); }
    @Override public void stopAnimation(String id, java.util.OptionalInt layer, int fadeTicks) { navigable(id).stopAnimation(layer, fadeTicks); }

    private RegionActor navigable(String id) {
        RegionActor actor = owned(id);
        if (actor == null || !actor.navigable()) throw new IllegalStateException("The NPC is not active; it becomes active once its chunk loads or a player comes near, then retry");
        return actor;
    }
    /** The NPC, when the calling thread is its owner. */
    private RegionActor owned(String id) {
        if (!available()) throw new IllegalStateException("NPC runtime " + (closed ? "closed" : unavailable));
        RegionActor actor = actors.get(id);
        if (actor == null) return null;
        if (!actor.owner.owned()) throw new IllegalStateException("NPC " + id + " is owned by another region; run this on its owner");
        return actor;
    }

    // ---- Shared bookkeeping used by actors and viewers ----

    Geometry geometry(String type) { return geometries.get(type); }
    World world(String id) { return regions.world(id); }
    /** On the changed block's region thread: marks the NPCs standing on it, each checks its footing on its own owner tick. */
    void terrainChanged(String world, BlockPos at) {
        if (!available()) return;
        for (UUID npc : IdleFall.standingOn(index, world, at)) {
            RegionActor actor = byUuid.get(npc);
            if (actor != null) actor.supportWanted = true;
        }
    }
    /** The runtime key, the UUID, of the world a definition names by name, UUID or dimension key. */
    String worldKey(String name) {
        World world = BukkitWorldLookup.find(plugin.getServer(), name);
        return world == null ? null : world.getUID().toString();
    }
    /** A failure outside any viewer's session: shown in status and logged once per cause. */
    void noteFailure(String operation, String context, String error) { failures.record(operation, context, error); }
    /** On the NPC's owner: its turn, wake or adoption threw, and it stays down until its definition changes or the NPCs reload. */
    void ownerFailed(RegionActor actor, RuntimeException failure) { failures.fault("owner turn", "npc=" + actor.id, failure); }
    /** A chunk load event reported this chunk and no unload has followed. */
    boolean knownLoaded(ChunkPosition chunk) { return loaded.contains(chunk); }
    /** An owner saw the chunk loaded: chunks loaded before Animus enabled become known this way. */
    void observedLoaded(ChunkPosition chunk) { loaded.add(chunk); }
    boolean admitRead() {
        while (true) {
            int now = reads.get();
            if (now >= MAX_READS) return false;
            if (reads.compareAndSet(now, now + 1)) return true;
        }
    }
    void releaseRead() { reads.decrementAndGet(); }
    /** On the NPC's region owner: it became active or came back after dying. */
    void activated(UUID npc, String id, WorldPosition at) {
        TriggerDispatcher dispatcher = triggers;
        if (dispatcher != null) dispatcher.activated(npc);
        NpcEvents.spawned(plugin.getServer(), npc, id, at);
        spawns.accept(npc);
    }
    void waypoint(UUID npc, int waypoint) { TriggerDispatcher dispatcher = triggers; if (dispatcher != null) dispatcher.publish(new TriggerEvent.Waypoint(npc, waypoint)); }
    /** On the NPC's region owner. */
    void animationEvent(UUID npc, art.arcane.animus.core.rig.RigPlayback.Fired fired) {
        art.arcane.animus.core.rig.NpcRig.Events events = animationEvents;
        if (events != null) events.fired(npc, fired);
    }
    void animationFinished(UUID npc, String animation, int layer) {
        TriggerDispatcher dispatcher = triggers;
        if (dispatcher != null) dispatcher.publish(new TriggerEvent.AnimationFinished(npc, animation, layer));
    }
    /** Registers where a dormant NPC waits, or clears it. Removed NPCs that went dormant retire here. */
    void rest(RegionActor actor, ChunkPosition chunk) {
        ChunkPosition previous = actor.resting;
        if (previous != null) leave(resting, previous, actor);
        actor.resting = chunk;
        if (chunk == null) return;
        join(resting, chunk, actor);
        if (actor.desired.spec() == null) actor.owner.retireUnowned();
        else if (!closed && loaded.contains(chunk) && !actor.quarantined()) wakeRequests.add(actor);
    }
    /** Owner bookkeeping for chunk-unload lookups. */
    void anchor(RegionActor actor, ChunkPosition from, ChunkPosition to) {
        if (from != null) leave(anchored, from, actor);
        if (to != null) join(anchored, to, actor);
    }
    void forget(RegionActor actor) {
        mountsDirty.set(true);
        actors.remove(actor.id, actor);
        byUuid.remove(actor.uuid, actor);
        wakeRequests.remove(actor);
        if (actor.replaced || closed) return;
        // A newer definition may have arrived while the owner retired the old one; the control tick checks again.
        if (actor.desired.spec() != null) { rechecks.add(actor.id); return; }
        if (!actor.announced) return;
        TriggerDispatcher dispatcher = triggers;
        if (dispatcher != null) dispatcher.deactivated(actor.uuid);
        NpcEvents.despawned(plugin.getServer(), actor.uuid, actor.id);
        despawns.accept(actor.uuid);
    }
    private static void join(Map<ChunkPosition, Set<RegionActor>> map, ChunkPosition chunk, RegionActor actor) {
        map.compute(chunk, (key, set) -> { Set<RegionActor> bucket = set == null ? ConcurrentHashMap.newKeySet() : set; bucket.add(actor); return bucket; });
    }
    private static void leave(Map<ChunkPosition, Set<RegionActor>> map, ChunkPosition chunk, RegionActor actor) {
        map.computeIfPresent(chunk, (key, set) -> { set.remove(actor); return set.isEmpty() ? null : set; });
    }

    /**
     * Viewer owner only: wakes dormant NPCs in loaded chunks that this player's region owns, and marks every active NPC
     * within view distance as watched, on any region, so its patrol keeps walking (see {@link RegionActor#watched()}).
     */
    void wakeNear(Player player, WorldPosition at) {
        World world = player.getWorld();
        int radius = (int) Math.ceil(settings().viewDistance() / 16), centerX = Math.floorDiv((int) Math.floor(at.point().x()), 16), centerZ = Math.floorDiv((int) Math.floor(at.point().z()), 16);
        long now = System.nanoTime();
        for (int x = centerX - radius; x <= centerX + radius; x++) for (int z = centerZ - radius; z <= centerZ + radius; z++) {
            Set<RegionActor> active = anchored.get(new ChunkPosition(at.world(), x, z));
            if (active != null) for (RegionActor actor : active) actor.watchedNanos = now;
        }
        for (int x = centerX - radius; x <= centerX + radius; x++) for (int z = centerZ - radius; z <= centerZ + radius; z++) {
            Set<RegionActor> waiting = resting.get(new ChunkPosition(at.world(), x, z));
            if (waiting == null || !regions.owns(world, x, z, x, z) || !world.isChunkLoaded(x, z)) continue;
            for (RegionActor actor : List.copyOf(waiting)) {
                if (actor.quarantined()) continue;
                if (budget.take(RegionBudget.Kind.WAKES, 1) == 0) return;
                actor.owner.wake();
            }
        }
    }

    // ---- Viewers, on each player's own scheduler ----

    int viewerCount() { return viewers.size(); }
    boolean current(RegionViewer viewer) { return !closed && viewers.get(viewer.id) == viewer; }
    /** Player owner only. */
    private void admit(Player player) {
        if (!available() || !regions.owns(player) || !player.isOnline() || player.isDead()) return;
        UUID id = player.getUniqueId();
        if (viewers.containsKey(id) || viewerFailures.containsKey(id) || !takeViewerSlot()) return;
        RegionViewer viewer;
        try { viewer = new RegionViewer(this, player, epochs.capture(player)); }
        catch (RuntimeException failure) { viewerSlots.decrementAndGet(); failures.record("viewer admission", "viewer=" + player.getName(), failure); return; }
        if (viewers.putIfAbsent(id, viewer) != null) { viewerSlots.decrementAndGet(); return; }
        try {
            packets.watch(player, (target, callback) -> regions.execute(target, callback, () -> {}), viewer::interact)
                    .whenComplete((nothing, failure) -> viewer.enqueue(() -> {
                        if (!current(viewer)) return;
                        if (failure == null) viewer.ready = true; else watchFailed(viewer, failure);
                    }));
        } catch (ReflectiveOperationException | RuntimeException failure) { watchFailed(viewer, failure); return; }
        viewer.task = regions.repeat(player, viewer::tick, () -> retire(viewer));
        if (!current(viewer)) viewer.close();
    }
    /** A viewer slot under the current {@code maximumViewers}; viewers above a lowered maximum keep theirs. */
    private boolean takeViewerSlot() {
        int maximum = settings().maximumViewers();
        while (true) {
            int used = viewerSlots.get();
            if (used >= maximum) return false;
            if (viewerSlots.compareAndSet(used, used + 1)) return true;
        }
    }
    private static String context(RegionViewer viewer, RegionActor actor) {
        return "viewer=" + viewer.player.getName() + (actor == null ? "" : ", npc=" + actor.id);
    }
    /** Player owner only. A watch that ended (the connection closed or was re-watched) is not an error: the viewer is dropped and watched again. */
    void fail(RegionViewer viewer, String operation, RegionActor actor, Throwable failure) {
        if (!current(viewer)) return;
        if (RuntimeFailures.viewerGone(failure)) { lost(viewer); return; }
        fail(viewer, operation, actor, PersistedNpcService.concise(failure));
    }
    void fail(RegionViewer viewer, String operation, RegionActor actor, String error) {
        if (!current(viewer)) return;
        failures.record(operation, context(viewer, actor), error);
        if (viewerFailures.size() < settings().maximumViewers()) viewerFailures.put(viewer.id, error);
        disconnect(viewer);
    }
    /** Player owner only. Cosmetic work failed: an error is recorded and the viewer keeps its session. True when the watch had ended and the viewer was dropped. */
    boolean cosmeticFailed(RegionViewer viewer, String operation, RegionActor actor, Throwable failure) {
        if (RuntimeFailures.viewerGone(failure)) { if (current(viewer)) lost(viewer); return true; }
        failures.record(operation, context(viewer, actor), failure);
        return false;
    }
    /** Player owner only: drops a viewer whose watch ended without counting it as a failure, and watches it again. */
    private void lost(RegionViewer viewer) {
        disconnect(viewer);
        admit(viewer.player);
    }
    /** A closed connection waits quietly for the quit, rejoin, teleport or respawn that follows it. */
    private void watchFailed(RegionViewer viewer, Throwable failure) {
        if (!current(viewer)) return;
        if (!RuntimeFailures.viewerGone(failure)) { fail(viewer, "watch", null, failure); return; }
        failures.watchEnded(viewer.player.getName(), failure);
        if (viewerFailures.size() < settings().maximumViewers()) viewerFailures.put(viewer.id, "connection closed");
        disconnect(viewer);
    }
    /** Network and pure state only, so a scheduler retirement callback may call it. */
    void disconnect(RegionViewer viewer) {
        if (!viewers.remove(viewer.id, viewer)) return;
        published.left(viewer.id);
        viewerSlots.decrementAndGet();
        viewer.close();
        NativePacketAdapter adapter = packets;
        if (adapter != null) adapter.forget(viewer.player);
    }
    /** Player owner only: a fresh lease with a fresh epoch, after a teleport, world change or respawn. */
    void reset(RegionViewer viewer) {
        disconnect(viewer);
        viewerFailures.remove(viewer.id);
        admit(viewer.player);
    }
    private void retire(RegionViewer viewer) { disconnect(viewer); }
    private void resetLater(Player player) {
        RegionViewer viewer = viewers.get(player.getUniqueId());
        if (viewer != null && viewer.player == player) disconnect(viewer);
        viewerFailures.remove(player.getUniqueId());
        if (available()) regions.execute(player, () -> admit(player), () -> {});
    }

    /** Players a region thread owns, indexed by chunk for that region's current tick. */
    private static final class OwnedPlayers {
        final NearbyPlayers<Player> index = new NearbyPlayers<>((Player player) -> player.isOnline() ? RegionViewer.position(player.getLocation()) : null);
        RegionScheduler.Tick tick;
    }
    private final ThreadLocal<OwnedPlayers> ownedPlayers = ThreadLocal.withInitial(OwnedPlayers::new);
    private final PlayerAccess<Player> players = new PlayerAccess<Player>() {
        @Override public boolean online(UUID player) { return online.containsKey(player); }
        @Override public Optional<Player> owned(UUID player) {
            Player online = RegionNpcRuntime.this.online.get(player);
            return online != null && regions.owns(online) ? Optional.of(online) : Optional.empty();
        }
        @Override public List<Player> ownedNear(WorldPosition at, double radius, int limit) {
            RegionScheduler.Tick tick = regions.tick();
            if (tick == null) return List.of();
            OwnedPlayers owned = ownedPlayers.get();
            if (!tick.equals(owned.tick)) {
                // This region's players only, once per region tick; later lookups visit nearby chunks only.
                List<Player> mine = new ArrayList<>();
                for (Player candidate : online.values()) if (regions.owns(candidate)) mine.add(candidate);
                owned.index.rebuild(mine); owned.tick = tick;
            }
            return owned.index.near(at, radius, limit);
        }
        @Override public List<UUID> elsewhereNear(WorldPosition at, double radius, int limit) {
            List<UUID> elsewhere = new ArrayList<>();
            for (UUID id : published.near(at, radius, limit + 64)) {
                Player candidate = online.get(id);
                if (candidate != null && !regions.owns(candidate)) elsewhere.add(id);
                if (elsewhere.size() >= limit) break;
            }
            return elsewhere;
        }
        @Override public boolean deliver(UUID player, Consumer<Player> action) {
            Player target = online.get(player);
            if (target == null) return false;
            if (regions.owns(target)) { action.accept(target); return true; }
            return regions.execute(target, () -> action.accept(target), () -> {});
        }
        @Override public boolean console(Runnable action) { return regions.global(action); }
    };

    // ---- Control plane on the global region thread ----

    private void controlTick() {
        if (!available()) return;
        controlTicks++;
        try {
            NavigationSettings navigationSettings = navigationSettings();
            if (navigationSettings != appliedNavigation) { appliedNavigation = navigationSettings; navigation.limits(navigationSettings.limits()); }
            navigationPressure.observe(controlTicks, budget.drainRefusedRoutes(), "routesPerTick=" + navigationSettings.routesPerTick()
                    + ", motionCellsPerTick=" + navigationSettings.motionCellsPerTick() + ", planningStartsPerTick=" + navigationSettings.planningStartsPerTick()
                    + " per region in [navigation] of config.toml").ifPresent(plugin.getLogger()::warning);
            navigationPressureStatus = navigationPressure.describe();
            if (controlTicks % 1200 == 0) budget.forgetIdleRegions(System.nanoTime());
            for (int i = 0; i < MAX_READS; i++) { SkinRead read = skinCompletions.poll(); if (read == null) break; finishSkin(read); }
            boolean forced = refresh.getAndSet(false);
            Map<String, NpcDefinition> snapshot = runtime.npcs().snapshot();
            if (snapshot.size() > MAX_DEFINITIONS) throw new IllegalStateException("Definition runtime limit exceeded: " + MAX_DEFINITIONS);
            definitions.publish(snapshot, forced);
            resolveMounts(snapshot);
            if (forced) viewerFailures.clear();
            int work = 0;
            while (work < RECONCILE_WORK) {
                if (changes.isEmpty()) {
                    DefinitionQueue.Batch batch = definitions.poll(RECONCILE_WORK - work); work += batch.examined();
                    changes.addAll(batch.changes());
                    if (changes.isEmpty() || work >= RECONCILE_WORK) break;
                }
                DefinitionQueue.Change change = changes.peekFirst();
                if (!definitions.current(change)) { changes.removeFirst(); continue; }
                try { if (!reconcile(change)) break; }
                catch (RuntimeException failure) { activationFailed(change.id(), failure); }
                changes.removeFirst(); work++;
            }
            for (Iterator<String> pending = rechecks.iterator(); pending.hasNext(); ) {
                String id = pending.next(); pending.remove();
                NpcDefinition definition = snapshot.get(id);
                if (definition == null || actors.containsKey(id)) continue;
                try { reconcile(new DefinitionQueue.Change(id, definition)); }
                catch (RuntimeException failure) { activationFailed(id, failure); }
            }
            long now = System.nanoTime();
            for (RegionActor actor : List.copyOf(transfers)) if (actor.owner.expireTransfer(now) || !actor.owner.transferring()) transfers.remove(actor);
            int wakes = 0;
            for (Iterator<RegionActor> pending = wakeRequests.iterator(); pending.hasNext() && wakes < WAKES_PER_TICK; ) {
                RegionActor actor = pending.next(); pending.remove(); wakes++;
                ChunkPosition at = actor.resting;
                // Only chunks a load event reported are addressed; scheduling never asks for an absent chunk.
                if (at != null && loaded.contains(at)) regions.execute(at, actor.owner::wake);
            }
            if (controlTicks % 100 == 0) {
                int admitted = 0;
                for (Player player : online.values()) {
                    if (admitted >= ADMISSIONS_PER_PASS || viewers.size() >= settings().maximumViewers()) break;
                    if (viewers.containsKey(player.getUniqueId()) || viewerFailures.containsKey(player.getUniqueId())) continue;
                    admitted++;
                    regions.execute(player, () -> admit(player), () -> {});
                }
            }
        } catch (RuntimeException failure) {
            failures.fault("control tick", "", failure);
        }
    }
    /** One definition failed to reconcile: it is logged with its stack trace and shown in inspect until it changes or the NPCs reload. */
    private void activationFailed(String id, RuntimeException failure) {
        failures.fault("activation", "npc=" + id, failure);
        String error = "stopped after a runtime failure while starting: " + PersistedNpcService.concise(failure);
        RegionActor actor = actors.get(id);
        if (actor != null) actor.error = error; else definitionErrors.put(id, error);
    }
    private void warnActivation(String message) { plugin.getLogger().warning(message); }
    private boolean reconcile(DefinitionQueue.Change change) {
        NpcDefinition definition = change.definition();
        RegionActor actor = actors.get(change.id());
        if (!DefinitionSpec.spawned(definition)) {
            definitionErrors.remove(change.id()); activationWarnings.cleared(change.id());
            SkinRead read = skinReads.remove(change.id()); if (read != null) read.cancelled = true;
            if (actor != null) remove(actor);
            return true;
        }
        SkinRead pending = skinReads.get(change.id());
        if (pending != null && pending.spec.definition() != definition) { pending.cancelled = true; skinReads.remove(change.id()); pending = null; }
        DefinitionSpec<ItemStack> spec;
        try { spec = DefinitionSpec.parse(definition, geometries.keySet(), this::worldKey, DefinitionItems::stack); }
        catch (IllegalArgumentException invalid) {
            if (actor != null) actor.error = invalid.getMessage(); else definitionErrors.put(change.id(), invalid.getMessage());
            activationWarnings.failed(change.id(), invalid.getMessage());
            return true;
        }
        RegionActor.Desired current = actor == null ? null : actor.desired;
        if (current != null && current.spec() != null && current.spec().serialized().equals(spec.serialized())) {
            actor.error = null; actor.reread = true; activationWarnings.cleared(change.id());
            if (actor.failedWith != null) { actor.failedWith = null; wakeRequests.add(actor); }
            return true;
        }
        if (pending != null) return true;
        if (spec.skin() == null) { apply(spec, null); return true; }
        if (skinReads.size() >= MAX_READS) return false;
        SkinRead read = new SkinRead(spec);
        skinReads.put(change.id(), read);
        try { io.execute(read); }
        catch (RejectedExecutionException full) { skinReads.remove(change.id()); definitionErrors.put(change.id(), "$.skin: I/O queue is full; retry reload"); }
        return true;
    }
    private void finishSkin(SkinRead read) {
        if (skinReads.get(read.spec.definition().id()) != read || read.cancelled) return;
        skinReads.remove(read.spec.definition().id());
        if (runtime.npcs().snapshot().get(read.spec.definition().id()) != read.spec.definition()) return;
        if (read.failure != null) {
            RegionActor actor = actors.get(read.spec.definition().id());
            if (actor != null) actor.error = "$.skin: " + read.failure; else definitionErrors.put(read.spec.definition().id(), "$.skin: " + read.failure);
            activationWarnings.failed(read.spec.definition().id(), "$.skin: " + read.failure);
            return;
        }
        apply(read.spec, read.skin);
    }
    private void apply(DefinitionSpec<ItemStack> spec, BodySkin skin) {
        String id = spec.definition().id();
        definitionErrors.remove(id); activationWarnings.cleared(id);
        RegionActor.Desired desired = new RegionActor.Desired(spec, skin);
        RegionActor actor = actors.get(id);
        if (actor != null && !actor.uuid.equals(spec.definition().uuid())) { remove(actor); actor = null; }
        if (actor != null) {
            RegionActor.Desired previous = actor.desired;
            boolean moved = previous.spec() == null || !previous.spec().position().equals(spec.position());
            // A dormant NPC has no owner to apply a new position, so a fresh one starts at the new place.
            if (moved) {
                actor.replaced = true;
                if (actor.owner.retireUnowned()) { create(desired, actor.announced); return; }
                actor.replaced = false;
            }
            actor.desired = desired;
            NpcOwnership.Phase phase = actor.owner.ownership().state().phase();
            if (phase == NpcOwnership.Phase.DORMANT) wakeRequests.add(actor);
            // The owner may have retired it just before this write: look again on the next control tick.
            if (phase == NpcOwnership.Phase.RETIRED) rechecks.add(id);
            return;
        }
        if (actors.size() >= MAX_ACTIVE) { failures.record("activation", "", "Active definition capacity reached: " + MAX_ACTIVE); return; }
        create(desired, false);
    }
    private void create(RegionActor.Desired desired, boolean announced) {
        RegionActor actor = new RegionActor(this, desired, announced);
        actors.put(actor.id, actor); byUuid.put(actor.uuid, actor);
        mountsDirty.set(true);
        rest(actor, desired.spec().position().chunk());
        wakeRequests.add(actor);
    }
    private void remove(RegionActor actor) {
        actor.desired = REMOVED;
        actor.owner.retireUnowned();
    }

    // ---- Events, each on the thread that owns its subject ----

    @EventHandler public void join(PlayerJoinEvent event) {
        Player player = event.getPlayer();
        online.put(player.getUniqueId(), player);
        viewerFailures.remove(player.getUniqueId());
        admit(player);
    }
    @EventHandler public void quit(PlayerQuitEvent event) {
        Player player = event.getPlayer();
        rideEnding(player, "offline");
        online.remove(player.getUniqueId(), player);
        previews.left(player.getUniqueId());
        RegionViewer viewer = viewers.get(player.getUniqueId());
        if (viewer != null && viewer.player == player) disconnect(viewer);
        selections.remove(player.getUniqueId());
        viewerFailures.remove(player.getUniqueId());
    }
    @EventHandler(priority = EventPriority.MONITOR, ignoreCancelled = true) public void teleport(PlayerTeleportEvent event) { rideEnding(event.getPlayer(), "teleported"); resetLater(event.getPlayer()); }
    @EventHandler public void changedWorld(PlayerChangedWorldEvent event) { rideEnding(event.getPlayer(), "world-changed"); resetLater(event.getPlayer()); }
    @EventHandler(priority = EventPriority.MONITOR) public void death(PlayerDeathEvent event) { rideEnding(event.getEntity(), "death"); }
    /** On the player's own scheduler: the destination of a quit, death or teleport belongs to someone else, so the rider stays where it is. */
    private void rideEnding(Player player, String reason) {
        RegionRides.Lease<RegionActor> lease = rides.ofRider(player.getUniqueId());
        if (lease != null) endRide(lease, reason, ActorRide.Exit.LEAVE_POSITION);
        RegionSeats.Lease<RegionActor> seat = seats.of(player.getUniqueId());
        if (seat != null) endSeat(seat, reason, ActorSeats.Exit.LEAVE_POSITION);
    }
    @EventHandler public void respawn(PlayerRespawnEvent event) { resetLater(event.getPlayer()); }
    @EventHandler public void chunkLoaded(ChunkLoadEvent event) {
        ChunkPosition chunk = new ChunkPosition(event.getWorld().getUID().toString(), event.getChunk().getX(), event.getChunk().getZ());
        loaded.add(chunk);
        Set<RegionActor> waiting = resting.get(chunk);
        if (waiting == null) return;
        // A wake that misses this event, for budget or because the chunk is not yet ready, is retried once next tick.
        for (RegionActor actor : List.copyOf(waiting))
            if (!actor.quarantined() && (budget.take(RegionBudget.Kind.WAKES, 1) == 0 || !actor.owner.wake())) wakeRequests.add(actor);
    }
    @EventHandler(priority = EventPriority.MONITOR) public void chunkUnloaded(ChunkUnloadEvent event) {
        ChunkPosition chunk = new ChunkPosition(event.getWorld().getUID().toString(), event.getChunk().getX(), event.getChunk().getZ());
        loaded.remove(chunk);
        Set<RegionActor> here = anchored.get(chunk);
        if (here != null) for (RegionActor actor : List.copyOf(here)) actor.owner.unloading(chunk);
    }

    @Override public void close() {
        if (closed) return;
        closed = true;
        try { settingsSubscription.close(); } catch (Exception ignored) { /* Removing a listener cannot fail. */ }
        previews.close();
        if (control != null) try { control.close(); } catch (Exception ignored) { /* The global scheduler already stopped. */ }
        HandlerList.unregisterAll(this);
        for (RegionActor actor : actors.values()) actor.owner.shutdown();
        rides.clear();
        seats.clear();
        realVehicles.clear();
        if (combat != null) combat.close();
        // Viewer state belongs to each player's region; shutdown only stops the tasks and closes the network sessions.
        for (RegionViewer viewer : viewers.values()) viewer.stop();
        viewers.clear(); actors.clear(); byUuid.clear(); transfers.clear(); wakeRequests.clear(); resting.clear(); anchored.clear();
        for (SkinRead read : skinReads.values()) read.cancelled = true;
        skinReads.clear(); skinCompletions.clear(); changes.clear(); definitions.clear(); selections.clear();
        if (navigation != null) navigation.close();
        if (packets != null) packets.close();
    }

    private final class SkinRead implements Runnable {
        final DefinitionSpec<ItemStack> spec; volatile boolean cancelled; BodySkin skin; String failure;
        SkinRead(DefinitionSpec<ItemStack> spec) { this.spec = spec; }
        @Override public void run() {
            try { if (!cancelled && !closed) skin = SkinDocuments.read(runtime.documents(), spec.skin()); }
            catch (Exception problem) { failure = PersistedNpcService.concise(problem); }
            if (!closed) skinCompletions.add(this);
        }
    }
}

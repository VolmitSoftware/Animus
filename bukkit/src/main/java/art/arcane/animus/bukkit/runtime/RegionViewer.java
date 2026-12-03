package art.arcane.animus.bukkit.runtime;

import art.arcane.animus.bukkit.BukkitChat;
import art.arcane.animus.core.text.Palette;
import art.arcane.animus.core.metrics.Subsystem;
import art.arcane.animus.core.text.RichText;
import art.arcane.animus.core.config.NpcRuntimeSettings;
import art.arcane.animus.core.presentation.BodyRules;
import art.arcane.animus.core.runtime.NearestSelection;
import art.arcane.animus.core.runtime.NpcPresentation;
import art.arcane.animus.core.runtime.NpcRuntime;
import art.arcane.animus.core.runtime.PresentationPressure;
import art.arcane.animus.core.runtime.PreviewBodies;
import art.arcane.animus.core.runtime.SelectionPick;
import art.arcane.animus.core.runtime.ViewerOutbox;
import art.arcane.animus.core.control.LookClose;
import art.arcane.animus.core.presentation.BodyLook;
import art.arcane.animus.core.virtual.Hitbox;
import art.arcane.animus.core.presentation.BodyPose;
import art.arcane.animus.core.presentation.BodyTransport;
import art.arcane.animus.core.rig.DisplayTransform;
import art.arcane.animus.core.rig.NpcRig;
import art.arcane.animus.core.rig.RigFrame;
import art.arcane.animus.core.rig.RigView;
import org.bukkit.inventory.ItemStack;
import art.arcane.animus.bukkit.event.VirtualNpcInteractionEvent;
import art.arcane.animus.bukkit.packet.NativePacketAdapter;
import art.arcane.animus.bukkit.packet.NativeViewerEpoch;
import art.arcane.animus.core.behavior.trigger.ProximityTracker;
import art.arcane.animus.core.behavior.trigger.TriggerDispatcher;
import art.arcane.animus.core.behavior.trigger.TriggerEvent;
import art.arcane.animus.core.virtual.ChunkPosition;
import art.arcane.animus.core.virtual.DragonBody;
import art.arcane.animus.core.virtual.Vec3;
import art.arcane.animus.core.virtual.ViewerSession;
import art.arcane.animus.core.virtual.VirtualNpcState;
import art.arcane.animus.core.virtual.WorldPosition;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Deque;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import java.util.concurrent.CompletionStage;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.function.Predicate;
import java.util.function.Supplier;
import org.bukkit.FluidCollisionMode;
import org.bukkit.Location;
import org.bukkit.World;
import org.bukkit.entity.Player;
import org.bukkit.inventory.ItemStack;
import org.bukkit.util.Vector;

/**
 * One player's presentation of persisted NPCs on Folia. Runs on the player's own entity scheduler and reads NPCs only
 * through their immutable {@link RegionActor.Publication}. An interaction is honoured only when the player's region
 * also owns the NPC; otherwise it is refused, never answered from another region's live state.
 */
final class RegionViewer {
    static final int MAX_COMPLETIONS = 64, WAKE_INTERVAL = 20, ROSTER_RESEND_TICKS = 20;
    private final RegionNpcRuntime host;
    final Player player;
    final UUID id, world;
    final NativeViewerEpoch.Stamp epoch;
    final ViewerSession guard;
    final PreviewBodies<Player, ItemStack> preview;
    private final Map<UUID, Presented> visible = new HashMap<>(), retiring = new HashMap<>();
    /** Real entities that carry NPC bodies or seated players for this player, by native ID, as last sent. */
    private final Map<Integer, Carry> carried = new HashMap<>();
    /** {@code cosmeticOrder} holds the same bodies as {@code presentationOrder}, in its own rotation for cosmetic work. */
    private final Deque<Presented> retirements = new ArrayDeque<>(), presentationOrder = new ArrayDeque<>(), cosmeticOrder = new ArrayDeque<>();
    /** Packet operations handed to the transport and not yet finished, bounded by {@code [npcs] queuePerViewer}. */
    private final ViewerOutbox outbox = new ViewerOutbox();
    private final ConcurrentLinkedQueue<Runnable> completions = new ConcurrentLinkedQueue<>();
    private final AtomicInteger queued = new AtomicInteger();
    final AtomicInteger shown = new AtomicInteger();
    private final NearestSelection nearest = new NearestSelection();
    private ProximityTracker proximity;
    private int nativeIds, pendingSpawns, bones;
    private long ticks, updates;
    /** The body glowing for this player alone after a selection, and the viewer tick its glow ends on. */
    private Presented glowing;
    private long glowEnds;
    private final long phase = java.util.concurrent.ThreadLocalRandom.current().nextLong(1 << 20);
    volatile boolean ready, failed;
    volatile AutoCloseable task;

    RegionViewer(RegionNpcRuntime host, Player player, NativeViewerEpoch.Stamp epoch) {
        this.host = host; this.player = player; this.epoch = epoch;
        id = player.getUniqueId(); world = player.getWorld().getUID();
        preview = new PreviewBodies<>(host.previews, id);
        guard = new ViewerSession(id, UUID.randomUUID(), LIMITS);
    }

    /** The session guard allows the most {@code maximumVisible} may be; the cap itself is checked before each spawn, so a hotloaded cap never refuses a spawn already sent. */
    private static final ViewerSession.Limits LIMITS = new ViewerSession.Limits(NpcRuntimeSettings.MAXIMUM_VISIBLE, RegionNpcRuntime.MAX_ISSUED_IDS, 100_000_000L, 4.5);

    /** Packet completions arrive on Netty; they are applied on the next viewer tick, on the player's owner. */
    void enqueue(Runnable completion) {
        if (queued.incrementAndGet() > MAX_COMPLETIONS) { queued.decrementAndGet(); failed = true; return; }
        completions.add(completion);
    }

    /** Player owner only. A fault ends this viewer's lease; it never escapes into the region tick. */
    void tick() {
        long started = host.metrics.start();
        try { turn(); }
        catch (RuntimeException failure) { host.fail(this, "viewer tick", null, failure); }
        finally { host.metrics.stop(Subsystem.PRESENTATION, started); }
    }
    private void turn() {
        if (!host.current(this)) return;
        if (!host.regions.owns(player)) return;
        // Overflowed callbacks: rebuild this viewer from scratch instead of leaving it without NPCs until it rejoins.
        if (failed) { host.noteFailure("packet callbacks", "viewer=" + player.getName(), "Packet callback queue full; the viewer is shown its NPCs again"); host.reset(this); return; }
        if (!player.isOnline()) { host.disconnect(this); return; }
        if (player.isDead()) { host.disconnect(this); return; }
        if (!epoch.equals(host.epochs.capture(player)) || !world.equals(player.getWorld().getUID())
                || guard.issuedCount() >= RegionNpcRuntime.MAX_ISSUED_IDS - host.settings().maximumVisible()) {
            host.reset(this); return;
        }
        ticks++;
        for (int i = 0; i < MAX_COMPLETIONS; i++) {
            Runnable completion = completions.poll();
            if (completion == null) break;
            queued.decrementAndGet();
            completion.run();
            if (!host.current(this)) return;
        }
        if (glowing != null && ticks >= glowEnds && unglow()) glowing = null;
        WorldPosition at = position(player.getLocation());
        host.published.at(id, at);
        TriggerDispatcher dispatcher = host.triggers;
        if (dispatcher != null) {
            if (proximity == null) proximity = new ProximityTracker(dispatcher::proximityLimits, host.index, dispatcher::hides);
            proximity.tick(dispatcher.proximityPlan(), List.of(id), viewer -> Optional.of(at), dispatcher::publish);
        }
        if ((ticks - 1) % WAKE_INTERVAL == 0) host.wakeNear(player, at);
        // Viewers take turns: with more viewers than updatesPerTick, each one updates every stride ticks, offset by its own phase.
        int stride = Math.max(1, (host.viewerCount() + host.settings().updatesPerTick() - 1) / host.settings().updatesPerTick());
        if ((ticks + phase) % stride != 0 || host.budget.take(RegionBudget.Kind.VIEWERS, 1) == 0) return;
        // An equal share of the region's packet work, so the first viewers in scheduler order cannot use all of it.
        int share = Math.max(2, host.settings().packetsPerTick() / Math.max(1, Math.min(host.settings().updatesPerTick(), host.viewerCount())));
        int budget = host.budget.take(RegionBudget.Kind.PACKETS, share);
        int used = update(at, budget);
        if (used >= budget) host.budget.shortOfPackets();
        // Cosmetic work spends only what this viewer's despawns, moves and spawns left, and slows or pauses while the region is short.
        if (host.budget.cosmeticAllowed(updates)) used += presentCosmetics(budget - used);
        host.budget.refund(RegionBudget.Kind.PACKETS, budget - used);
    }

    private int update(WorldPosition at, int packetBudget) {
        int sent = 0;
        updates++;
        double range = host.settings().viewRange(host.regions.viewDistance(player));
        Map<Long, Boolean> delivered = new HashMap<>();
        Predicate<ChunkPosition> sentChunk = chunk -> chunk.world().equals(at.world())
                && delivered.computeIfAbsent(ChunkPosition.key(chunk.x(), chunk.z()), ignored -> host.regions.sent(player, chunk.x(), chunk.z()));
        for (Presented body : List.copyOf(visible.values())) if (!eligible(body.actor.publication, at, range, sentChunk)) retire(body);
        while (!retirements.isEmpty() && sent < packetBudget && admit(PresentationPressure.Tier.DESPAWN)) {
            Presented body = retirements.removeFirst(); sent++;
            handOver(() -> host.packets.despawn(player, body.body)).whenComplete((nothing, failure) -> enqueue(() -> {
                if (!host.current(this)) return;
                body.despawnFinished = true;
                if (failure != null) host.fail(this, "despawn", body.actor, failure); else release(body);
            }));
        }
        if (!retirements.isEmpty()) return sent;
        if (ready) {
            for (int i = 0, count = presentationOrder.size(); i < count && sent < packetBudget; i++) {
                Presented body = presentationOrder.removeFirst();
                if (body.retired) continue;
                presentationOrder.addLast(body);
                RegionActor.Publication now = body.actor.publication;
                if (now.appearance() != body.appearance || rigReplaced(body, now)) { retire(body); continue; }
                if (body.spawnFinished && !body.moving && body.pose != now.pose() && moveDue(body, now, at)) {
                    if (!admit(PresentationPressure.Tier.AUTHORITATIVE)) return sent;
                    move(body, now); sent++; if (!host.current(this)) return sent;
                }
                if (body.spawnFinished && !body.equipping && sent < packetBudget && body.equipment != now.equipmentRevision()) {
                    if (!admit(PresentationPressure.Tier.AUTHORITATIVE)) return sent;
                    equip(body, now); sent++; if (!host.current(this)) return sent;
                }
                if (body.spawnFinished && body.bound && sent < packetBudget && body.attackSwings != now.attackSwings()) {
                    if (!admit(PresentationPressure.Tier.AUTHORITATIVE)) return sent;
                    attackSwing(body, now.attackSwings()); sent++; if (!host.current(this)) return sent;
                }
                if (body.spawnFinished && sent < packetBudget && (body.hurts != now.hurts() || body.deaths != now.deaths())) {
                    if (!admit(PresentationPressure.Tier.AUTHORITATIVE)) return sent;
                    feedback(body, now); sent++; if (!host.current(this)) return sent;
                }
                if (body.spawnFinished && !body.attributing && sent < packetBudget && body.attributes != now.attributeRevision()) {
                    if (!admit(PresentationPressure.Tier.AUTHORITATIVE)) return sent;
                    attribute(body, now); sent++; if (!host.current(this)) return sent;
                }
            }
        }
        if (ready && retirements.isEmpty() && sent < packetBudget) { sent += rosters(packetBudget - sent); if (!host.current(this)) return sent; }
        if (ready && sent < packetBudget)
            sent += preview.update(player, host.packets, at, range, sentChunk, host::previewSpec,
                    (Runnable completion) -> enqueue(() -> { if (host.current(this)) completion.run(); }), nativeIds, packetBudget - sent);
        // A hotloaded maximumVisible: bodies already shown stay; new spawns wait until under it.
        int maximumVisible = host.settings().maximumVisible();
        NearestSelection.Area area = new NearestSelection.Area(host.index, at, range, sentChunk);
        NearestSelection.View<Live> npcs = npcs(at, range);
        if (ready && retirements.isEmpty() && nearest.due(updates, at, visible.size(), maximumVisible)) rank(area, npcs);
        if (!ready || !retirements.isEmpty() || sent >= packetBudget || pendingSpawns >= host.settings().pendingSpawnsPerViewer() || visible.size() >= maximumVisible) return sent;
        int capacity = Math.min(Math.min(8, packetBudget - sent), Math.min(maximumVisible - visible.size(), host.settings().pendingSpawnsPerViewer() - pendingSpawns));
        return sent + nearest.fill(area, npcs, capacity, maximumVisible);
    }
    /** An NPC's actor with the publication read once for this update. */
    private record Live(RegionActor actor, RegionActor.Publication now) {}
    /** This viewer's NPCs as {@link NearestSelection} ranks and spawns them. */
    private NearestSelection.View<Live> npcs(WorldPosition at, double range) {
        return new NearestSelection.View<>() {
            @Override public Live npc(UUID npc) {
                RegionActor actor = host.byUuid.get(npc);
                RegionActor.Publication now = actor == null ? null : actor.publication;
                return now == null ? null : new Live(actor, now);
            }
            @Override public boolean eligible(Live npc, Predicate<ChunkPosition> chunks) { return RegionViewer.this.eligible(npc.now(), at, range, chunks); }
            @Override public WorldPosition position(Live npc) { return npc.now().snapshot().position(); }
            @Override public int ids(Live npc) { return npc.now().ids(); }
            @Override public boolean showing(UUID npc) { return visible.containsKey(npc); }
            @Override public int shownIds(UUID npc) { return visible.get(npc).ids; }
            @Override public int shownCount() { return visible.size(); }
            @Override public boolean retiring(UUID npc) { return retiring.containsKey(npc); }
            @Override public boolean fits(int ids) { return nativeIds + preview.reservedIds() + ids <= BodyRules.MAX_BODIES_PER_VIEWER; }
            @Override public boolean admit() { return RegionViewer.this.admit(PresentationPressure.Tier.AUTHORITATIVE); }
            @Override public void spawn(Live npc) { RegionViewer.this.spawn(npc.actor(), npc.now()); }
            @Override public boolean current() { return host.current(RegionViewer.this); }
        };
    }
    /** Ranks every eligible NPC in range for this viewer (see {@link NearestSelection}): those that lose their place leave. */
    private void rank(NearestSelection.Area area, NearestSelection.View<Live> npcs) {
        for (UUID leaving : nearest.rank(updates, area, npcs, host.settings().maximumVisible(), BodyRules.MAX_BODIES_PER_VIEWER - preview.reservedIds())) {
            Presented body = visible.get(leaving);
            if (body != null) retire(body);
        }
    }
    /**
     * Within {@code range} over x and z, at any height, in a chunk the player has, as the entity tracker shows a real
     * entity. A live NPC a preview stands in for stays hidden from this viewer only, as does one whose viewers filter
     * hides it from them; a filter's own range is measured in a straight line.
     */
    private boolean eligible(RegionActor.Publication now, WorldPosition at, double range, Predicate<ChunkPosition> sentChunk) {
        if (!now.live() || host.previews.hides(id, now.spec().definition().id(), now.spec().definition().uuid()) || !now.snapshot().position().world().equals(at.world())) return false;
        Vec3 point = now.snapshot().position().point();
        return point.horizontalDistance(at.point()) <= range && sentChunk.test(now.snapshot().position().chunk())
                && !now.spec().viewers().hides(id, point.distance(at.point()), player::hasPermission, (String node) -> BukkitRuntimeHost.setAndHeld(player, node));
    }
    private boolean eligibleNow(RegionActor actor) {
        if (!host.current(this) || !player.isOnline() || player.isDead()) return false;
        WorldPosition at = position(player.getLocation());
        return eligible(actor.publication, at, host.settings().viewRange(host.regions.viewDistance(player)),
                chunk -> chunk.world().equals(at.world()) && host.regions.sent(player, chunk.x(), chunk.z()));
    }
    private void spawn(RegionActor actor, RegionActor.Publication now) {
        try {
            art.arcane.animus.core.presentation.MirrorSettings mirror = now.mirror();
            NpcPresentation.Label label = NpcPresentation.label(now.spec(), shownName(now), now.bubble(), now.attributes(), host.runtime.placeholders(), id);
            // A mirrored skin shows only on a player body; a viewer without a readable skin sees the NPC's own.
            art.arcane.animus.core.presentation.BodySkin skin = mirror != null && mirror.skin() && now.type().equals(art.arcane.animus.core.presentation.BodyRules.PLAYER)
                    ? art.arcane.animus.bukkit.recording.RecorderLook.skin(player).orElse(now.skin()) : now.skin();
            NativePacketAdapter.Body body = (NativePacketAdapter.Body) NpcPresentation.body(host.packets, label, skin);
            Presented presented = new Presented(actor, body, now);
            presented.labels = label.rows(); presented.labelledAt = ticks; presented.bubbleRevision = now.bubbleRevision();
            presented.placeholdered = host.runtime.placeholders().active() && NpcPresentation.placeholdered(now.spec(), shownName(now));
            visible.put(actor.uuid, presented); presentationOrder.addLast(presented); cosmeticOrder.addLast(presented);
            nativeIds += presented.ids; pendingSpawns++; shown.incrementAndGet();
            handOver(() -> host.packets.spawn(player, body, pose(now))).whenComplete((nothing, failure) -> enqueue(() -> {
                if (!host.current(this)) return;
                presented.spawnFinished = true; pendingSpawns--;
                if (presented.retired) { release(presented); return; }
                if (failure != null) { host.fail(this, "spawn", actor, failure); return; }
                if (!eligibleNow(actor)) { retire(presented); return; }
                try { guard.bind(body.entityId(), actor.publication.snapshot()); presented.bound = true; }
                catch (RuntimeException invalid) { host.fail(this, "spawn", actor, invalid); }
            }));
        } catch (RuntimeException failure) { host.fail(this, "spawn", actor, failure); }
    }
    private void move(Presented body, RegionActor.Publication now) {
        body.moving = true;
        try {
            handOver(() -> host.packets.move(player, body.body, pose(now))).whenComplete((nothing, failure) -> enqueue(() -> {
                if (!host.current(this) || body.retired || visible.get(body.actor.uuid) != body) return;
                body.moving = false;
                if (failure != null) { host.fail(this, "move", body.actor, failure); return; }
                if (!eligibleNow(body.actor)) { retire(body); return; }
                body.pose = now.pose();
                if (body.bound) guard.updateSnapshot(body.body.entityId(), body.actor.publication.snapshot());
            }));
        } catch (RuntimeException failure) { host.fail(this, "move", body.actor, failure); }
    }
    /** Authoritative: a runtime attribute change on a visible body. */
    private void attribute(Presented body, RegionActor.Publication now) {
        body.attributing = true;
        try {
            handOver(() -> host.packets.attributes(player, body.body, now.attributes())).whenComplete((nothing, failure) -> enqueue(() -> {
                if (!host.current(this) || body.retired || visible.get(body.actor.uuid) != body) return;
                body.attributing = false;
                if (failure != null) { host.fail(this, "attributes", body.actor, failure); return; }
                body.attributes = now.attributeRevision();
            }));
        } catch (RuntimeException failure) { host.fail(this, "attributes", body.actor, failure); }
    }
    /** Cosmetic: a failed send is recorded and not retried, and never costs the viewer their session. */
    private void equip(Presented body, RegionActor.Publication now) {
        body.equipping = true;
        try {
            Map<art.arcane.animus.core.npc.EquipmentSlot, ItemStack> worn = mirrorsEquipment(now) ? BukkitMirror.equipment(player) : now.equipment();
            handOver(() -> host.packets.equipment(player, body.body, worn)).whenComplete((nothing, failure) -> enqueue(() -> {
                body.equipping = false; body.equipment = now.equipmentRevision();
                if (failure != null && host.current(this) && !body.retired) host.cosmeticFailed(this, "equipment", body.actor, failure);
            }));
        } catch (RuntimeException failure) { body.equipping = false; body.equipment = now.equipmentRevision(); host.cosmeticFailed(this, "equipment", body.actor, failure); }
    }
    /** Cosmetic: a recording playback's pose and motion flags, sent as metadata. False when the outbox has no room for cosmetic work. */
    private boolean look(Presented body, RegionActor.Publication now) {
        BodyLook shown = now.look();
        if (shown == null || !host.packets.presentationAvailable()) { body.look = now.lookRevision(); return true; }
        if (!admit(PresentationPressure.Tier.COSMETIC)) return false;
        body.looking = true;
        try {
            handOver(() -> host.packets.look(player, body.body, shown)).whenComplete((nothing, failure) -> enqueue(() -> {
                body.looking = false; body.look = now.lookRevision();
                if (failure != null && host.current(this) && !body.retired) host.cosmeticFailed(this, "look", body.actor, failure);
            }));
        } catch (RuntimeException failure) { body.looking = false; body.look = now.lookRevision(); host.cosmeticFailed(this, "look", body.actor, failure); }
        return true;
    }
    /** Cosmetic: the latest gesture the owner published; a failed send is not retried. */
    private boolean gesture(Presented body, long gestures, int gesture) {
        if (!admit(PresentationPressure.Tier.COSMETIC)) return false;
        body.gestures = gestures;
        try {
            handOver(() -> gesture == art.arcane.animus.core.npc.NpcAnimation.HURT_FLASH ? host.packets.hurt(player, body.body) : host.packets.gesture(player, body.body, gesture))
                    .whenComplete((nothing, failure) -> {
                        if (failure != null) enqueue(() -> { if (host.current(this) && !body.retired) host.cosmeticFailed(this, "gesture", body.actor, failure); });
                    });
        } catch (RuntimeException failure) { host.cosmeticFailed(this, "gesture", body.actor, failure); }
        return true;
    }
    /** Cosmetic: one arm swing for any number the owner published since the last; a failed send is not retried. */
    private boolean swing(Presented body, long swings) {
        if (!admit(PresentationPressure.Tier.COSMETIC)) return false;
        body.swings = swings;
        try {
            handOver(() -> host.packets.swing(player, body.body)).whenComplete((nothing, failure) -> {
                if (failure != null) enqueue(() -> { if (host.current(this) && !body.retired) host.cosmeticFailed(this, "swing", body.actor, failure); });
            });
        } catch (RuntimeException failure) { host.cosmeticFailed(this, "swing", body.actor, failure); }
        return true;
    }
    /**
     * One attack animation for every attack the owner published since the last, admitted like a move: an attack is
     * feedback for a hit the viewer may feel, so it neither waits for cosmetic budget nor goes stale. A failed send is not retried.
     */
    private void attackSwing(Presented body, long attackSwings) {
        body.attackSwings = attackSwings;
        try {
            handOver(() -> host.packets.attack(player, body.body)).whenComplete((nothing, failure) -> {
                if (failure != null) enqueue(() -> { if (host.current(this) && !body.retired) host.cosmeticFailed(this, "attack swing", body.actor, failure); });
            });
        } catch (RuntimeException failure) { host.cosmeticFailed(this, "attack swing", body.actor, failure); }
    }
    /**
     * The hurt flash and the body's own hurt sound, or its death fall and death sound, once for every change the owner
     * published since the last; several hits between updates show as one. Admitted like an attack swing.
     */
    private void feedback(Presented body, RegionActor.Publication now) {
        boolean death = body.deaths != now.deaths();
        body.hurts = now.hurts(); body.deaths = now.deaths();
        String label = death ? "death" : "hurt";
        try {
            handOver(() -> death ? host.packets.die(player, body.body) : host.packets.hurt(player, body.body)).whenComplete((nothing, failure) -> {
                if (failure != null) enqueue(() -> { if (host.current(this) && !body.retired) host.cosmeticFailed(this, label, body.actor, failure); });
            });
        } catch (RuntimeException failure) { host.cosmeticFailed(this, label, body.actor, failure); }
    }
    /** Cosmetic: the dragon's wing phase from its owner's publication. A failed send is tried again on a later update. */
    private boolean phase(Presented body, int phase) {
        if (!admit(PresentationPressure.Tier.COSMETIC)) return false;
        body.dragonPhase = phase;
        try {
            handOver(() -> host.packets.dragonPhase(player, body.body, phase)).whenComplete((nothing, failure) -> {
                if (failure != null) enqueue(() -> { if (host.current(this) && !body.retired && !host.cosmeticFailed(this, "dragon phase", body.actor, failure)) body.dragonPhase = -1; });
            });
        } catch (RuntimeException failure) { if (!host.cosmeticFailed(this, "dragon phase", body.actor, failure)) body.dragonPhase = -1; }
        return true;
    }
    /** The body shows bones of a rig the NPC no longer has: it is respawned, which is authoritative work. */
    private static boolean rigReplaced(Presented body, RegionActor.Publication now) {
        return body.rigIdentity != 0 && (now.rig() == null || now.rig().identity() != body.rigIdentity);
    }
    /**
     * Cosmetic work for this viewer after its authoritative work: playback poses, arm swings, dragon wing phases and rig
     * bones, taking turns so the budget reaches every body over a few ticks. Each sends the latest published state, so
     * work that waited is coalesced, not queued. Returns packet budget used.
     */
    private int presentCosmetics(int packetBudget) {
        if (!ready || !retirements.isEmpty()) return 0;
        int sent = 0;
        int[] rigBudget = {host.rigs().updatesPerTick()};
        int refresh = host.runtime.placeholders().refreshTicks();
        for (int i = 0, count = cosmeticOrder.size(); i < count && (sent < packetBudget || rigBudget[0] > 0); i++) {
            Presented body = cosmeticOrder.removeFirst();
            if (body.retired) continue;
            cosmeticOrder.addLast(body);
            RegionActor.Publication now = body.actor.publication;
            if (body.spawnFinished && !body.looking && sent < packetBudget && body.look != now.lookRevision()) {
                if (!look(body, now)) return sent;
                sent++; if (!host.current(this)) return sent;
            }
            if (body.spawnFinished && sent < packetBudget && body.dragonPhase != now.dragonPhase() && now.type().equals(DragonBody.TYPE)) {
                if (!phase(body, now.dragonPhase())) return sent;
                sent++; if (!host.current(this)) return sent;
            }
            if (body.spawnFinished && body.bound && sent < packetBudget && body.gestures != now.gestures()) {
                if (!gesture(body, now.gestures(), now.gesture())) return sent;
                sent++; if (!host.current(this)) return sent;
            }
            if (body.spawnFinished && sent < packetBudget && body.swings != now.swings()) {
                if (!swing(body, now.swings())) return sent;
                sent++; if (!host.current(this)) return sent;
            }
            if (body.spawnFinished && sent < packetBudget && (body.bubbleRevision != now.bubbleRevision() || body.placeholdered && refresh > 0 && ticks - body.labelledAt >= refresh)) {
                if (!relabel(body, now)) return sent;
                sent++; if (!host.current(this)) return sent;
                if (body.retired) continue;
            }
            if (now.rig() != null || body.rigIdentity != 0) sent += presentRig(body, now, packetBudget - sent, rigBudget);
            if (!host.current(this)) return sent;
        }
        return sent;
    }
    /**
     * Cosmetic, when the speech bubble changes and every {@code [placeholders] refreshTicks}: the body's text filled again for
     * this player. Changed text goes out in place; a body whose rows changed shape, or whose relabel failed, respawns.
     */
    private boolean relabel(Presented body, RegionActor.Publication now) {
        body.labelledAt = ticks;
        List<String> rows = NpcPresentation.label(now.spec(), shownName(now), now.bubble(), now.attributes(), host.runtime.placeholders(), id).rows();
        if (rows.equals(body.labels)) { body.bubbleRevision = now.bubbleRevision(); return true; }
        if (rows.size() != body.labels.size()) { retire(body); return true; }
        if (!admit(PresentationPressure.Tier.COSMETIC)) return false;
        body.labels = rows; body.bubbleRevision = now.bubbleRevision();
        try {
            handOver(() -> host.packets.relabel(player, body.body, rows)).whenComplete((nothing, failure) -> {
                if (failure != null) enqueue(() -> { if (host.current(this) && !body.retired) retire(body); });
            });
        } catch (RuntimeException failure) { retire(body); }
        return true;
    }
    /** A body farther than half the view distance moves on fewer turns while a budget is short, always to its latest pose. */
    private boolean moveDue(Presented body, RegionActor.Publication now, WorldPosition at) {
        return now.snapshot().position().point().distance(at.point()) <= host.settings().viewDistance() / 2
                || host.budget.distantMove(updates, body.actor.uuid.hashCode());
    }
    /** Reserves a place in this viewer's outbox; a full queue counts as a short budget, so cosmetic work yields while it drains. */
    private boolean admit(PresentationPressure.Tier tier) {
        if (outbox.admit(tier, host.settings().queuePerViewer())) return true;
        if (tier != PresentationPressure.Tier.COSMETIC) host.budget.shortOfPackets();
        return false;
    }
    /** Hands one admitted operation to the transport; a send that throws first gives its place back. */
    private CompletionStage<Void> handOver(Supplier<CompletionStage<Void>> send) {
        CompletionStage<Void> sent;
        try { sent = send.get(); }
        catch (RuntimeException failure) { outbox.abandon(); throw failure; }
        return outbox.track(sent);
    }
    /** Shows the body's bones once it is spawned, then sends changed bone transforms within this viewer's rig budget. */
    private int presentRig(Presented body, RegionActor.Publication now, int packetBudget, int[] rigBudget) {
        NpcRig.Snapshot<ItemStack> shown = now.rig();
        if (rigReplaced(body, now) || shown == null || shown.frame() == null || !body.spawnFinished || body.retired || body.rigFailed) return 0;
        RigFrame frame = shown.frame();
        if (body.bones == null) {
            if (packetBudget <= 0 || bones + shown.displays().size() > host.rigs().maximumBones() || !admit(PresentationPressure.Tier.COSMETIC)) return 0;
            try { body.bones = host.packets.createBones(body.body, shown.displays()); }
            catch (RuntimeException invalid) { outbox.abandon(); body.rigFailed = true; host.cosmeticFailed(this, "rig bones", body.actor, invalid); return 0; }
            body.rigIdentity = shown.identity(); body.socketRevision = shown.socketRevision(); body.view = new RigView(body.bones.count()); bones += body.bones.count();
            try {
                handOver(() -> host.packets.showBones(player, body.body, body.bones, pose(now), List.of(frame.targets()), shown.hideBody())).whenComplete((nothing, failure) -> enqueue(() -> {
                    if (failure != null) { if (host.current(this) && !body.retired && !host.cosmeticFailed(this, "show bones", body.actor, failure)) body.rigFailed = true; return; }
                    body.view.shown(frame); body.bonesShown = true;
                }));
            } catch (RuntimeException failure) { if (!host.cosmeticFailed(this, "show bones", body.actor, failure)) body.rigFailed = true; }
            return 1;
        }
        if (!body.bonesShown || rigBudget[0] <= 0) return 0;
        if (body.socketRevision != shown.socketRevision()) {
            int[] sockets = shown.socketIndices();
            body.socketRevision = shown.socketRevision();
            rigBudget[0] -= sockets.length;
            try {
                handOver(() -> host.packets.restyleBones(player, body.bones, sockets, shown.socketDisplays())).whenComplete((nothing, failure) -> {
                    if (failure != null) enqueue(() -> { if (host.current(this) && !body.retired) host.cosmeticFailed(this, "socket items", body.actor, failure); });
                });
            } catch (RuntimeException failure) { host.cosmeticFailed(this, "socket items", body.actor, failure); }
            if (rigBudget[0] <= 0) return 0;
        }
        int[] due = body.view.due(frame, rigBudget[0]);
        if (due.length == 0 || !admit(PresentationPressure.Tier.COSMETIC)) return 0;
        long nanos = System.nanoTime();
        DisplayTransform[] targets = new DisplayTransform[due.length];
        int[] durations = new int[due.length];
        for (int i = 0; i < due.length; i++) { targets[i] = frame.target(due[i]); durations[i] = frame.remaining(nanos, due[i]); }
        body.view.sent(frame, due);
        rigBudget[0] -= due.length;
        try {
            handOver(() -> host.packets.moveBones(player, body.bones, due, targets, durations)).whenComplete((nothing, failure) -> {
                if (failure != null) enqueue(() -> { if (host.current(this) && !body.retired) { body.view.unsent(due); host.cosmeticFailed(this, "move bones", body.actor, failure); } });
            });
        } catch (RuntimeException failure) { body.view.unsent(due); host.cosmeticFailed(this, "move bones", body.actor, failure); }
        return 0;
    }
    private void retire(Presented body) {
        if (body.retired) return;
        if (body.bones != null) { bones -= body.bones.count(); body.bones = null; }
        body.retired = true; visible.remove(body.actor.uuid, body); guard.unbind(body.body.entityId());
        presentationOrder.remove(body); cosmeticOrder.remove(body); shown.decrementAndGet();
        retiring.put(body.actor.uuid, body); retirements.addLast(body);
    }
    private void release(Presented body) {
        if (body.spawnFinished && body.despawnFinished && retiring.remove(body.actor.uuid, body)) nativeIds -= body.ids;
    }
    void stop() {
        AutoCloseable running = task;
        if (running != null) try { running.close(); } catch (Exception ignored) { /* Folia already retired the task. */ }
    }
    /** Network and pure state only: callable from a retirement callback without world access. */
    void close() {
        guard.close(); visible.clear(); retiring.clear(); carried.clear(); retirements.clear(); presentationOrder.clear(); cosmeticOrder.clear(); completions.clear(); shown.set(0);
        if (proximity != null) proximity.forget(id);
        AutoCloseable running = task;
        if (running != null) try { running.close(); } catch (Exception ignored) { /* Folia already retired the task. */ }
    }

    /** Player owner only, from the packet adapter's scheduler. */
    void interact(NativePacketAdapter.Interaction input) {
        if (!host.current(this) || !host.regions.owns(player) || player.isDead()) return;
        if (input.action() == NativePacketAdapter.Action.ATTACK && player.getGameMode() == org.bukkit.GameMode.SPECTATOR) return;
        // Preview bodies are inert: no event, trigger, listener, selection, GUI, shop or damage.
        if (preview.owns(input.body().uuid())) return;
        Presented body = visible.get(input.body().uuid());
        if (body == null || body.body != input.body()) { host.rejected.incrementAndGet(); return; }
        ViewerSession.Validation validated = hit(body);
        if (validated == null) return;
        RegionActor actor = body.actor;
        // A click on an NPC that redirects its clicks counts as a click on the target, while this region owns that target and
        // it is shown to this player. An attack still lands on the NPC that was hit: the event, which deals combat damage, names it.
        UUID target = redirect(actor);
        VirtualNpcInteractionEvent.Action action = input.action() == NativePacketAdapter.Action.ATTACK ? VirtualNpcInteractionEvent.Action.ATTACK : VirtualNpcInteractionEvent.Action.INTERACT;
        RegionActor named = action == VirtualNpcInteractionEvent.Action.ATTACK ? actor : host.byUuid.get(target);
        VirtualNpcInteractionEvent event = new VirtualNpcInteractionEvent(player, action == VirtualNpcInteractionEvent.Action.ATTACK ? actor.uuid : target,
                named == null ? "" : named.id, action, validated.distance(), false);
        host.plugin.getServer().getPluginManager().callEvent(event);
        // Listeners run on this region and may teleport, clear or hand the NPC elsewhere: authority is read again. A combat
        // listener's hurt and knockback leave it the same click, so only a move to another world voids it.
        VirtualNpcState.Snapshot now = actor.state.snapshot();
        if (event.isCancelled() || !host.current(this) || player.isDead() || visible.get(actor.uuid) != body || !eligibleNow(actor)
                || !actor.owner.owned() || !now.active() || !now.position().world().equals(validated.npc().position().world()) || !actor.presentable()) return;
        host.accepted.incrementAndGet();
        if (action == VirtualNpcInteractionEvent.Action.INTERACT) actor.clicked();
        TriggerDispatcher dispatcher = host.triggers;
        // An attack packet carries no sneaking flag, so a left click reads the player's own state.
        boolean attack = action == VirtualNpcInteractionEvent.Action.ATTACK;
        boolean consumed = dispatcher != null && dispatcher.click(new TriggerEvent.Interaction(target, id,
                attack ? TriggerEvent.Action.ATTACK : TriggerEvent.Action.INTERACT, attack ? player.isSneaking() : input.secondaryAction(), TriggerEvent.Interaction.hand(input.hand())));
        NpcRuntime.InteractionObserver observer = host.observer;
        if (observer != null) observer.accepted(target, id, action == VirtualNpcInteractionEvent.Action.ATTACK, validated.distance(), false);
        // A behavior that consumes the click owns it: modules, riding and selection never see it.
        if (consumed) return;
        NpcRuntime.InteractionListener<Player> listener = host.interactions;
        if (listener != null && listener.interacted(player, target, action == VirtualNpcInteractionEvent.Action.ATTACK, input.secondaryAction())) return;
        // Only the wand selects, through the listener above; a plain click is play.
        boolean ownClick = target.equals(actor.uuid) && action == VirtualNpcInteractionEvent.Action.INTERACT && "MAIN_HAND".equals(input.hand());
        if (ownClick && actor.publication.ride() && !input.secondaryAction()) {
            String refusal = actor.requestRide(player);
            if (refusal != null) BukkitChat.send(player, RichText.colorize(Palette.error("Cannot ride " + actor.spec.name() + ": " + refusal)));
            else attach(body, actor);
            return;
        }
        // A seat takes only its own click, after every behavior, shop, GUI, quest and ride had theirs.
        if (ownClick && actor.seatAsked(input.secondaryAction())) {
            String refusal = actor.requestSeat(player, true);
            if (refusal == null) attachSeat(body, actor);
            else if (!refusal.isEmpty()) BukkitChat.send(player, RichText.colorize(Palette.error("Cannot sit on " + actor.spec.name() + ": " + refusal)));
        }
    }

    /** The NPC that receives clicks on {@code actor}: its redirect target when this region owns it, it is shown and not hidden from this player, otherwise itself. */
    private UUID redirect(RegionActor actor) {
        java.util.Optional<UUID> target = actor.spec.definition().clickRedirect();
        if (target.isEmpty()) return actor.uuid;
        RegionActor other = host.byUuid.get(target.get());
        return other != null && other.owner.owned() && other.presentable() && !host.hiddenFrom(id, other.id, other.uuid) ? target.get() : actor.uuid;
    }

    /**
     * Player owner only: the drop or swap-hands key, aimed along the server ray at an NPC this region also owns, validated
     * as a click is. Only triggers see it. True when a behavior consumes it and the vanilla action must not happen.
     */
    boolean pressed(TriggerEvent.Action key) {
        TriggerDispatcher dispatcher = host.triggers;
        if (dispatcher == null || !host.current(this) || !host.regions.owns(player) || player.isDead()) return false;
        Location eye = player.getEyeLocation(); Vector direction = eye.getDirection();
        ViewerSession.HitShape inert = (VirtualNpcState.Snapshot npc, Vec3 origin, Vec3 ray, double reach) -> java.util.OptionalDouble.empty();
        java.util.OptionalInt aimed = guard.aim(position(eye), new Vec3(direction.getX(), direction.getY(), direction.getZ()), (VirtualNpcState.Snapshot npc) -> {
            Presented seen = visible.get(npc.npcId());
            return seen == null || preview.owns(npc.npcId()) ? inert : shape(seen.actor);
        });
        if (aimed.isEmpty()) return false;
        Presented body = null;
        for (Presented seen : visible.values()) if (seen.body.entityId() == aimed.getAsInt()) { body = seen; break; }
        if (body == null || hit(body) == null) return false;
        host.accepted.incrementAndGet();
        return dispatcher.click(new TriggerEvent.Interaction(body.actor.uuid, id, key, player.isSneaking(), TriggerEvent.Hand.MAIN_HAND));
    }
    /** Validates the player's current server ray against a presented body; null after counting the rejection. */
    private ViewerSession.Validation hit(Presented body) {
        if (!body.bound || body.retired || !eligibleNow(body.actor)) { host.rejected.incrementAndGet(); return null; }
        RegionActor actor = body.actor;
        // The NPC's mutable state may be read only by its owner: the player's region must hold the NPC as well.
        if (!actor.owner.owned()) { host.rejected.incrementAndGet(); return null; }
        if (!actor.presentable()) { host.rejected.incrementAndGet(); retire(body); return null; }
        guard.updateSnapshot(body.body.entityId(), actor.state.snapshot());
        Location eye = player.getEyeLocation(); Vector direction = eye.getDirection();
        World viewerWorld = player.getWorld();
        ViewerSession.Validation validated = guard.validate(new ViewerSession.Request(id, guard.sessionId(), body.body.entityId(),
                position(eye), new Vec3(direction.getX(), direction.getY(), direction.getZ()), System.nanoTime()), (from, to, distance) -> {
            int minX = ((int) Math.floor(Math.min(eye.getX(), to.x()))) >> 4, maxX = ((int) Math.floor(Math.max(eye.getX(), to.x()))) >> 4;
            int minZ = ((int) Math.floor(Math.min(eye.getZ(), to.z()))) >> 4, maxZ = ((int) Math.floor(Math.max(eye.getZ(), to.z()))) >> 4;
            if (!host.regions.owns(viewerWorld, minX, minZ, maxX, maxZ)) return false;
            for (int x = minX; x <= maxX; x++) for (int z = minZ; z <= maxZ; z++) if (!viewerWorld.isChunkLoaded(x, z)) return false;
            return distance <= 0.000001 || viewerWorld.rayTraceBlocks(eye, direction, Math.max(0, distance - 0.0001), FluidCollisionMode.NEVER, true) == null;
        }, shape(actor));
        if (!validated.accepted()) { host.rejected.incrementAndGet(); return null; }
        return validated;
    }
    private static ViewerSession.HitShape shape(RegionActor actor) {
        return actor.spec.type().equals(DragonBody.TYPE) ? DragonBody.hitShape(actor.yaw) : ViewerSession.HitShape.BOUNDS;
    }

    /** Player owner only: the NPC {@code /animus select} without an id means, among the bodies this player sees. */
    Optional<String> pick() {
        List<SelectionPick.Candidate> candidates = new ArrayList<>();
        for (Presented body : visible.values())
            if (body.spawnFinished && !body.retired && !preview.owns(body.actor.uuid))
                candidates.add(new SelectionPick.Candidate(body.actor.id, body.actor.publication.snapshot(), shape(body.actor)));
        Location eye = player.getEyeLocation(); Vector direction = eye.getDirection();
        return SelectionPick.choose(position(eye).world(), position(eye).point(), new Vec3(direction.getX(), direction.getY(), direction.getZ()),
                position(player.getLocation()).point(), candidates);
    }
    /** Player owner only: the NPC glows for this player for {@code length} viewer ticks; false when this player does not see it. */
    boolean highlight(String npc, int length) {
        Presented body = null;
        for (Presented seen : visible.values()) if (seen.actor.id.equals(npc)) { body = seen; break; }
        if (body == null || !body.spawnFinished || body.retired || !host.packets.presentationAvailable()) return false;
        if (glowing != null && glowing != body && !unglow()) return false;
        if (!send(body, base(body).glowing())) return false;
        glowing = body;
        glowEnds = ticks + length;
        return true;
    }
    /** Shows the glowing body's own look again; false while the outbox has no room, so the next tick tries again. */
    private boolean unglow() {
        Presented body = glowing;
        return body.retired || visible.get(body.actor.uuid) != body || send(body, base(body));
    }
    private static BodyLook base(Presented body) {
        RegionActor.Publication now = body.actor.publication;
        return now.look() != null ? now.look() : BodyLook.of(now.spec().definition().uuid(), now.spec().type(), now.name(), now.spec().appearance().withAttributes(now.attributes()));
    }
    /** Cosmetic: one look sent to this player; a failed send is recorded and not retried. */
    private boolean send(Presented body, BodyLook look) {
        if (!admit(PresentationPressure.Tier.COSMETIC)) return false;
        try {
            handOver(() -> host.packets.look(player, body.body, look)).whenComplete((nothing, failure) -> {
                if (failure != null) enqueue(() -> { if (host.current(this) && !body.retired) host.cosmeticFailed(this, "glow", body.actor, failure); });
            });
        } catch (RuntimeException failure) { host.cosmeticFailed(this, "glow", body.actor, failure); }
        return true;
    }

    /** Player owner only: this viewer presents the NPC now. */
    boolean presents(UUID npc) {
        Presented body = visible.get(npc);
        return body != null && body.spawnFinished && !body.retired;
    }
    /** Player owner only: a plugin seats this player on an NPC this viewer shows; null once seated, otherwise why not. */
    String seat(UUID npc) {
        Presented body = visible.get(npc);
        if (body == null || !body.spawnFinished || body.retired) return "the NPC is not shown to the player";
        RegionActor actor = body.actor;
        if (!actor.owner.owned()) return "the NPC is in another region than the player";
        String refusal = actor.requestSeat(player, false);
        if (refusal == null) { attachSeat(body, actor); return null; }
        return refusal.isEmpty() ? "the player already sits there" : refusal;
    }
    /**
     * The rider's own attach goes out at once and authoritatively; the ride starts on the NPC's owner when the client has it.
     * The callback carries the ride's epoch, so it never starts a later ride.
     */
    private void attach(Presented body, RegionActor actor) {
        RegionRides.Lease<RegionActor> lease = host.rides.ofRider(id);
        if (lease == null || lease.actor() != actor) return;
        UUID generation = lease.generation();
        java.util.function.BiConsumer<Boolean, String> settle = (Boolean succeeded, String failure) -> actor.owner.submit(new OwnerMailbox.Work() {
            @Override public void run() { actor.rideAttached(generation, succeeded, failure); }
            @Override public void refuse(String reason) { host.rides.release(lease); }
        });
        List<NativePacketAdapter.Body> passengers = passengers(actor.publication);
        body.sentRoster = roster(passengers, player);
        try {
            host.packets.passengers(player, body.body, passengers, player, true).whenComplete((nothing, failure) -> enqueue(() ->
                    settle.accept(failure == null, failure == null ? "" : art.arcane.animus.core.runtime.PersistedNpcService.concise(failure))));
        } catch (RuntimeException failure) { settle.accept(false, art.arcane.animus.core.runtime.PersistedNpcService.concise(failure)); }
    }
    /**
     * The seated player's own attach goes out at once and authoritatively: on the NPC itself for the lowest seat, on the
     * player below for the others. The seat starts on the NPC's owner when the client has it; the callback carries the
     * seat's generation, so it never starts a later seat. On the click's thread, which owns the NPC and its seats.
     */
    private void attachSeat(Presented body, RegionActor actor) {
        RegionSeats.Lease<RegionActor> lease = host.seats.of(id);
        UUID generation = actor.seatGeneration(player);
        if (lease == null || lease.actor() != actor || generation == null) return;
        java.util.function.Consumer<Boolean> settle = (Boolean succeeded) -> actor.owner.submit(new OwnerMailbox.Work() {
            @Override public void run() { actor.seatAttached(generation, succeeded); }
            @Override public void refuse(String reason) { host.seats.release(lease); }
        });
        Player below = actor.seatBelow(player);
        try {
            CompletionStage<Void> shown;
            if (below == null) {
                List<NativePacketAdapter.Body> passengers = passengers(actor.publication);
                body.sentRoster = roster(passengers, player);
                shown = host.packets.passengers(player, body.body, passengers, player, true);
            } else {
                List<Integer> own = host.regions.owns(below) ? below.getPassengers().stream().map(org.bukkit.entity.Entity::getEntityId).toList() : List.of();
                Carry carry = new Carry(own);
                carry.riders.add(player.getEntityId());
                carried.put(below.getEntityId(), carry);
                shown = host.packets.carry(player, below.getEntityId(), own, List.of(), carry.riders);
            }
            shown.whenComplete((nothing, failure) -> enqueue(() -> settle.accept(failure == null)));
        } catch (RuntimeException failure) { settle.accept(false); }
    }
    /**
     * Player owner only, after this player's ride or seat on the NPC ended: the NPC's roster without this player and every
     * carried roster that changed reach this client before any teleport.
     */
    void detach(RegionActor actor) {
        Presented body = visible.get(actor.uuid);
        if (body != null && body.spawnFinished && !body.retired) {
            RegionActor.Publication now = actor.publication;
            Player occupant = now.rider() == player ? null : now.rider();
            List<NativePacketAdapter.Body> passengers = passengers(now);
            body.sentRoster = roster(passengers, occupant);
            try {
                host.packets.passengers(player, body.body, passengers, occupant, true).whenComplete((nothing, failure) -> {
                    if (failure != null) enqueue(() -> { if (host.current(this) && !body.retired) { body.sentRoster = null; host.cosmeticFailed(this, "passengers", body.actor, failure); } });
                });
            } catch (RuntimeException failure) { body.sentRoster = null; host.cosmeticFailed(this, "passengers", body.actor, failure); }
        }
        carries(Integer.MAX_VALUE, true);
    }
    /** What one real entity carries for this player, after the server's own passengers on it: NPC bodies, then players. */
    private static final class Carry {
        final List<Integer> own; final List<NativePacketAdapter.Body> bodies = new ArrayList<>(); final List<Integer> riders = new ArrayList<>();
        Carry(List<Integer> own) { this.own = own; }
        List<Integer> ids() {
            List<Integer> ids = new ArrayList<>(bodies.size() + riders.size());
            for (NativePacketAdapter.Body body : bodies) ids.add(body.entityId());
            ids.addAll(riders);
            return ids;
        }
    }
    /** The real entities that carry something for this player now, by native ID, from the publications of the NPCs it sees. */
    private Map<Integer, Carry> wantedCarries() {
        Map<Integer, Carry> wanted = new HashMap<>();
        for (Presented body : visible.values()) {
            if (!body.spawnFinished || body.retired) continue;
            RegionActor.Publication now = body.actor.publication;
            RegionActor.RealSeat vehicle = now.vehicle();
            if (vehicle != null) wanted.computeIfAbsent(vehicle.entityId(), (Integer ignored) -> new Carry(vehicle.own())).bodies.add(body.body);
            List<RegionActor.Sitter> sitters = now.sitters();
            for (int level = 1; level < sitters.size(); level++) {
                RegionActor.Sitter below = sitters.get(level - 1);
                wanted.computeIfAbsent(below.entityId(), (Integer ignored) -> new Carry(below.own())).riders.add(sitters.get(level).entityId());
            }
        }
        return wanted;
    }
    /** Sends the carried rosters that changed for this player, releases first; {@code all} ignores the budget, as a detach must. */
    private int carries(int packetBudget, boolean all) {
        if (carried.isEmpty() && host.realVehicles.isEmpty() && host.seats.size() < 2) return 0;
        if (!host.packets.carryAvailable()) return 0;
        Map<Integer, Carry> wanted = wantedCarries();
        int sent = 0;
        for (Map.Entry<Integer, Carry> shown : List.copyOf(carried.entrySet())) {
            if (wanted.containsKey(shown.getKey())) continue;
            if (!admitCarry(sent, packetBudget, all)) return sent;
            carried.remove(shown.getKey());
            sendCarry(shown.getKey(), new Carry(shown.getValue().own), shown.getValue()); sent++;
        }
        for (Map.Entry<Integer, Carry> want : wanted.entrySet()) {
            Carry before = carried.get(want.getKey());
            if (before != null && before.ids().equals(want.getValue().ids())) continue;
            if (!admitCarry(sent, packetBudget, all)) return sent;
            carried.put(want.getKey(), want.getValue());
            sendCarry(want.getKey(), want.getValue(), before); sent++;
        }
        return sent;
    }
    private boolean admitCarry(int sent, int packetBudget, boolean all) {
        if (all) return admit(PresentationPressure.Tier.DESPAWN);
        return sent < packetBudget && admit(PresentationPressure.Tier.AUTHORITATIVE);
    }
    /** A failed send puts back what this player had, so a later tick sends it again. */
    private void sendCarry(int entity, Carry carry, Carry before) {
        try {
            handOver(() -> host.packets.carry(player, entity, carry.own, carry.bodies, carry.riders)).whenComplete((nothing, failure) -> {
                if (failure != null) enqueue(() -> {
                    if (!host.current(this)) return;
                    if (before == null) carried.remove(entity); else carried.put(entity, before);
                    host.cosmeticFailed(this, "real passengers", null, failure);
                });
            });
        } catch (RuntimeException failure) {
            if (before == null) carried.remove(entity); else carried.put(entity, before);
            host.cosmeticFailed(this, "real passengers", null, failure);
        }
    }
    /** The seated passengers this viewer has spawned, from the vehicle owner's publication. */
    private List<NativePacketAdapter.Body> passengers(RegionActor.Publication vehicle) {
        if (vehicle.passengers().isEmpty()) return List.of();
        List<NativePacketAdapter.Body> bodies = new java.util.ArrayList<>(vehicle.passengers().size());
        for (UUID passenger : vehicle.passengers()) {
            Presented seated = visible.get(passenger);
            if (seated != null && seated.spawnFinished && !seated.retired) bodies.add(seated.body);
        }
        return bodies;
    }
    private static List<Integer> roster(List<NativePacketAdapter.Body> passengers, Player rider) {
        List<Integer> roster = new java.util.ArrayList<>(passengers.size() + 1);
        for (NativePacketAdapter.Body passenger : passengers) roster.add(passenger.entityId());
        if (rider != null) roster.add(rider.getEntityId());
        return List.copyOf(roster);
    }
    /**
     * Client passenger lists replace the whole roster and need every ID known, so they are re-derived from what this
     * viewer has. Vehicles losing a passenger go first: the client refuses a body that still sits on another vehicle.
     * Other clients know a real rider only while vanilla tracks it, so a roster with a real rider repeats every second.
     */
    private int rosters(int packetBudget) {
        int sent = carries(packetBudget, false);
        if (sent >= packetBudget || !host.current(this)) return sent;
        boolean resend = ticks % ROSTER_RESEND_TICKS == 0;
        for (int pass = 0; pass < 2; pass++) {
            for (Presented vehicle : presentationOrder) {
                if (sent >= packetBudget) return sent;
                if (!vehicle.spawnFinished || vehicle.retired) continue;
                RegionActor.Publication now = vehicle.actor.publication;
                Player rider = now.rider();
                // Most bodies carry nobody and never did: nothing to work out.
                if (rider == null && now.passengers().isEmpty() && vehicle.sentRoster != null && vehicle.sentRoster.isEmpty()) continue;
                List<NativePacketAdapter.Body> passengers = passengers(now);
                List<Integer> roster = roster(passengers, rider);
                List<Integer> previous = vehicle.sentRoster == null ? List.of(-1) : vehicle.sentRoster;
                boolean changed = !roster.equals(previous), detaching = !roster.containsAll(previous);
                boolean reveal = resend && rider != null && rider != player;
                if (pass == 0 ? !(changed && detaching) : !(changed || reveal)) continue;
                if (vehicle.sentRoster == null && roster.isEmpty()) { vehicle.sentRoster = roster; continue; }
                if (!admit(PresentationPressure.Tier.AUTHORITATIVE)) return sent;
                vehicle.sentRoster = roster;
                sent++;
                try {
                    handOver(() -> host.packets.passengers(player, vehicle.body, passengers, rider, false)).whenComplete((nothing, failure) -> {
                        if (failure != null) enqueue(() -> { if (host.current(this) && !vehicle.retired) { vehicle.sentRoster = null; host.cosmeticFailed(this, "passengers", vehicle.actor, failure); } });
                    });
                } catch (RuntimeException failure) { vehicle.sentRoster = null; if (host.cosmeticFailed(this, "passengers", vehicle.actor, failure)) return sent; }
                if (!host.current(this)) return sent;
            }
        }
        return sent;
    }

    private static boolean mirrorsEquipment(RegionActor.Publication now) {
        return now.mirror() != null && now.mirror().equipment();
    }
    /** The name this player sees: its own on an NPC that mirrors names, else the NPC's. */
    private String shownName(RegionActor.Publication now) {
        return now.mirror() != null && now.mirror().name() ? player.getName() : now.name();
    }
    /** The body's pose for this viewer, drawn as its resting pose places it; a per-player look-close NPC looks at a viewer in its range. */
    private BodyPose pose(RegionActor.Publication now) {
        art.arcane.animus.core.npc.NpcPose shown = now.look() != null ? now.look().pose() : now.spec().appearance().pose();
        return art.arcane.animus.core.presentation.RestingPlacement.shown(shown, facing(now), now.attributes().scale(), now.seat());
    }
    private BodyPose facing(RegionActor.Publication now) {
        WorldPosition position = now.snapshot().position(); Vec3 point = position.point();
        LookClose look = now.lookClose();
        if (now.lookingAtViewers() && look != null && look.perPlayer()) {
            Hitbox box = now.snapshot().bounds();
            Location location = player.getEyeLocation();
            Vec3 eye = LookClose.eye(point, box.max().y() - box.min().y()), target = new Vec3(location.getX(), location.getY(), location.getZ());
            Optional<LookClose.Facing> facing = target.distance(eye) <= look.range() && look.admits(player::hasPermission) ? LookClose.facing(eye, target) : Optional.empty();
            if (facing.isPresent())
                return new BodyPose(position.world(), point.x(), point.y(), point.z(), look.headOnly() ? now.yaw() : facing.get().yaw(), facing.get().yaw(), facing.get().pitch(), now.onGround());
        }
        return new BodyPose(position.world(), point.x(), point.y(), point.z(), now.yaw(), now.headYaw(), now.pitch(), now.onGround());
    }
    static WorldPosition position(Location location) {
        return new WorldPosition(location.getWorld().getUID().toString(), new Vec3(location.getX(), location.getY(), location.getZ()));
    }

    private static final class Presented {
        final RegionActor actor; final NativePacketAdapter.Body body; final long appearance; final int ids;
        boolean bound, retired, spawnFinished, despawnFinished, moving, equipping, looking, bonesShown, rigFailed, attributing;
        long pose, equipment, rigIdentity, socketRevision, look, swings, gestures, attackSwings, attributes, hurts, deaths;
        int dragonPhase = DragonBody.PHASE_HOVERING;
        /** The passenger roster last sent for this vehicle; null when unknown, so the next update sends it again. */
        List<Integer> sentRoster;
        BodyTransport.Bones bones; RigView view;
        /** The filled text rows this player was sent, and whether the name or a hologram line holds a placeholder that refreshes. */
        List<String> labels; long labelledAt, bubbleRevision; boolean placeholdered;
        Presented(RegionActor actor, NativePacketAdapter.Body body, RegionActor.Publication now) {
            this.actor = actor; this.body = body; appearance = now.appearance(); ids = body.entityIds().length; pose = now.pose();
            equipment = now.equipment().isEmpty() && !mirrorsEquipment(now) ? now.equipmentRevision() : -1;
            // A body spawns with its definition's look; a playback look published before the spawn is sent after it.
            look = now.look() == null ? now.lookRevision() : -1;
            swings = now.swings(); gestures = now.gestures(); attackSwings = now.attackSwings();
            attributes = now.attributeRevision(); hurts = now.hurts(); deaths = now.deaths();
        }
    }
}

package art.arcane.animus.core.combat;

import art.arcane.animus.core.AnimusLog;
import art.arcane.animus.core.config.CombatBudgets;
import art.arcane.animus.core.virtual.Hitbox;
import art.arcane.animus.core.virtual.SpatialNpcIndex;
import art.arcane.animus.core.virtual.Vec3;
import art.arcane.animus.core.virtual.VirtualNpcState;
import art.arcane.animus.core.virtual.WorldPosition;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.OptionalDouble;
import java.util.PriorityQueue;
import java.util.Set;
import java.util.UUID;
import java.util.function.Consumer;
import java.util.function.Supplier;
import java.util.random.RandomGenerator;

/**
 * Autonomous combat for registered NPCs. Single owner thread; all work is capped per tick and idle NPCs
 * sleep. All damage in either direction goes through {@link #hit}, which asks protection first.
 * Every combat NPC registers; at most {@code maximumNpcs} of them fight or scan at once. An NPC with no player near and
 * nothing to fight sleeps and holds no slot, and NPCs waiting for a slot get one in the order they asked.
 * <p>
 * A regionized server runs one engine per NPC on that NPC's owner. Such an engine reaches combatants it does not hold
 * only through its world: their published views ({@link CombatWorld#peer}), hits and alerts delivered to their owners,
 * and fights reported to engines elsewhere; per-tick work is drawn from the region's shared {@link Allowance}.
 * <p>
 * Budgets change live through {@link #reconfigure}. A lowered cap never cuts work short: NPCs holding a slot keep it until
 * they idle or release, newcomers wait while usage is at or above the cap, and helpers in flight live out their lifetime.
 */
public final class CombatEngine implements CombatOperations, AutoCloseable {
    public record Status(UUID npc, CombatState state, Optional<TargetRef> target, boolean disengaged, int ammunition) {}
    /** Per-tick work an engine may do, shared by every engine that ticks in the same region tick. */
    public interface Allowance {
        enum Kind { BRAINS, SCANS, PATHS, ALERTS, HELPER_UPDATES }
        /** Up to {@code wanted} units for this tick. */
        int take(Kind kind, int wanted);
        /** Units taken this tick and not used. */
        void refund(Kind kind, int unused);
        /** A single engine on its own thread: the configured budgets alone bound it. */
        Allowance UNLIMITED = new Allowance() {
            @Override public int take(Kind kind, int wanted) { return wanted; }
            @Override public void refund(Kind kind, int unused) {}
        };
    }

    private record Scheduled(long wake, long order, CombatBrain brain) {}
    private record Fight(TargetRef attacker, TargetRef victim, FightKind kind) {}
    private record Chat(TargetRef player, String folded) {}

    private static final int EVENT_QUEUE = 64;
    private static final int SIGHTS_PER_EVENT = 8;
    /** Registered combat NPCs, sleeping ones included; the same bound as the NPC runtime's active NPCs. */
    public static final int MAXIMUM_REGISTERED = 10_000;
    /** A real potion may carry any amplifier; past this one instant health and damage are already far beyond any NPC's health. */
    private static final int MAXIMUM_AMPLIFIER = 9;
    /** A brain whose turn failed runs again after this many ticks instead of never. */
    private static final long FAILED_TURN_RETRY_TICKS = 20;
    private CombatBudgets budgets;
    private final CombatWorld world;
    private final ProtectionGate protection;
    private final RandomGenerator random;
    private final Consumer<String> diagnostics;
    private final Allowance allowance;
    private final Map<UUID, CombatBrain> brains = new HashMap<>();
    private final Map<String, List<CombatBrain>> squads = new HashMap<>();
    private final Map<TargetRef, List<CombatBrain>> guardians = new HashMap<>();
    private final Set<CombatBrain> watchers = new java.util.LinkedHashSet<>();
    private final PriorityQueue<Scheduled> schedule = new PriorityQueue<>(
            Comparator.comparingLong(Scheduled::wake).thenComparingLong(Scheduled::order));
    private final HelperLedger helpers;
    private final Hazards hazards;
    private final PotionClouds potions;
    private CombatStatistics.Sink statistics = CombatStatistics.Sink.NONE;
    private final ArrayDeque<Fight> fights = new ArrayDeque<>();
    private final ArrayDeque<Chat> chats = new ArrayDeque<>();
    private final List<UUID> deletions = new ArrayList<>();
    private final List<UUID> permadeaths = new ArrayList<>();
    private final ArrayDeque<CombatBrain> waiting = new ArrayDeque<>();
    private int active;
    private int peakWaiting;
    private boolean pressure;
    private long tick;
    private long order;
    private long droppedEvents;
    private long regionUnavailable;
    private int scansLeft;
    private int pathsLeft;
    private int alertsLeft;
    private int sightsLeft;
    private boolean closed;
    /** Winding down: no brain turns or events, only helpers in flight until they land or expire. */
    private boolean stopping;

    public CombatEngine(CombatBudgets budgets, CombatWorld world, ProtectionAdapter adapter, RandomGenerator random, Consumer<String> diagnostics) {
        this(budgets, world, adapter, random, diagnostics, Allowance.UNLIMITED);
    }
    public CombatEngine(CombatBudgets budgets, CombatWorld world, ProtectionAdapter adapter, RandomGenerator random, Consumer<String> diagnostics, Allowance allowance) {
        this.allowance = Objects.requireNonNull(allowance, "allowance");
        this.budgets = Objects.requireNonNull(budgets, "budgets");
        this.world = Objects.requireNonNull(world, "world");
        this.diagnostics = Objects.requireNonNull(diagnostics, "diagnostics");
        this.protection = new ProtectionGate(adapter, diagnostics);
        this.random = Objects.requireNonNull(random, "random");
        helpers = new HelperLedger(budgets.maximumHelpers(), budgets.helpersPerNpc());
        hazards = new Hazards(this, world);
        potions = new PotionClouds(this, world);
    }

    /**
     * Applies new budgets now. Owner thread only; owners call it at the start of a tick with what a hotload left pending.
     * Raised caps hand free slots to waiting NPCs at once; lowered caps drain as described on the class.
     */
    public void reconfigure(CombatBudgets next) {
        budgets = Objects.requireNonNull(next, "budgets");
        helpers.limits(next.maximumHelpers(), next.helpersPerNpc());
        if (!closed && !stopping) grant();
    }
    /** The budgets in effect. */
    public CombatBudgets budgets() { return budgets; }

    /**
     * Winds combat down without cutting anything short: every NPC drops its target and movement and gives up its slot,
     * fights and chat are no longer examined, and helpers in flight keep flying until they land or expire. Owner thread only.
     */
    public void stop() {
        if (closed || stopping) return;
        stopping = true;
        for (CombatBrain brain : waiting) brain.slot(CombatBrain.Slot.NONE);
        waiting.clear();
        potions.clear();
        for (CombatBrain brain : brains.values()) {
            brain.stand();
            brain.slot(CombatBrain.Slot.NONE);
        }
        active = 0;
        pressure = false;
        fights.clear();
        chats.clear();
    }
    /** Undoes {@link #stop} while helpers still drain: every NPC takes its turn again next tick. */
    public void resume() {
        if (closed || !stopping) return;
        stopping = false;
        for (CombatBrain brain : brains.values()) schedule(brain, tick + 1);
    }
    public boolean stopping() { return stopping; }
    /** Whether a stopping engine has nothing left in flight and may be closed. */
    public boolean drained() { return closed || stopping && helpers.size() == 0; }

    public int size() { return brains.size(); }
    /** NPCs holding one of the {@code maximumNpcs} slots: fighting, fleeing, returning or scanning near a player. */
    public int activeCount() { return active; }
    /** The {@code maximumNpcs} slot limit. */
    public int slotLimit() { return budgets.maximumNpcs(); }
    /** NPCs that want a slot and wait their turn. */
    public int waitingCount() { return waiting.size(); }
    /** Slot use for status lines: active of the limit, waiting, sleeping without a slot, and the peak wait. */
    public String capacity() {
        return "fighting-or-scanning=" + active + "/" + budgets.maximumNpcs() + " | waiting=" + waiting.size()
                + " | sleeping=" + (brains.size() - active - waiting.size()) + " | peak-waiting=" + peakWaiting;
    }
    public int helperCount() { return helpers.size(); }
    public long protectionDenials() { return protection.denials(); }
    public long protectionFailures() { return protection.failures(); }
    /** Fight and chat events dropped because the queue was full. */
    public long droppedEvents() { return droppedEvents; }
    /** NPCs whose pursuit region could not be checked on this server. */
    public long regionUnavailable() { return regionUnavailable; }
    public ProtectionGate protection() { return protection; }
    public boolean registered(UUID npc) { return brains.containsKey(npc); }
    /** Whom the NPC guards now, if anyone. */
    public Optional<TargetRef> guarded(UUID npc) {
        CombatBrain brain = brains.get(npc);
        return brain == null ? Optional.empty() : Optional.ofNullable(brain.guarded());
    }
    public Set<UUID> npcs() { return Set.copyOf(brains.keySet()); }
    /** Whether any NPC here reacts to fights or chat it witnesses. */
    public boolean watches() { return !watchers.isEmpty(); }
    public boolean ownsHelper(UUID helper) { return helpers.tracks(helper); }

    public Optional<Status> status(UUID npc) {
        CombatBrain brain = brains.get(npc);
        if (brain == null) return Optional.empty();
        return Optional.of(new Status(npc, brain.state(), Optional.ofNullable(brain.target()), brain.disengaged(), brain.ammunition()));
    }

    /** Starts or replaces this NPC's combat. False when {@link #MAXIMUM_REGISTERED} NPCs are registered. */
    public boolean register(UUID npc, String handle, CombatSettings settings, CombatLoadout loadout) {
        if (closed || stopping) return false;
        CombatBrain previous = brains.get(npc);
        if (previous != null && previous.settings().equals(settings) && previous.loadout().equals(loadout)) return true;
        if (previous == null && brains.size() >= MAXIMUM_REGISTERED) return false;
        if (previous != null) unregister(npc);
        else count(npc, CombatStatistics.Counter.TIMES_SPAWNED, 1);
        CombatBrain brain = new CombatBrain(this, world, npc, handle, settings, loadout);
        brains.put(npc, brain);
        settings.squad().name().ifPresent((String squad) -> squads.computeIfAbsent(squad, (String key) -> new ArrayList<>()).add(brain));
        indexGuard(brain);
        if (brain.watches()) watchers.add(brain);
        hazards.watch(brain, tick);
        schedule(brain, tick + 1);
        return true;
    }

    /** Ends this NPC's combat and removes every helper it owns. Its runtime has gone, so nothing is commanded. */
    public void unregister(UUID npc) {
        CombatBrain brain = brains.remove(npc);
        if (brain == null) return;
        brain.retire();
        vacate(brain);
        removeHelpers(npc);
        watchers.remove(brain);
        hazards.forget(npc);
        brain.settings().squad().name().ifPresent((String squad) -> {
            List<CombatBrain> members = squads.get(squad);
            if (members != null) {
                members.remove(brain);
                if (members.isEmpty()) squads.remove(squad);
            }
        });
        unindexGuard(brain);
    }

    public void tick() {
        if (closed) return;
        tick++;
        if (stopping) {
            if (helpers.size() > 0) {
                int visits = allowance.take(Allowance.Kind.HELPER_UPDATES, Math.min(budgets.helperUpdatesPerTick(), helpers.size()));
                allowance.refund(Allowance.Kind.HELPER_UPDATES, visits - updateHelpers(visits));
            }
            return;
        }
        hazards.tick(tick);
        potions.tick(tick);
        Scheduled due = schedule.peek();
        boolean work = due != null && due.wake() <= tick || helpers.size() > 0 || !fights.isEmpty() || !chats.isEmpty();
        if (!work) return;
        scansLeft = allowance.take(Allowance.Kind.SCANS, budgets.targetScansPerTick());
        pathsLeft = allowance.take(Allowance.Kind.PATHS, budgets.pathRequestsPerTick());
        alertsLeft = allowance.take(Allowance.Kind.ALERTS, budgets.squadAlertsPerTick());
        try {
            int visits = helpers.size() == 0 ? 0 : allowance.take(Allowance.Kind.HELPER_UPDATES, Math.min(budgets.helperUpdatesPerTick(), helpers.size()));
            allowance.refund(Allowance.Kind.HELPER_UPDATES, visits - updateHelpers(visits));
            events();
            int brainTurns = allowance.take(Allowance.Kind.BRAINS, budgets.brainsPerTick()), visited = 0;
            while (visited < brainTurns) {
                Scheduled next = schedule.peek();
                if (next == null || next.wake() > tick) break;
                schedule.poll();
                CombatBrain brain = next.brain();
                if (brain.retired() || brain.wake() != next.wake()) continue;
                visited++;
                long delay;
                try { delay = brain.update(tick); }
                catch (RuntimeException failure) {
                    AnimusLog.shared().routine("combat turn failures", brain.npc().toString(), "Combat turn failed for NPC " + brain.npc() + ": " + AnimusLog.cause(failure), diagnostics);
                    delay = FAILED_TURN_RETRY_TICKS;
                }
                schedule(brain, tick + Math.max(1, delay));
            }
            allowance.refund(Allowance.Kind.BRAINS, brainTurns - visited);
        } finally {
            allowance.refund(Allowance.Kind.SCANS, scansLeft);
            allowance.refund(Allowance.Kind.PATHS, pathsLeft);
            allowance.refund(Allowance.Kind.ALERTS, alertsLeft);
            scansLeft = 0; pathsLeft = 0; alertsLeft = 0;
        }
    }

    long now() { return tick; }
    /** Vanilla's instant effect amount, {@code base << amplifier}, with the amplifier held where the shift cannot overflow. */
    static int potency(int base, int amplifier) { return base << Math.clamp(amplifier, 0, MAXIMUM_AMPLIFIER); }
    /** Where this engine counts each NPC's fights; nowhere until a platform names a store. */
    public void statistics(CombatStatistics.Sink sink) { statistics = Objects.requireNonNull(sink); }
    void count(UUID npc, CombatStatistics.Counter counter, double amount) { statistics.add(npc, counter, amount); }
    RandomGenerator random() { return random; }
    boolean takeScan() { return scansLeft > 0 && scansLeft-- > 0; }
    boolean takePath() { return pathsLeft > 0 && pathsLeft-- > 0; }
    boolean takeSight() { return sightsLeft > 0 && sightsLeft-- > 0; }
    boolean helperCapacity(UUID owner) { return helpers.hasCapacity(owner); }
    String speaker(CombatBrain brain) {
        String name = world.npcName(brain.npc());
        return name.isBlank() ? brain.handle() : name;
    }
    Optional<Boolean> inRegion(String region, WorldPosition position) { return protection.inRegion(region, position); }
    void regionUnavailable(CombatBrain brain, String region) {
        regionUnavailable++;
        diagnostics.accept("Combat NPC " + brain.handle() + ": pursuit region " + region + " cannot be checked (no protection plugin provides regions here, or the region does not exist); the region leash is not applied");
    }
    void guardStalled(CombatBrain brain, long ticks, String distance, String movement, String remedy) {
        diagnostics.accept("Combat NPC " + brain.handle() + ": guard made no progress toward its charge for " + ticks + " ticks (distance "
                + distance + "; movement: " + movement + "); " + remedy);
    }
    /** Whether a player is near enough that this NPC should stay awake. */
    boolean playersNear(WorldPosition center, double radius) { return world.playersNear(center, radius); }

    /** True when the NPC holds a slot or takes a free one; otherwise it joins the end of the queue once. */
    boolean claim(CombatBrain brain) {
        if (brain.slot() == CombatBrain.Slot.ACTIVE) return true;
        if (brain.slot() == CombatBrain.Slot.WAITING) return false;
        if (active < budgets.maximumNpcs() && waiting.isEmpty()) {
            brain.slot(CombatBrain.Slot.ACTIVE);
            active++;
            return true;
        }
        enqueue(brain);
        return false;
    }
    /** Gives up the slot or the place in the queue; the slot goes to the NPC that has waited longest. */
    void vacate(CombatBrain brain) {
        if (brain.slot() == CombatBrain.Slot.WAITING) waiting.remove(brain);
        if (brain.slot() == CombatBrain.Slot.ACTIVE) active--;
        brain.slot(CombatBrain.Slot.NONE);
        grant();
    }
    /** An NPC that only scans hands its slot to the longest waiting NPC and queues again behind the others. */
    void yieldTurn(CombatBrain brain) {
        if (brain.slot() != CombatBrain.Slot.ACTIVE || waiting.isEmpty()) return;
        active--;
        brain.slot(CombatBrain.Slot.NONE);
        enqueue(brain);
        grant();
    }
    private void enqueue(CombatBrain brain) {
        brain.slot(CombatBrain.Slot.WAITING);
        waiting.addLast(brain);
        peakWaiting = Math.max(peakWaiting, waiting.size());
        if (pressure) return;
        pressure = true;
        diagnostics.accept("Combat capacity reached: " + budgets.maximumNpcs() + " NPCs fight or scan at once ([combat] maximumNpcs); "
                + waiting.size() + " more wait their turn. See /animus combat status");
    }
    private void grant() {
        while (active < budgets.maximumNpcs() && !waiting.isEmpty()) {
            CombatBrain next = waiting.pollFirst();
            next.slot(CombatBrain.Slot.NONE);
            if (next.retired()) continue;
            next.slot(CombatBrain.Slot.ACTIVE);
            active++;
            wake(next);
        }
        if (pressure && waiting.isEmpty() && active < budgets.maximumNpcs()) {
            pressure = false;
            diagnostics.accept("Combat capacity free: no NPC waits for a combat slot (at most " + peakWaiting + " waited)");
        }
    }

    void requestDeletion(UUID npc) { if (!deletions.contains(npc)) deletions.add(npc); }
    void requestPermadeath(UUID npc) { if (!permadeaths.contains(npc)) permadeaths.add(npc); }

    /** NPCs that died for good since the last call, whose definitions must be marked dead. Each death is returned once. */
    public List<UUID> drainPermadeaths() {
        List<UUID> drained = List.copyOf(permadeaths);
        permadeaths.clear();
        return drained;
    }

    /** NPCs that died with {@code afterDeath} {@code delete} since the last call. Each death is returned once. */
    public List<UUID> drainDeletions() {
        List<UUID> drained = List.copyOf(deletions);
        deletions.clear();
        return drained;
    }

    private void schedule(CombatBrain brain, long wake) {
        brain.scheduled(wake);
        schedule.add(new Scheduled(wake, order++, brain));
    }
    /** Brings a sleeping NPC forward to the next tick. Never postpones one that is already due. */
    void wake(CombatBrain brain) {
        if (!brain.retired() && brain.wake() > tick + 1) schedule(brain, tick + 1);
    }

    /** Real entities and combat NPCs near the center, capped by the scan budgets. */
    List<CombatTarget> scan(CombatBrain brain, WorldPosition center, double radius) {
        List<CombatTarget> found = new ArrayList<>(world.nearbyReal(center, radius, budgets.scanCandidates()));
        SpatialNpcIndex.Scan npcs = world.nearbyNpcs(center, radius, brain.npcCursor(),
                new SpatialNpcIndex.Budget(budgets.scanCells(), budgets.scanCandidates()));
        brain.npcCursor(npcs.next().orElse(null));
        for (VirtualNpcState.Snapshot snapshot : npcs.candidates()) {
            CombatBrain other = brains.get(snapshot.npcId());
            if (other != null && other != brain) found.add(view(other, snapshot));
            else if (other == null && !snapshot.npcId().equals(brain.npc())) world.peer(snapshot.npcId()).ifPresent(found::add);
        }
        return found;
    }

    CombatBrain brain(UUID npc) { return brains.get(npc); }

    /** Real entities and combat NPCs within the radius, at most {@code limit} of each, for splashes and clouds. */
    List<CombatTarget> around(WorldPosition center, double radius, int limit) {
        List<CombatTarget> found = new ArrayList<>(world.nearbyReal(center, radius, limit));
        SpatialNpcIndex.Scan npcs = world.nearbyNpcs(center, radius, null, new SpatialNpcIndex.Budget(budgets.scanCells(), limit));
        for (VirtualNpcState.Snapshot snapshot : npcs.candidates()) {
            CombatBrain other = brains.get(snapshot.npcId());
            if (other != null && snapshot.active()) found.add(view(other, snapshot));
            else if (other == null) world.peer(snapshot.npcId()).ifPresent(found::add);
        }
        return found;
    }

    /** The participant a guard follows; a player in any game mode counts. */
    Optional<CombatTarget> charge(TargetRef ref) { return ref.kind() == TargetKind.NPC ? resolve(ref) : world.charge(ref); }

    Optional<CombatTarget> resolve(TargetRef ref) {
        if (ref.kind() != TargetKind.NPC) return world.real(ref);
        CombatBrain brain = brains.get(ref.id());
        if (brain == null) return world.peer(ref.id());
        Optional<VirtualNpcState.Snapshot> snapshot = world.npc(ref.id());
        if (snapshot.isEmpty() || !snapshot.get().active()) return Optional.empty();
        return Optional.of(view(brain, snapshot.get()));
    }

    private CombatTarget view(CombatBrain brain, VirtualNpcState.Snapshot snapshot) {
        return npcTarget(brain.npc(), speaker(brain), snapshot, brain.handle(), brain.settings(), brain.loadout());
    }
    /** How a combat NPC appears to every rule and hit, here or as a view its owner published for other engines. */
    public static CombatTarget npcTarget(UUID npc, String name, VirtualNpcState.Snapshot snapshot, String handle, CombatSettings settings, CombatLoadout loadout) {
        List<String> worn = new ArrayList<>();
        for (String slot : List.of("head", "chest", "legs", "feet")) if (!loadout.item(slot).equals(CombatLoadout.EMPTY)) worn.add(loadout.item(slot));
        CombatTarget.Details details = new CombatTarget.Details(settings.health().defense().maximumHealth(), loadout.item("main_hand"), loadout.item("off_hand"), worn, Set.of(),
                settings.health().defense().invincible());
        return new CombatTarget(new TargetRef(TargetKind.NPC, npc), "animus:npc", name, snapshot.position(),
                snapshot.bounds(), snapshot.health(), Set.of(TargetCategory.NPCS), handle, settings.squad().name(), details);
    }

    /** Offers this target to the NPC's squad, spending the shared per-tick alert budget. */
    void alertSquad(CombatBrain source, VirtualNpcState.Snapshot self, TargetRef target) {
        Optional<String> squad = source.settings().squad().name();
        if (squad.isEmpty()) return;
        double range = source.settings().squad().alertRange();
        for (CombatBrain member : squads.getOrDefault(squad.get(), List.of())) {
            if (alertsLeft <= 0) return;
            if (member == source || !member.awaitsTarget()) continue;
            Optional<VirtualNpcState.Snapshot> other = world.npc(member.npc());
            if (other.isEmpty() || !other.get().active() || !other.get().position().world().equals(self.position().world())
                    || other.get().position().point().distance(self.position().point()) > range) continue;
            alertsLeft--;
            member.alerted(target);
        }
        if (alertsLeft > 0) alertsLeft -= Math.max(0, Math.min(alertsLeft, world.alertPeers(squad.get(), source.npc(), self.position(), range, target, alertsLeft)));
    }
    /** A squad mate another engine holds offers this target. */
    public void alerted(UUID npc, TargetRef target) {
        CombatBrain member = brains.get(npc);
        if (closed || stopping || member == null || !member.awaitsTarget()) return;
        member.alerted(target);
        wake(member);
    }

    /**
     * A real entity hurt another. Guards of the victim respond, guards that assist the attacker join in, and NPCs with
     * fight rules learn of it on a later tick.
     */
    public void realDamaged(TargetRef victim, TargetRef attacker) {
        if (stopping) return;
        for (CombatBrain guardian : guardians.getOrDefault(victim, List.of())) if (guardian.settings().guard().protect()) guardian.alerted(attacker);
        fought(attacker, victim);
    }
    /** A fight another engine saw or the platform reported for this engine only: it is not passed on again. */
    public void heardFight(TargetRef victim, TargetRef attacker) {
        if (closed || stopping) return;
        for (CombatBrain guardian : guardians.getOrDefault(victim, List.of())) if (guardian.settings().guard().protect()) { guardian.alerted(attacker); wake(guardian); }
        witnessed(attacker, victim);
    }

    /** A player said this in chat. NPCs with chat rules nearby learn of it on a later tick. Owner thread only. */
    public void chat(TargetRef player, String message) {
        if (closed || stopping || watchers.isEmpty() || message == null || message.isEmpty()) return;
        if (chats.size() >= EVENT_QUEUE) { droppedEvents++; return; }
        chats.addLast(new Chat(player, message.toLowerCase(Locale.ROOT)));
    }

    private void fought(TargetRef attacker, TargetRef victim) {
        witnessed(attacker, victim);
        if (!closed) world.foughtElsewhere(attacker, victim);
    }
    private void witnessed(TargetRef attacker, TargetRef victim) {
        for (CombatBrain guardian : guardians.getOrDefault(attacker, List.of())) {
            if (guardian.settings().guard().assist()) guardian.alerted(victim);
        }
        if (closed || watchers.isEmpty()) return;
        Optional<FightKind> kind = FightKind.of(attacker, victim);
        if (kind.isEmpty()) return;
        if (fights.size() >= EVENT_QUEUE) { droppedEvents++; return; }
        fights.addLast(new Fight(attacker, victim, kind.get()));
    }

    /** At most {@code eventsPerTick} fights and messages, each with a bounded number of sight checks. */
    private void events() {
        for (int handled = 0; handled < budgets.eventsPerTick(); handled++) {
            Fight fight = fights.pollFirst();
            if (fight != null) {
                fight(fight);
                continue;
            }
            Chat chat = chats.pollFirst();
            if (chat == null) return;
            said(chat);
        }
    }

    private void fight(Fight fight) {
        Optional<CombatTarget> attacker = resolve(fight.attacker());
        if (attacker.isEmpty()) return;
        Supplier<Optional<CombatTarget>> observed = new Supplier<>() {
            private Optional<CombatTarget> victim;
            @Override public Optional<CombatTarget> get() {
                if (victim == null) victim = resolve(fight.victim());
                return victim;
            }
        };
        sightsLeft = SIGHTS_PER_EVENT;
        for (CombatBrain watcher : watchersNear(attacker.get().position())) {
            if (watcher.npc().equals(fight.attacker().id())) continue;
            boolean asTarget = watcher.reacts(watcher.settings().targets(), fight.kind(), fight.attacker(), observed);
            boolean asThreat = watcher.reacts(watcher.settings().avoids(), fight.kind(), fight.attacker(), observed);
            if (asTarget || asThreat) watcher.witnessed(attacker.get(), asTarget, asThreat);
        }
    }

    private void said(Chat chat) {
        Optional<CombatTarget> player = resolve(chat.player());
        if (player.isEmpty()) return;
        sightsLeft = SIGHTS_PER_EVENT;
        for (CombatBrain watcher : watchersNear(player.get().position())) {
            boolean asTarget = CombatBrain.said(watcher.settings().targets(), chat.folded());
            boolean asThreat = CombatBrain.said(watcher.settings().avoids(), chat.folded());
            if (asTarget || asThreat) watcher.witnessed(player.get(), asTarget, asThreat);
        }
    }

    /**
     * Watchers that could notice something at this point, found through the NPC spatial index rather than every watcher:
     * a watcher reacts only within its scan or avoidance range, and both are capped.
     */
    private List<CombatBrain> watchersNear(WorldPosition at) {
        double radius = Math.max(budgets.maximumScanRange(), CombatSettings.MAXIMUM_AVOIDANCE_RANGE);
        int side = (int) Math.ceil(radius * 2 / 16) + 2;
        SpatialNpcIndex.Scan near = world.nearbyNpcs(at, radius, null, new SpatialNpcIndex.Budget(side * side, 65536));
        List<CombatBrain> found = new ArrayList<>();
        for (VirtualNpcState.Snapshot candidate : near.candidates()) {
            CombatBrain brain = brains.get(candidate.npcId());
            if (brain != null && watchers.contains(brain)) found.add(brain);
        }
        return found;
    }

    /** All damage goes through here: protection first, then defense, then exactly one damage authority. */
    private CombatWorld.DamageOutcome hit(TargetRef attacker, WorldPosition from, CombatTarget target, double amount,
                                          CombatWorld.DamageKind kind, double reach, double knockback, boolean victimDrops) {
        CombatWorld.DamageOutcome outcome = deliver(attacker, from, target, amount, kind, reach, knockback, victimDrops);
        if (attacker.kind() == TargetKind.NPC && outcome.status() == CombatWorld.DamageStatus.APPLIED) {
            count(attacker.id(), CombatStatistics.Counter.DAMAGE_GIVEN, outcome.applied());
            if (outcome.killed()) count(attacker.id(), CombatStatistics.Counter.KILLS, 1);
        }
        return outcome;
    }
    private CombatWorld.DamageOutcome deliver(TargetRef attacker, WorldPosition from, CombatTarget target, double amount,
                                              CombatWorld.DamageKind kind, double reach, double knockback, boolean victimDrops) {
        if (!allowed(attacker, from, target)) return new CombatWorld.DamageOutcome(CombatWorld.DamageStatus.PROTECTED, 0, false);
        if (target.ref().kind() != TargetKind.NPC) {
            CombatWorld.DamageOutcome outcome = world.damageReal(attacker.id(), target, amount, kind, reach, knockback, victimDrops);
            if (outcome.status() == CombatWorld.DamageStatus.APPLIED) realDamaged(target.ref(), attacker);
            return outcome;
        }
        CombatBrain defender = brains.get(target.ref().id());
        if (defender == null) return world.strikePeer(attacker, from, target, amount, knockback, kind);
        return strike(defender, attacker, from, target, amount, knockback, kind);
    }

    /**
     * A hit on an NPC this engine holds, delivered by the engine that dealt it. The attacker's engine already asked
     * protection; this side applies defense and the one damage authority.
     */
    public CombatWorld.DamageOutcome struck(UUID npc, TargetRef attacker, WorldPosition from, double amount, double knockback, CombatWorld.DamageKind kind) {
        CombatBrain defender = brains.get(npc);
        Optional<VirtualNpcState.Snapshot> snapshot = world.npc(npc);
        if (closed || stopping || defender == null || snapshot.isEmpty() || !snapshot.get().active() || !(amount > 0))
            return new CombatWorld.DamageOutcome(CombatWorld.DamageStatus.NO_CHANGE, 0, false);
        CombatWorld.DamageOutcome outcome = strike(defender, attacker, from, view(defender, snapshot.get()), amount, knockback, kind);
        wake(defender);
        return outcome;
    }
    private CombatWorld.DamageOutcome strike(CombatBrain defender, TargetRef attacker, WorldPosition from, CombatTarget target, double amount, double knockback,
                                             CombatWorld.DamageKind kind) {
        return strike(defender, attacker, from, target, amount, knockback, kind, CombatWorld.DamageCause.of(kind));
    }
    private CombatWorld.DamageOutcome strike(CombatBrain defender, TargetRef attacker, WorldPosition from, CombatTarget target, double amount, double knockback,
                                             CombatWorld.DamageKind kind, CombatWorld.DamageCause cause) {
        if (defender.settings().health().defense().invincible()) return new CombatWorld.DamageOutcome(CombatWorld.DamageStatus.PROTECTED, 0, false);
        double mitigated = defender.mitigate(attacker, from, amount, resolve(attacker), kind);
        if (mitigated <= 0) return new CombatWorld.DamageOutcome(CombatWorld.DamageStatus.NO_CHANGE, 0, false);
        CombatWorld.DamageOutcome outcome = damageNpc(defender.npc(), attacker, cause, mitigated);
        if (outcome.status() != CombatWorld.DamageStatus.APPLIED) return outcome;
        count(defender.npc(), CombatStatistics.Counter.DAMAGE_TAKEN, outcome.applied());
        afterVirtualHit(defender, attacker, from, target, knockback, outcome.killed());
        return outcome;
    }
    /** Every hit on an NPC this engine holds: a hit its platform's listeners refuse leaves health, knockback and drops alone. */
    private CombatWorld.DamageOutcome damageNpc(UUID npc, TargetRef attacker, CombatWorld.DamageCause cause, double amount) {
        double dealt = world.damaging(npc, attacker, cause, amount);
        if (!(dealt > 0)) return new CombatWorld.DamageOutcome(CombatWorld.DamageStatus.CANCELLED, 0, false);
        return world.damageVirtual(npc, attacker, dealt);
    }

    /** Whether this NPC may hit the target from where it stands: an invulnerable one never, anything else as protection says. */
    boolean permits(CombatBrain brain, VirtualNpcState.Snapshot self, CombatTarget target) {
        if (target.details().invulnerable()) return false;
        return allowed(new TargetRef(TargetKind.NPC, brain.npc()), self.position(), target);
    }

    private boolean allowed(TargetRef attacker, WorldPosition from, CombatTarget target) {
        ProtectionAdapter.Action action = switch (attacker.kind()) {
            case NPC -> ProtectionAdapter.Action.NPC_ATTACK;
            case PLAYER -> ProtectionAdapter.Action.PLAYER_ATTACK;
            case MOB -> ProtectionAdapter.Action.MOB_ATTACK;
        };
        return protection.allows(new ProtectionAdapter.Request(action, attacker, from, target.ref(), target.position(), target.categories()));
    }

    private void afterVirtualHit(CombatBrain defender, TargetRef attacker, WorldPosition from, CombatTarget target, double knockback, boolean killed) {
        fought(attacker, target.ref());
        showHealth(defender, attacker);
        if (killed) {
            defender.die(target.position(), attacker);
            return;
        }
        push(defender, from, target, knockback);
        defender.attacked(attacker);
        for (CombatBrain guardian : guardians.getOrDefault(target.ref(), List.of())) if (guardian.settings().guard().protect()) guardian.alerted(attacker);
    }

    /** Knocks the NPC away from {@code from}, less by its knockback resistance, when its defense allows knockback. */
    private void push(CombatBrain defender, WorldPosition from, CombatTarget target, double knockback) {
        if (!(knockback > 0) || !defender.settings().health().defense().knockback()) return;
        Vec3 away = target.position().point().subtract(from.point());
        double taken = knockback * (1 - defender.settings().health().defense().knockbackResistance());
        if (taken > 0 && Math.abs(away.x()) + Math.abs(away.z()) > .0001) world.knockback(defender.npc(), new Vec3(away.x(), 0, away.z()), taken);
    }

    /** One NPC melee hit: its weapon's damage and enchantments against the target's body, as a mob's hit works. */
    CombatWorld.DamageOutcome melee(CombatBrain brain, VirtualNpcState.Snapshot self, CombatTarget target) {
        CombatSettings.Melee melee = brain.settings().melee();
        WeaponHand hand = brain.hand();
        VanillaMelee.Strike strike = VanillaMelee.npc(hand.meleeDamage(), hand.meleeFromWeapon(), melee.knockback(), hand.weapon(), groups(target), random);
        TargetRef attacker = new TargetRef(TargetKind.NPC, brain.npc());
        count(brain.npc(), CombatStatistics.Counter.PUNCHES, 1);
        count(brain.npc(), CombatStatistics.Counter.ATTACK_ATTEMPTS, 1);
        CombatWorld.DamageOutcome outcome = hit(attacker, self.position(), target, strike.damage(), CombatWorld.DamageKind.MELEE,
                melee.reach(), strike.knockback(), brain.settings().victimDrops());
        if (outcome.status() == CombatWorld.DamageStatus.APPLIED && !outcome.killed()) afterStrike(attacker, target, strike);
        return outcome;
    }

    /** The enchantment groups of a struck body: an NPC's by its body type, a real entity's by its own. */
    private Set<VanillaMelee.Group> groups(CombatTarget target) {
        if (target.ref().kind() != TargetKind.NPC) return VanillaMelee.groups(target.type());
        CombatBrain other = brains.get(target.ref().id());
        return VanillaMelee.groups(other == null ? CombatLoadout.PLAYER : other.loadout().body());
    }

    /** Fire Aspect and Bane of Arthropods after a hit that landed and did not kill. */
    private void afterStrike(TargetRef attacker, CombatTarget target, VanillaMelee.Strike strike) {
        if (target.ref().kind() == TargetKind.NPC) {
            CombatBrain defender = brains.get(target.ref().id());
            if (defender == null) return;
            hazards.ignite(defender.npc(), strike.fireTicks());
            defender.slow(strike.slownessTicks());
            return;
        }
        if (strike.fireTicks() > 0) world.igniteReal(target.ref(), strike.fireTicks());
        if (strike.slownessTicks() > 0 && attacker.kind() == TargetKind.NPC)
            world.applyEffect(attacker.id(), target, new CombatSettings.Effect("minecraft:slowness", 3, strike.slownessTicks()));
    }

    /** With {@code showHealth}, the player who hit the NPC sees its name and health above the hotbar. */
    private void showHealth(CombatBrain defender, TargetRef attacker) {
        if (!defender.settings().health().defense().showHealth() || attacker.kind() != TargetKind.PLAYER) return;
        String name = world.npcName(defender.npc());
        world.npc(defender.npc()).ifPresent((VirtualNpcState.Snapshot self) -> world.actionBar(attacker.id(),
                (name.isBlank() ? defender.handle() : name) + " " + amount(self.health()) + "/" + amount(defender.settings().health().defense().maximumHealth())));
    }
    private static String amount(double value) {
        double tenths = Math.ceil(value * 10) / 10;
        return tenths == Math.rint(tenths) ? Long.toString((long) tenths) : Double.toString(tenths);
    }

    /**
     * Launches real helper projectiles toward the target and records each before anything can touch it. A bow or
     * crossbow fires full-draw critical arrows with its Power, Punch, Flame and Piercing; Multishot adds two more arrows
     * ten degrees to either side.
     */
    boolean shoot(CombatBrain brain, WorldPosition from, CombatTarget target) {
        CombatSettings.Ranged ranged = brain.settings().ranged();
        WeaponHand hand = brain.hand();
        RangedWeapon fires = hand.rangedWeapon();
        VanillaMelee.Weapon weapon = hand.weapon();
        Vec3 aim = CombatGeometry.center(target.bounds());
        Vec3 line = aim.subtract(from.point());
        double distance = line.distance(Vec3.ZERO);
        if (distance < .0001) return false;
        Vec3 direction = line.normalized();
        double spread = ranged.inaccuracy() * .0075;
        double arc = fires.gravity() ? .025 * distance / ranged.velocity() : 0;
        Vec3 velocity = new Vec3(
                direction.x() * ranged.velocity() + random.nextGaussian() * spread,
                direction.y() * ranged.velocity() + random.nextGaussian() * spread + arc,
                direction.z() * ranged.velocity() + random.nextGaussian() * spread);
        boolean arrows = fires == RangedWeapon.ARROW || fires == RangedWeapon.SPECTRAL_ARROW;
        double knockback = ranged.knockback() + (arrows ? .6 * weapon.level(VanillaMelee.PUNCH) : 0);
        HelperLedger.Shot.Flight flight = new HelperLedger.Shot.Flight(arrows && weapon.level(VanillaMelee.FLAME) > 0 ? 100 : 0,
                arrows ? weapon.level(VanillaMelee.PIERCING) : 0, hand.lingering());
        int multishot = arrows ? weapon.level(VanillaMelee.MULTISHOT) : 0;
        boolean launched = false;
        for (int i = 0; i <= 2 * multishot; i++) {
            if (i > 0 && !helpers.hasCapacity(brain.npc())) break;
            double degrees = i == 0 ? 0 : (i % 2 == 1 ? -1 : 1) * 10 * ((i + 1) / 2);
            Optional<UUID> helper = world.launchHelper(brain.npc(), from, turned(velocity, degrees), fires);
            if (helper.isEmpty()) continue;
            double damage = hand.rangedDamage();
            if (arrows && hand.drawnBow() && ranged.fromEquipment()) damage += random.nextInt((int) damage / 2 + 2);
            helpers.track(new HelperLedger.Shot(helper.get(), brain.npc(), Optional.of(target.ref()), damage, knockback,
                    ranged.safeShot(), hand.effect(), tick + budgets.helperLifetimeTicks(), from.point(), flight));
            launched = true;
            count(brain.npc(), shotCounter(fires), 1);
        }
        if (launched) count(brain.npc(), CombatStatistics.Counter.ATTACK_ATTEMPTS, 1);
        return launched;
    }
    private static CombatStatistics.Counter shotCounter(RangedWeapon weapon) {
        return switch (weapon) {
            case ARROW, SPECTRAL_ARROW, TRIDENT -> CombatStatistics.Counter.ARROWS_FIRED;
            case POTION -> CombatStatistics.Counter.POTIONS_THROWN;
            case FIREBALL, SMALL_FIREBALL -> CombatStatistics.Counter.FIREBALLS_FIRED;
            case SNOWBALL -> CombatStatistics.Counter.SNOWBALLS_THROWN;
            case EGG -> CombatStatistics.Counter.EGGS_THROWN;
            case WITHER_SKULL -> CombatStatistics.Counter.SKULLS_THROWN;
            case LLAMA_SPIT -> CombatStatistics.Counter.LLAMA_SPIT_SHOT;
        };
    }
    private static Vec3 turned(Vec3 velocity, double degrees) {
        if (degrees == 0) return velocity;
        double radians = Math.toRadians(degrees), cos = Math.cos(radians), sin = Math.sin(radians);
        return new Vec3(velocity.x() * cos - velocity.z() * sin, velocity.y(), velocity.x() * sin + velocity.z() * cos);
    }

    /** Visits at most {@code visits} helpers; returns how many it visited. */
    private int updateHelpers(int visits) {
        for (int i = 0; i < visits; i++) {
            Optional<HelperLedger.Shot> next = helpers.next();
            if (next.isEmpty()) return i;
            HelperLedger.Shot shot = next.get();
            Optional<Vec3> position = world.helperPosition(shot.helper());
            if (position.isEmpty()) {
                helpers.claim(shot.helper());
                continue;
            }
            if (tick >= shot.expiresAt()) {
                retire(shot.helper());
                continue;
            }
            if (!collide(shot, position.get())) shot.moved(position.get());
        }
        return visits;
    }

    /** Whether a shot may land on this participant: a helpful potion reaches friends, anything else only foes. */
    static boolean reaches(HelperLedger.Shot shot, CombatBrain owner, TargetRef struck, Optional<String> squad) {
        if (struck.id().equals(owner.npc()) || shot.struck(struck)) return false;
        boolean helpful = shot.effect().map(CombatSettings.Effect::helpful).orElse(false);
        if (!helpful && owner.friendly(struck, squad)) return false;
        return !shot.safeShot() || shot.intended().equals(Optional.of(struck));
    }

    /**
     * Whether a potion's splash or cloud reaches this participant. A safe shot spares bystanders: past its intended target
     * it reaches only participants the NPC's target rules name.
     */
    static boolean splashes(HelperLedger.Shot shot, CombatBrain owner, CombatTarget target) {
        if (target.ref().id().equals(owner.npc()) || shot.struck(target.ref())) return false;
        boolean helpful = shot.effect().map(CombatSettings.Effect::helpful).orElse(false);
        if (helpful) return owner.friendly(target.ref(), target.squad());
        if (owner.friendly(target.ref(), target.squad())) return false;
        return !shot.safeShot() || shot.intended().equals(Optional.of(target.ref())) || owner.wouldTarget(target);
    }

    /** Real projectiles cannot touch virtual bodies, so their flight segment is tested against nearby NPC bounds. */
    private boolean collide(HelperLedger.Shot shot, Vec3 position) {
        Vec3 from = shot.lastPosition();
        double length = from.distance(position);
        if (length < .0001) return false;
        CombatBrain owner = brains.get(shot.owner());
        Optional<VirtualNpcState.Snapshot> self = world.npc(shot.owner());
        if (owner == null || self.isEmpty()) return false;
        Vec3 middle = from.add(position).multiply(.5);
        SpatialNpcIndex.Scan near = world.nearbyNpcs(new WorldPosition(self.get().position().world(), middle), length / 2 + 4, null,
                new SpatialNpcIndex.Budget(budgets.scanCells(), budgets.scanCandidates()));
        Vec3 direction = position.subtract(from);
        CombatTarget struck = null;
        double nearest = Double.POSITIVE_INFINITY;
        for (VirtualNpcState.Snapshot candidate : near.candidates()) {
            OptionalDouble distance = candidate.bounds().rayDistance(from, direction, length);
            if (distance.isEmpty() || distance.getAsDouble() >= nearest) continue;
            // An NPC another engine holds is reached through the view its owner published.
            CombatBrain other = brains.get(candidate.npcId());
            Optional<CombatTarget> seen = other != null ? Optional.of(view(other, candidate)) : world.peer(candidate.npcId());
            if (seen.isEmpty() || !reaches(shot, owner, seen.get().ref(), seen.get().squad())) continue;
            nearest = distance.getAsDouble();
            struck = seen.get();
        }
        if (struck == null || helpers.claim(shot.helper()).isEmpty()) return false;
        if (!pierce(shot, struck.ref())) world.removeHelper(shot.helper());
        land(shot, owner, self.get().position(), struck);
        return true;
    }

    /** A shot with passes left goes on through the body it struck; true when it does. */
    private boolean pierce(HelperLedger.Shot shot, TargetRef body) {
        if (shot.flight().pierce() <= 0 || shot.effect().isPresent()) return false;
        helpers.retrack(shot.pierced(body));
        return true;
    }

    /**
     * A tracked helper touched a real entity. Its vanilla damage and effects must be cancelled by the platform; this is
     * the only effect it has. True when the helper was live and has been spent.
     */
    public boolean helperHitReal(UUID helper, TargetRef struck) {
        Optional<HelperLedger.Shot> live = helpers.peek(helper);
        if (live.isEmpty()) return false;
        // A piercing arrow still inside a body it went through touches it again; that is not a new hit.
        if (live.get().struck(struck)) return true;
        HelperLedger.Shot shot = helpers.claim(helper).orElseThrow();
        if (!pierce(shot, struck)) world.removeHelper(helper);
        CombatBrain owner = brains.get(shot.owner());
        Optional<VirtualNpcState.Snapshot> self = world.npc(shot.owner());
        Optional<CombatTarget> target = resolve(struck);
        if (owner == null || self.isEmpty() || target.isEmpty()) return true;
        // A potion breaks on whatever it touches and splashes the participants it may reach.
        if (shot.effect().isEmpty() && !reaches(shot, owner, struck, target.get().squad())) return true;
        land(shot, owner, self.get().position(), target.get());
        return true;
    }

    /** Applies a spent shot once: damage with any Flame fire, or a potion's splash or cloud where it broke. */
    private void land(HelperLedger.Shot shot, CombatBrain owner, WorldPosition from, CombatTarget target) {
        TargetRef attacker = new TargetRef(TargetKind.NPC, shot.owner());
        if (shot.effect().isEmpty()) {
            CombatWorld.DamageOutcome outcome = hit(attacker, from, target, shot.damage(), CombatWorld.DamageKind.PROJECTILE, 0, shot.knockback(), owner.settings().victimDrops());
            if (outcome.status() == CombatWorld.DamageStatus.PROTECTED || outcome.status() == CombatWorld.DamageStatus.CANCELLED) owner.refuse(target.ref());
            else if (outcome.status() == CombatWorld.DamageStatus.APPLIED && !outcome.killed() && shot.flight().fireTicks() > 0)
                afterStrike(attacker, target, VanillaMelee.Strike.burning(shot.flight().fireTicks()));
            return;
        }
        potions.broke(shot, owner, from, new WorldPosition(from.world(), CombatGeometry.center(target.bounds())), Optional.of(target));
    }

    /** One potion effect on one participant, after protection; false when nothing applied. */
    boolean affect(CombatBrain owner, WorldPosition from, CombatTarget target, CombatSettings.Effect effect, double intensity) {
        TargetRef attacker = new TargetRef(TargetKind.NPC, owner.npc());
        if (!effect.helpful() && !allowed(attacker, from, target)) {
            owner.refuse(target.ref());
            return false;
        }
        if (target.ref().kind() != TargetKind.NPC) {
            CombatSettings.Effect scaled = new CombatSettings.Effect(effect.id(), effect.amplifier(), Math.max(1, (int) Math.round(effect.durationTicks() * intensity)));
            boolean applied = world.applyEffect(owner.npc(), target, scaled);
            if (applied && !effect.helpful()) realDamaged(target.ref(), attacker);
            return applied;
        }
        CombatBrain defender = brains.get(target.ref().id());
        if (effect.id().equals("minecraft:instant_health")) {
            int amount = (int) (intensity * potency(4, effect.amplifier()) + .5);
            if (amount < 1) return false;
            world.heal(target.ref().id(), amount);
            return true;
        }
        if (defender == null) return false;
        if (effect.id().equals("minecraft:slowness")) {
            defender.slow((int) Math.round(effect.durationTicks() * intensity));
            return true;
        }
        if (!effect.id().equals("minecraft:instant_damage")) return false;
        int amount = (int) (intensity * potency(6, effect.amplifier()) + .5);
        if (amount < 1) return false;
        double mitigated = defender.mitigate(attacker, from, amount, resolve(attacker), CombatWorld.DamageKind.PROJECTILE);
        if (mitigated <= 0) return false;
        CombatWorld.DamageOutcome outcome = damageNpc(defender.npc(), attacker, CombatWorld.DamageCause.EFFECT, mitigated);
        if (outcome.status() == CombatWorld.DamageStatus.APPLIED) afterVirtualHit(defender, attacker, from, target, 0, outcome.killed());
        return outcome.status() == CombatWorld.DamageStatus.APPLIED;
    }

    /** A helper hit a block. A potion still breaks there and splashes or leaves its cloud. */
    public boolean helperHitBlock(UUID helper) {
        Optional<HelperLedger.Shot> live = helpers.peek(helper);
        if (live.isEmpty()) return false;
        Optional<Vec3> at = world.helperPosition(helper);
        CombatBrain owner = brains.get(live.get().owner());
        Optional<VirtualNpcState.Snapshot> self = world.npc(live.get().owner());
        retire(helper);
        if (live.get().effect().isPresent() && at.isPresent() && owner != null && self.isPresent())
            potions.broke(live.get(), owner, self.get().position(), new WorldPosition(self.get().position().world(), at.get()), Optional.empty());
        return true;
    }

    /** Removes this helper if it is still tracked. For cancellation and unload paths in the platform. */
    public boolean retire(UUID helper) {
        if (helpers.claim(helper).isEmpty()) return false;
        world.removeHelper(helper);
        return true;
    }

    void removeHelpers(UUID owner) {
        for (UUID helper : helpers.retireOwner(owner)) world.removeHelper(helper);
    }

    /**
     * A real player's hit, worked out as vanilla works it out.
     *
     * @param strike what the hit was, for sounds and the platform's own sweep over real entities; empty when nothing was dealt
     */
    public record PlayerHit(CombatWorld.DamageOutcome outcome, Optional<VanillaMelee.Strike> strike) {
        static final PlayerHit NONE = new PlayerHit(new CombatWorld.DamageOutcome(CombatWorld.DamageStatus.NO_CHANGE, 0, false), Optional.empty());
    }

    /**
     * A real player hit this NPC's validated hitbox with this swing and weapon. Damage, a critical hit, knockback, Fire
     * Aspect, Bane of Arthropods and Looting follow {@link VanillaMelee#player}; a sword's sweep also strikes other
     * combat NPCs beside this one. NPCs with no enabled combat cannot be hurt.
     */
    public PlayerHit playerAttack(UUID npc, TargetRef player, WorldPosition from, VanillaMelee.Swing swing, VanillaMelee.Weapon weapon) {
        CombatBrain brain = stopping ? null : brains.get(npc);
        Optional<VirtualNpcState.Snapshot> snapshot = world.npc(npc);
        if (brain == null || snapshot.isEmpty() || !snapshot.get().active()) return PlayerHit.NONE;
        CombatTarget target = view(brain, snapshot.get());
        Optional<VanillaMelee.Strike> rolled = VanillaMelee.player(swing, weapon, groups(target), random);
        if (rolled.isEmpty()) return PlayerHit.NONE;
        VanillaMelee.Strike strike = rolled.get();
        if (strike.looting() > 0) brain.lootedBy(player, strike.looting());
        CombatWorld.DamageOutcome outcome = hit(player, from, target, strike.damage(), CombatWorld.DamageKind.MELEE, 0, strike.knockback(), true);
        if (outcome.status() != CombatWorld.DamageStatus.APPLIED) return new PlayerHit(outcome, rolled);
        world.critical(npc, strike.critical(), strike.magic());
        if (!outcome.killed()) afterStrike(player, target, strike);
        if (strike.sweep() > 0) sweep(player, from, target, strike, weapon);
        return new PlayerHit(outcome, rolled);
    }

    /** A sweep strikes every other combat NPC within a block of the struck body and three blocks of the player. */
    private void sweep(TargetRef player, WorldPosition from, CombatTarget struck, VanillaMelee.Strike strike, VanillaMelee.Weapon weapon) {
        Hitbox reach = struck.bounds().inflated(1, .25, 1);
        SpatialNpcIndex.Scan near = world.nearbyNpcs(struck.position(), 3, null, new SpatialNpcIndex.Budget(budgets.scanCells(), budgets.scanCandidates()));
        for (VirtualNpcState.Snapshot candidate : near.candidates()) {
            CombatBrain other = brains.get(candidate.npcId());
            if (other == null || candidate.npcId().equals(struck.ref().id()) || !candidate.active() || !reach.intersects(candidate.bounds())
                    || candidate.position().point().distance(from.point()) >= 3) continue;
            CombatTarget beside = view(other, candidate);
            if (strike.looting() > 0) other.lootedBy(player, strike.looting());
            CombatWorld.DamageOutcome outcome = hit(player, from, beside, VanillaMelee.swept(strike, weapon, groups(beside)), CombatWorld.DamageKind.MELEE, 0,
                    VanillaMelee.BASE_KNOCKBACK, true);
            if (outcome.status() == CombatWorld.DamageStatus.APPLIED && !outcome.killed()) afterStrike(player, beside, strike);
        }
    }

    /**
     * An explosion reached this NPC: the platform worked out the vanilla damage from the blast's power, distance and how
     * much of the body it can see. It counts as an {@code explosions} hit by {@code source} when a player or mob caused it.
     */
    public CombatWorld.DamageOutcome exploded(UUID npc, Optional<TargetRef> source, WorldPosition from, double amount) {
        CombatBrain brain = stopping ? null : brains.get(npc);
        Optional<VirtualNpcState.Snapshot> snapshot = world.npc(npc);
        CombatWorld.DamageOutcome none = new CombatWorld.DamageOutcome(CombatWorld.DamageStatus.NO_CHANGE, 0, false);
        if (brain == null || snapshot.isEmpty() || !snapshot.get().active() || !(amount > 0)) return none;
        CombatTarget target = view(brain, snapshot.get());
        if (source.isPresent()) {
            if (!allowed(source.get(), from, target)) return new CombatWorld.DamageOutcome(CombatWorld.DamageStatus.PROTECTED, 0, false);
            return strike(brain, source.get(), from, target, amount, VanillaMelee.BASE_KNOCKBACK, CombatWorld.DamageKind.EXPLOSION);
        }
        return environment(brain, HealthSettings.DamageSource.EXPLOSIONS, amount, true);
    }

    /**
     * A real player or mob hit this NPC outside a validated attack packet, as a mob drawn to the NPC hits its decoy.
     * The hit asks protection and the NPC's defense like any other.
     */
    public CombatWorld.DamageOutcome realHit(UUID npc, TargetRef attacker, WorldPosition from, double amount, double knockback, CombatWorld.DamageKind kind) {
        CombatBrain brain = stopping ? null : brains.get(npc);
        Optional<VirtualNpcState.Snapshot> snapshot = world.npc(npc);
        if (brain == null || snapshot.isEmpty() || !snapshot.get().active() || !(amount > 0))
            return new CombatWorld.DamageOutcome(CombatWorld.DamageStatus.NO_CHANGE, 0, false);
        return hit(attacker, from, view(brain, snapshot.get()), amount, kind, 0, knockback, true);
    }

    /** Whether a real projectile striking this NPC's body counts: it is alive here and takes projectiles. */
    public boolean shootable(UUID npc) {
        CombatBrain brain = stopping ? null : brains.get(npc);
        return brain != null && brain.state() != CombatState.DEAD && brain.settings().health().defense().takes(HealthSettings.DamageSource.PROJECTILES);
    }

    /**
     * A real projectile from a player or mob struck this NPC's body. It is a {@code projectiles} hit by the shooter, so
     * protection, the attacker permission and kill credit follow the shooter. A snowball or egg only pushes; a potion's
     * instant damage hurts and its instant health heals; a fireball sets an NPC that takes fire alight.
     */
    public CombatWorld.DamageOutcome shot(UUID npc, RealShot shot) {
        CombatBrain brain = stopping ? null : brains.get(npc);
        Optional<VirtualNpcState.Snapshot> snapshot = world.npc(npc);
        CombatWorld.DamageOutcome none = new CombatWorld.DamageOutcome(CombatWorld.DamageStatus.NO_CHANGE, 0, false);
        if (brain == null || snapshot.isEmpty() || !snapshot.get().active()) return none;
        CombatTarget target = view(brain, snapshot.get());
        if (!allowed(shot.shooter(), shot.from(), target)) return new CombatWorld.DamageOutcome(CombatWorld.DamageStatus.PROTECTED, 0, false);
        if (shot.potion().isPresent()) {
            CombatSettings.Effect effect = shot.potion().get();
            if (effect.id().equals("minecraft:instant_health")) {
                if (!brain.settings().health().defense().takes(HealthSettings.DamageSource.PROJECTILES)) return none;
                world.heal(npc, potency(4, effect.amplifier()));
                return none;
            }
            if (!effect.id().equals("minecraft:instant_damage")) return none;
            return strike(brain, shot.shooter(), shot.from(), target, potency(6, effect.amplifier()), 0, CombatWorld.DamageKind.PROJECTILE, CombatWorld.DamageCause.EFFECT);
        }
        if (shot.damage() <= 0) {
            if (!brain.settings().health().defense().accepts(shot.shooter().kind(), CombatWorld.DamageKind.PROJECTILE)) return none;
            push(brain, shot.from(), target, shot.knockback());
            brain.attacked(shot.shooter());
            return none;
        }
        CombatWorld.DamageOutcome outcome = strike(brain, shot.shooter(), shot.from(), target, shot.damage(), shot.knockback(), CombatWorld.DamageKind.PROJECTILE);
        if (outcome.status() == CombatWorld.DamageStatus.APPLIED && !outcome.killed()) hazards.ignite(npc, shot.igniteTicks());
        return outcome;
    }

    /** Damage from fire, lava or a fall, with no attacker. Falls are not reduced by armor. */
    public CombatWorld.DamageOutcome environment(UUID npc, HealthSettings.DamageSource source, double amount) {
        CombatBrain brain = stopping ? null : brains.get(npc);
        if (brain == null) return new CombatWorld.DamageOutcome(CombatWorld.DamageStatus.NO_CHANGE, 0, false);
        return environment(brain, source, amount, false);
    }
    CombatWorld.DamageOutcome environment(CombatBrain brain, HealthSettings.DamageSource source, double amount, boolean armored) {
        Optional<VirtualNpcState.Snapshot> snapshot = world.npc(brain.npc());
        double mitigated = snapshot.isPresent() && snapshot.get().active() ? brain.mitigateEnvironment(source, amount, armored) : 0;
        if (mitigated <= 0) return new CombatWorld.DamageOutcome(CombatWorld.DamageStatus.NO_CHANGE, 0, false);
        CombatWorld.DamageOutcome outcome = damageNpc(brain.npc(), null, CombatWorld.DamageCause.of(source), mitigated);
        if (outcome.status() != CombatWorld.DamageStatus.APPLIED) return outcome;
        count(brain.npc(), CombatStatistics.Counter.DAMAGE_TAKEN, outcome.applied());
        if (outcome.killed()) brain.die(snapshot.get().position(), null);
        else wake(brain);
        return outcome;
    }

    /** Applies this NPC's defense to a hit from outside the engine. Returns the amount to apply, or 0. */
    public double mitigateExternal(UUID npc, TargetRef attacker, WorldPosition from, double amount) {
        CombatBrain brain = stopping ? null : brains.get(npc);
        return brain == null ? amount : brain.mitigate(attacker, from, amount, resolve(attacker), CombatWorld.DamageKind.MELEE);
    }

    /** Reports a hit applied outside the engine, such as a controlled mob's. */
    public void externalHit(UUID npc, TargetRef attacker, VirtualNpcState.Snapshot after) {
        CombatBrain brain = stopping ? null : brains.get(npc);
        if (brain == null) return;
        fought(attacker, new TargetRef(TargetKind.NPC, npc));
        showHealth(brain, attacker);
        if (after.health() == 0) brain.die(after.position(), attacker);
        else brain.attacked(attacker);
    }

    private void indexGuard(CombatBrain brain) {
        TargetRef guarded = brain.guarded();
        if (guarded != null) guardians.computeIfAbsent(guarded, (TargetRef key) -> new ArrayList<>()).add(brain);
    }
    private void unindexGuard(CombatBrain brain) {
        TargetRef guarded = brain.guarded();
        if (guarded == null) return;
        List<CombatBrain> list = guardians.get(guarded);
        if (list == null) return;
        list.remove(brain);
        if (list.isEmpty()) guardians.remove(guarded);
    }

    @Override public Result engage(UUID npc) {
        return control(npc, (CombatBrain brain) -> {
            brain.engage();
            return new Result(CombatOperations.Status.APPLIED, "Combat engaged");
        });
    }
    @Override public Result disengage(UUID npc) {
        return control(npc, (CombatBrain brain) -> {
            brain.disengage();
            removeHelpers(npc);
            return new Result(CombatOperations.Status.APPLIED, "Combat disengaged");
        });
    }
    @Override public Result target(UUID npc, TargetRef target) {
        return control(npc, (CombatBrain brain) -> {
            Optional<VirtualNpcState.Snapshot> self = world.npc(npc);
            Optional<CombatTarget> seen = target.id().equals(npc) ? Optional.empty() : resolve(target);
            if (self.isEmpty() || seen.isEmpty() || !seen.get().position().world().equals(self.get().position().world()))
                return new Result(CombatOperations.Status.INVALID_TARGET, "Target is not available in this NPC's world");
            brain.force(target);
            return new Result(CombatOperations.Status.APPLIED, "Target set");
        });
    }
    @Override public Result release(UUID npc) {
        return control(npc, (CombatBrain brain) -> {
            brain.release();
            return new Result(CombatOperations.Status.APPLIED, "Target released");
        });
    }
    @Override public Result guard(UUID npc, Optional<TargetRef> guarded) {
        return control(npc, (CombatBrain brain) -> {
            if (guarded.isPresent() && (guarded.get().id().equals(npc) || resolve(guarded.get()).isEmpty()))
                return new Result(CombatOperations.Status.INVALID_TARGET, "Guarded participant is not available");
            unindexGuard(brain);
            brain.guard(guarded.orElse(null));
            indexGuard(brain);
            return new Result(CombatOperations.Status.APPLIED, guarded.isPresent() ? "Guarding" : "Guard cleared");
        });
    }
    /** Brings a dead NPC back at once at its next respawn point, or heals a living one fully. */
    public Result revive(UUID npc) {
        if (closed || stopping) return new Result(CombatOperations.Status.UNAVAILABLE, "Combat is shutting down");
        CombatBrain brain = brains.get(npc);
        if (brain == null) return new Result(CombatOperations.Status.NOT_COMBATANT, "NPC has no health or combat settings running");
        if (!brain.revive()) return new Result(CombatOperations.Status.UNAVAILABLE, "No respawn point is loaded");
        wake(brain);
        return new Result(CombatOperations.Status.APPLIED, "Revived");
    }

    private interface Control { Result apply(CombatBrain brain); }
    private Result control(UUID npc, Control control) {
        if (closed || stopping) return new Result(CombatOperations.Status.UNAVAILABLE, "Combat is shutting down");
        CombatBrain brain = brains.get(npc);
        if (brain == null) return new Result(CombatOperations.Status.NOT_COMBATANT, "NPC has no enabled combat");
        if (brain.state() == CombatState.DEAD) return new Result(CombatOperations.Status.DEAD, "NPC is dead");
        Result result = control.apply(brain);
        wake(brain);
        return result;
    }

    /** Removes every helper and ends all combat. Safe to call twice. */
    @Override public void close() {
        if (closed) return;
        closed = true;
        for (UUID helper : helpers.retireAll()) world.removeHelper(helper);
        for (CombatBrain brain : List.copyOf(brains.values())) {
            // A permadeath still waiting for its fall to play is recorded now; drainPermadeaths still returns it.
            if (brain.permadeathPending()) requestPermadeath(brain.npc());
            brain.retire();
        }
        brains.clear();
        squads.clear();
        guardians.clear();
        watchers.clear();
        hazards.clear();
        potions.clear();
        fights.clear();
        chats.clear();
        schedule.clear();
        waiting.clear();
        active = 0;
    }

    /** Whether the line from a shooter to a target crosses this body. */
    static boolean crosses(Hitbox body, Vec3 from, Vec3 to) {
        double length = from.distance(to);
        return length > .0001 && body.rayDistance(from, to.subtract(from), length).isPresent();
    }
}

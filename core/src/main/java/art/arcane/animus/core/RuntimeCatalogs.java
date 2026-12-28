package art.arcane.animus.core;

import art.arcane.animus.core.metrics.AnimusMetrics;
import art.arcane.animus.core.metrics.Subsystem;
import art.arcane.animus.core.command.BehaviorCommands;
import art.arcane.animus.core.command.CommandActor;
import art.arcane.animus.core.editor.DocumentKind;
import art.arcane.animus.core.rig.RigCatalog;
import java.io.IOException;
import java.util.ArrayList;
import java.util.List;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CompletionException;
import java.util.function.Consumer;
import java.util.function.Supplier;

/**
 * The catalog reloads every platform shares: NPCs, behaviors, shops and chest GUIs, holograms and menus, quests and rigs, each
 * only when a change touched its kind. Subsystems reuse the current file-lane admission when possible.
 */
public final class RuntimeCatalogs implements CatalogReloads {
    /**
     * @param refresh asks the NPC runtime to pick up changed definitions, on any thread
     * @param shops reloads shops and chest GUIs; completes once the new catalog is live
     * @param holograms reloads holograms, menus and text animations; completes once the new catalog is live
     * @param quests reloads quests; completes once the new catalog is live
     */
    public record Parts(AnimusRuntime runtime, Runnable refresh, Supplier<BehaviorCommands> behaviors, Supplier<CompletableFuture<List<String>>> shops,
                        Supplier<CompletableFuture<List<String>>> holograms, Supplier<CompletableFuture<List<String>>> quests, Consumer<String> log) {
        public Parts {
            Objects.requireNonNull(runtime); Objects.requireNonNull(refresh); Objects.requireNonNull(behaviors);
            Objects.requireNonNull(shops); Objects.requireNonNull(holograms); Objects.requireNonNull(quests); Objects.requireNonNull(log);
        }
    }

    /** How a reported NPC reload failure begins; a hotload refuses its NPC edits with it, since none of them applied. */
    public static final String NPC_RELOAD_FAILED = "NPC reload failed: ";
    private enum Group {
        NPCS(NPC_RELOAD_FAILED, DocumentKind.NPC, DocumentKind.SKIN, DocumentKind.ROUTE, DocumentKind.RECORDING, DocumentKind.GROUP),
        BEHAVIORS("Behavior reload failed: ", DocumentKind.BEHAVIOR, DocumentKind.PACK, DocumentKind.SERVER_BEHAVIORS),
        SHOPS("Shop and GUI reload failed: ", DocumentKind.SHOP, DocumentKind.INVENTORY),
        HOLOGRAMS("Hologram and menu reload failed: ", DocumentKind.MENU, DocumentKind.HOLOGRAM, DocumentKind.TEXT_ANIMATION, DocumentKind.PRESETS),
        QUESTS("Quest reload failed: ", DocumentKind.QUEST),
        RIGS("Rig reload failed: ", DocumentKind.RIG, DocumentKind.ANIMATION);

        private final String failure;
        private final Set<DocumentKind> kinds;

        Group(String failure, DocumentKind... kinds) { this.failure = failure; this.kinds = Set.of(kinds); }
        boolean touched(CatalogChange change) { return change.kinds().stream().anyMatch(kinds::contains); }
    }
    private final Parts parts;

    public RuntimeCatalogs(Parts parts) { this.parts = Objects.requireNonNull(parts); }

    @Override public void reload(CatalogChange change, Consumer<String> reported) { reloaded(change, reported); }

    @Override public CompletableFuture<Void> reloaded(CatalogChange change, Consumer<String> reported) {
        AnimusMetrics metrics = AnimusMetrics.current();
        long started = metrics.start();
        try { return apply(change, reported); }
        finally { metrics.stop(Subsystem.HOTLOAD, started); }
    }

    private CompletableFuture<Void> apply(CatalogChange change, Consumer<String> reported) {
        List<CompletableFuture<List<String>>> queued = new ArrayList<>();
        if (Group.NPCS.touched(change)) {
            try {
                List<String> problems = change.rollback() ? parts.runtime().npcs().reloadAfterRollback() : parts.runtime().npcs().reload();
                problems.stream().limit(8).forEach((String problem) -> parts.log().accept("Catalog reload: NPC file refused: " + problem));
                problems.forEach(reported);
            } catch (IOException | RuntimeException failure) {
                String problem = NPC_RELOAD_FAILED + (failure instanceof IOException ? failure.getMessage() : AnimusLog.cause(failure));
                parts.log().accept("Catalog reload: " + problem);
                reported.accept(problem);
            }
            parts.refresh().run();
        }
        if (Group.BEHAVIORS.touched(change) || !change.removedBehaviors().isEmpty()) {
            BehaviorCommands behaviors = parts.behaviors().get();
            if (behaviors != null) queued.add(reload(Group.BEHAVIORS, () -> behaviors.reload(console(), change.removedBehaviors())));
        }
        if (Group.SHOPS.touched(change)) queued.add(reload(Group.SHOPS, parts.shops()));
        if (Group.HOLOGRAMS.touched(change)) queued.add(reload(Group.HOLOGRAMS, parts.holograms()));
        if (Group.QUESTS.touched(change)) queued.add(reload(Group.QUESTS, parts.quests()));
        if (Group.RIGS.touched(change)) {
            try {
                RigCatalog rigs = parts.runtime().rigs().reload();
                if (!rigs.problems().isEmpty()) parts.log().accept("Catalog reload: " + rigs.problems().size() + " rig problems; see /animus rigs problems");
                rigs.problems().forEach(reported);
                parts.refresh().run();
            } catch (RuntimeException | LinkageError failure) { reported.accept(failed(Group.RIGS, failure)); }
        }
        return CompletableFuture.allOf(queued.toArray(CompletableFuture<?>[]::new)).thenRun(() -> {
            for (CompletableFuture<List<String>> reload : queued) reload.join().forEach(reported);
        });
    }

    private CompletableFuture<List<String>> reload(Group group, Supplier<CompletableFuture<List<String>>> start) {
        try {
            return start.get().handle((List<String> problems, Throwable failure) -> {
                if (failure != null) return List.of(failed(group, failure));
                return problems.stream().map((String problem) -> problem.startsWith("catalog: ")
                        ? group.failure + problem.substring("catalog: ".length()) : problem).toList();
            });
        } catch (RuntimeException | LinkageError failure) {
            return CompletableFuture.completedFuture(List.of(failed(group, failure)));
        }
    }

    private String failed(Group group, Throwable failure) {
        Throwable cause = failure instanceof CompletionException && failure.getCause() != null ? failure.getCause() : failure;
        String problem = group.failure + AnimusLog.cause(cause);
        parts.log().accept("Catalog reload: " + problem);
        return problem;
    }

    /** Diagnostic for this exact file, or for a reload that failed for its whole catalog. */
    public static Optional<String> refusal(DocumentKind kind, String path, List<String> problems) {
        for (String problem : problems) {
            if (problem.startsWith(path + ": ")) return Optional.of(problem.substring(path.length() + 2));
            if (problem.startsWith(path + " ")) return Optional.of(problem.substring(path.length() + 1));
            int named = problem.indexOf(" " + path + ": ");
            if (named >= 0) return Optional.of(problem.substring(named + path.length() + 3));
        }
        for (Group group : Group.values()) if (group.kinds.contains(kind))
            return problems.stream().filter((String problem) -> problem.startsWith(group.failure)).findFirst();
        return Optional.empty();
    }

    /** Reports behavior reload lines to the server log. */
    private CommandActor console() {
        return new CommandActor() {
            @Override public boolean permitted(String node) { return true; }
            @Override public void tell(String message) { parts.log().accept("Catalog reload: " + message); }
            @Override public Optional<UUID> player() { return Optional.empty(); }
            @Override public boolean console() { return true; }
            @Override public boolean reply(Runnable action) { action.run(); return true; }
        };
    }
}

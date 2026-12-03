package art.arcane.animus.core.editor;

import art.arcane.animus.core.behavior.catalog.BehaviorPath;
import art.arcane.animus.core.owner.ActingPlayer;
import art.arcane.animus.core.storage.DocumentStore;
import com.google.gson.JsonElement;
import com.google.gson.JsonParseException;
import com.google.gson.JsonParser;
import java.io.IOException;
import java.util.HashSet;
import java.util.List;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import java.util.function.Supplier;

/**
 * The web editor's {@code apply:commands} rule for behaviors a player saves in game, as the commit check: a behavior
 * {@link EditorCommandGuard} says needs the scope is written only by a player holding {@link EditorCommands#COMMANDS_PERMISSION}.
 * Work no player started, such as the console, is not held to it.
 */
public final class InGameCommandGuard implements DocumentStore.CommitCheck {
    private final Supplier<Set<String>> privileged;
    private final Supplier<Set<String>> rawTextBehaviors;

    /** {@code privileged}: the registry's privileged capability keys; {@code rawTextBehaviors}: {@code [behaviors.actions] rawTextBehaviors}. */
    public InGameCommandGuard(Supplier<Set<String>> privileged, Supplier<Set<String>> rawTextBehaviors) {
        this.privileged = Objects.requireNonNull(privileged); this.rawTextBehaviors = Objects.requireNonNull(rawTextBehaviors);
    }

    @Override public void check(List<DocumentStore.Change> changes) throws IOException {
        Optional<ActingPlayer.Actor> actor = ActingPlayer.current();
        if (actor.isEmpty() || actor.get().commands()) return;
        EditorCommandGuard.Rules rules = null;
        for (DocumentStore.Change change : changes) {
            if (change.content() == null || !change.path().startsWith("behaviors/") && !change.path().startsWith("packs/")) continue;
            String id;
            try { id = BehaviorPath.idFor(change.path()); }
            catch (IllegalArgumentException notABehavior) { continue; }
            JsonElement source;
            try { source = JsonParser.parseString(change.content()); }
            catch (JsonParseException unreadable) { continue; }
            if (rules == null) {
                Set<String> keys = new HashSet<>(privileged.get());
                keys.add(EditorCommandGuard.COMMAND);
                rules = new EditorCommandGuard.Rules(keys, rawTextBehaviors.get(), (DocumentKind kind, String other) -> Optional.empty());
            }
            Optional<String> why = EditorCommandGuard.needsCommands(DocumentKind.BEHAVIOR, id, source, rules);
            if (why.isPresent()) throw new IOException("Behavior " + id + " " + why.get() + "; changing it needs " + EditorCommands.COMMANDS_PERMISSION + " or the console");
        }
    }
}

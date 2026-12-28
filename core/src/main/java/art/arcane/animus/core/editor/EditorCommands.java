package art.arcane.animus.core.editor;

import art.arcane.animus.core.command.CommandActor;
import art.arcane.animus.core.command.PermissionNodes;
import art.arcane.animus.core.schedule.ScheduleSettings;
import art.arcane.animus.core.text.ChatLine;
import art.arcane.animus.core.text.Palette;
import art.arcane.volmlib.util.editor.EditorTokens;
import art.arcane.volmlib.util.editor.service.EditorContext;
import art.arcane.volmlib.util.editor.service.EditorGrants;
import art.arcane.volmlib.util.editor.service.EditorScopes;
import art.arcane.volmlib.util.editor.service.EditorService;
import com.google.gson.JsonObject;
import java.io.IOException;
import java.util.ArrayList;
import java.util.List;
import java.util.Objects;
import java.util.Optional;
import java.util.concurrent.Executor;
import java.util.concurrent.RejectedExecutionException;
import java.util.function.Supplier;

/**
 * {@code /animus editor pair|tokens|revoke|status}, the same on every platform. {@code pair} takes the keyed options
 * {@code label=}, {@code scopes=a,b}, {@code folders=a,b} and {@code expires=7d} (also {@code h} and {@code m}). File work
 * runs on the shared file lane; replies go back on the actor's owner.
 */
public final class EditorCommands {
    /** Lets a player pair {@code apply:commands}; the console always may. */
    public static final String COMMANDS_PERMISSION = PermissionNodes.EDITOR_COMMANDS;
    private static final EditorGrants<EditorScope> GRANTS = new EditorGrants<>(AnimusEditor.SPEC);
    private final Supplier<AnimusEditor> editor;
    private final Executor files;

    public EditorCommands(Supplier<AnimusEditor> editor, Executor files) {
        this.editor = Objects.requireNonNull(editor);
        this.files = Objects.requireNonNull(files);
    }

    /** A player gets the headline with the full status in a hover; the console gets the full status. */
    public void status(CommandActor actor) {
        AnimusEditor running = running(actor);
        if (running == null) return;
        if (actor.console()) running.status().forEach(actor::tell);
        else actor.rich(ChatLine.reply(running.headline()).details("Details", running.status()));
    }

    /** A single-use pairing link. Blank options take their defaults. */
    public void pair(CommandActor actor, String label, String scopes, String folders, String expires) {
        AnimusEditor running = running(actor);
        if (running == null) return;
        EditorTokens.Grant<EditorScope> grant;
        try { grant = grant(actor, new EditorGrants.Options(label, scopes, folders, expires), running.settings().tokenDays()); }
        catch (IllegalArgumentException invalid) { actor.tell(Palette.error(invalid.getMessage())); return; }
        boolean nearby = actor.local();
        work(actor, () -> reply(actor, running.pair(grant, nearby), grant));
    }

    static EditorTokens.Grant<EditorScope> grant(CommandActor actor, EditorGrants.Options options, int tokenDays) {
        return GRANTS.grant(actor.console() ? Optional.empty() : actor.player(), mayRunCommands(actor), actor.grantedBy(COMMANDS_PERMISSION), options, tokenDays);
    }

    /**
     * One line for a player: the link to open or copy, and [Revoke], which also cancels a link not opened yet. The console
     * gets the link and a second line with the scopes, folders and lifetime.
     */
    static List<ChatLine> reply(CommandActor actor, EditorService.Link<EditorScope> link, EditorTokens.Grant<EditorScope> grant) {
        String token = link.pairing().tokenId();
        ChatLine ready = ChatLine.success("Link ready. Open it within " + EditorTokens.PAIRING_LIFETIME.toMinutes() + " minutes")
                .open("Open editor", link.url(), "Open in your browser").copy("[Copy]", link.url(), "Copy the link");
        if (!actor.console()) return List.of(ready.suggest("Revoke", "/animus editor revoke " + token, "Cancel this link, or end the editor it paired"));
        return List.of(ready, ChatLine.reply("Scopes " + String.join(" ", EditorScopes.wireNames(grant.scopes()))
                + (grant.folders().isEmpty() ? "" : " for folders " + String.join(",", grant.folders()))
                + "; ends after " + EditorGrants.describe(grant.lifetime()) + " unused; token " + token));
    }

    /** One line per token, its id first: label, scopes, folders, expiry, last use, client and open streams. */
    public Optional<List<String>> tokens(CommandActor actor) {
        AnimusEditor running = running(actor);
        if (running == null) return Optional.empty();
        Optional<EditorContext<EditorScope>> open = running.context();
        if (open.isEmpty()) { actor.tell(Palette.error("Editor disabled; set [editor] enabled = true in config.toml")); return Optional.empty(); }
        return Optional.of(open.get().tokens().list().stream()
                .map((EditorTokens.Token<EditorScope> token) -> token.id() + " | " + GRANTS.describe(token, open.get().streams().open(token.id()))).toList());
    }

    /** {@code target} is a token id or {@code all}. */
    public void revoke(CommandActor actor, String target) {
        AnimusEditor running = running(actor);
        if (running == null) return;
        work(actor, () -> {
            List<String> revoked = running.revoke(target);
            return List.of(revoked.isEmpty() ? ChatLine.error("No token " + target) : ChatLine.success("Revoked " + revoked.size() + " token" + (revoked.size() == 1 ? "" : "s")
                    + "; their connections and previews closed"));
        });
    }

    /** The editor listener for {@code /animus status}: its bound address, {@code off}, or why it is not bound. */
    public String listenerState() {
        AnimusEditor running = editor.get();
        return running == null ? "off" : running.listenerState();
    }

    /** {@code all} and the ids of tokens and open links, for completion. */
    public List<String> revocable() {
        List<String> options = new ArrayList<>(List.of("all"));
        context().ifPresent((EditorContext<EditorScope> open) -> {
            open.tokens().list().forEach((EditorTokens.Token<EditorScope> token) -> options.add(token.id()));
            open.tokens().openPairings().forEach((EditorTokens.Open<EditorScope> link) -> options.add(link.tokenId()));
        });
        return options;
    }

    /** How many browsers are paired. */
    public int paired() { return context().map((EditorContext<EditorScope> open) -> open.tokens().list().size()).orElse(0); }

    private Optional<EditorContext<EditorScope>> context() { return Optional.ofNullable(editor.get()).flatMap(AnimusEditor::context); }

    /** The editor, for the console and for players who typed the command themselves. A pairing ends with its player's permission, and nobody else has one. */
    private AnimusEditor running(CommandActor actor) {
        if (!actor.console() && !actor.typed()) { actor.tell(Palette.error("Use the local console or a player")); return null; }
        AnimusEditor running = editor.get();
        if (running == null) actor.tell(Palette.error("Editor not running; set [editor] enabled = true in config.toml, which applies when the file is saved"));
        return running;
    }

    @FunctionalInterface private interface Work { List<ChatLine> run() throws IOException; }

    private void work(CommandActor actor, Work work) {
        try {
            files.execute(() -> {
                List<ChatLine> lines;
                try { lines = work.run(); }
                catch (IOException | RuntimeException failure) { lines = List.of(ChatLine.error("Editor: " + failure.getMessage())); }
                List<ChatLine> reply = lines;
                actor.reply(() -> reply.forEach(actor::rich));
            });
        } catch (RejectedExecutionException full) { actor.tell(Palette.error(CommandActor.BUSY)); }
    }

    private static boolean mayRunCommands(CommandActor actor) { return actor.console() || actor.permitted(COMMANDS_PERMISSION); }

    /** What a refusal of {@link #mayRunCommands} names. */
    private static String needed(CommandActor actor) { return actor.grantedBy(COMMANDS_PERMISSION) + " or the console"; }

    /**
     * Why an in-game {@code import citizens apply} may not run, or empty when it may. An import whose behaviors or shops run
     * commands adds their namespaces ({@code grants}) to the command allow-list, so it needs {@link #COMMANDS_PERMISSION}
     * as the editor's {@code apply:commands} does; the console may always.
     */
    public static Optional<String> applyRefusal(CommandActor actor, List<String> grants) {
        if (grants.isEmpty() || mayRunCommands(actor)) return Optional.empty();
        return Optional.of("This import runs console commands as it did before, so apply adds " + String.join(", ", grants)
                + " to [behaviors.actions] commandNamespaces; that needs " + needed(actor));
    }

    /**
     * Why {@code /animus edit} may not save {@code document}, or empty when it may. Schedule arrival commands run from the
     * console, so an NPC that has any needs {@link #COMMANDS_PERMISSION} in game, as the editor's {@code apply:commands} does.
     */
    public static Optional<String> scheduleRefusal(CommandActor actor, JsonObject document) {
        if (mayRunCommands(actor) || !ScheduleSettings.runsCommands(document)) return Optional.empty();
        return Optional.of("Its schedule runs console commands on arrival; changing it needs " + needed(actor));
    }

    /** Releasing a held imported behavior that runs console commands needs {@link #COMMANDS_PERMISSION} in game; the console may always. */
    public static Optional<String> releaseRefusal(CommandActor actor, boolean runsCommands) {
        if (!runsCommands || mayRunCommands(actor)) return Optional.empty();
        return Optional.of("This behavior runs console commands; releasing it needs " + needed(actor));
    }
}

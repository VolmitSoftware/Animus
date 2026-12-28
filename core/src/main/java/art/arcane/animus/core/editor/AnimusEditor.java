package art.arcane.animus.core.editor;

import art.arcane.animus.core.AnimusRuntime;
import art.arcane.animus.core.BuildIdentity;
import art.arcane.animus.core.command.PermissionNodes;
import art.arcane.animus.core.config.EditorRelaySettings;
import art.arcane.animus.core.config.EditorSettings;
import art.arcane.animus.core.config.PluginSettings;
import art.arcane.animus.core.storage.DocumentStore;
import art.arcane.animus.core.storage.NpcPaths;
import art.arcane.volmlib.util.editor.DurableWrite;
import art.arcane.volmlib.util.editor.EditorProduct;
import art.arcane.volmlib.util.editor.EditorTokens;
import art.arcane.volmlib.util.editor.service.EditorContext;
import art.arcane.volmlib.util.editor.service.EditorFolders;
import art.arcane.volmlib.util.editor.service.EditorHost.Admin;
import art.arcane.volmlib.util.editor.service.EditorPermissions;
import art.arcane.volmlib.util.editor.service.EditorScopes;
import art.arcane.volmlib.util.editor.service.EditorService;
import art.arcane.volmlib.util.editor.service.EditorServiceSettings;
import art.arcane.volmlib.util.editor.service.EditorSettingNames;
import art.arcane.volmlib.util.editor.service.EditorSpec;
import art.arcane.volmlib.util.editor.service.EditorWays;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.time.Clock;
import java.util.ArrayList;
import java.util.List;
import java.util.Objects;
import java.util.Optional;
import java.util.UUID;
import java.util.concurrent.Executor;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.RejectedExecutionException;
import java.util.function.Consumer;
import java.util.regex.Pattern;

/**
 * The web editor on one server: Animus's names, settings and endpoints on the shared {@link EditorService}. Platforms create
 * one after the runtime starts, pass it to {@link EditorCommands}, and close it before the runtime. A hotload of
 * {@code [editor]} applies live.
 */
public final class AnimusEditor implements AutoCloseable {
    public static final EditorSpec<EditorScope> SPEC = new EditorSpec<>(new EditorProduct("Animus", "anm_", "ANM1.", "/animus editor pair"), "state/editor",
            new EditorScopes<>(List.of(EditorScope.values()), EditorScope.READ, EditorScope.APPLY_COMMANDS),
            new EditorPermissions(PermissionNodes.EDITOR_PAIR, PermissionNodes.EDITOR_COMMANDS), EditorSettingNames.toml("config.toml", "editor"),
            new EditorFolders("folders", "folder names", "town or town/market", Pattern.compile(NpcPaths.FOLDER)));
    /** Uploads reach the server as one base64 string at this route; it and the routes under it may send {@code importBodyBytes}. */
    private static final String UPLOADS = "/v1/imports";
    private static final String FAILED = "listener failed: ";
    /** As text, so the hotload watcher hears of the write before and after the move and never takes it for a hand edit. */
    static final DurableWrite WRITE = (Path file, byte[] content) -> DocumentStore.atomic(file, new String(content, StandardCharsets.UTF_8));

    private final AnimusRuntime runtime;
    private final EditorHost host;
    private final Consumer<String> warn;
    private final EditorService<EditorScope> service;
    private volatile EditorSettings settings;
    private volatile AnimusEditorModule module;
    /** Off the file lane that hears a hotload, since closing a relay waits for its last frames. */
    private final ExecutorService restarts = Executors.newSingleThreadExecutor(Thread.ofPlatform().daemon().name(SPEC.product().thread("settings")).factory());
    private final AutoCloseable settingsListener;

    public AnimusEditor(AnimusRuntime runtime, EditorHost host, Consumer<String> log, Consumer<String> warn) {
        this(runtime, host, log, warn, Clock.systemUTC(), Optional.empty());
    }

    AnimusEditor(AnimusRuntime runtime, EditorHost host, Consumer<String> log, Consumer<String> warn, Clock clock, Optional<EditorWays> ways) {
        this.runtime = Objects.requireNonNull(runtime);
        this.host = Objects.requireNonNull(host);
        this.warn = Objects.requireNonNull(warn);
        settings = runtime.editorSettings();
        Path data = runtime.environment().dataDirectory();
        LinkHost link = new LinkHost(host, runtime.environment().minecraftVersion(), log, warn);
        service = new EditorService<>(SPEC, data, link, shared(settings, runtime.editorRelaySettings()), WRITE, (EditorContext<EditorScope> context) -> {
            AnimusEditorModule opened = AnimusEditorModule.open(runtime, host, () -> settings, log, context);
            module = opened;
            return opened;
        }, clock, ways.orElseGet(() -> EditorWays.real(SPEC.product(), data, link)));
        settingsListener = runtime.onSettings(this::hotloaded);
    }

    /** Opens the editor's state, and both ways in when somebody is still paired. */
    public void start() throws IOException {
        service.start();
        String problem = problem();
        // The service itself warned of a listener that could not open.
        if (!problem.isEmpty() && !service.listenerFailed()) warn.accept("Editor " + problem);
    }

    /** {@code [editor]} as the shared service takes it. */
    static EditorServiceSettings shared(EditorSettings editor, EditorRelaySettings relay) {
        return new EditorServiceSettings(editor.enabled(), editor.serverName(), editor.editorUrl(), editor.listenerEnabled(), editor.listenAddress(), editor.port(), editor.advertisedUrl(),
                editor.trustedProxies(), editor.tlsCertificate(), editor.tlsPrivateKey(),
                editor.allowedOrigins().stream().map((String origin) -> EditorServiceSettings.origin(origin).orElse(origin)).toList(), editor.tokenDays(), editor.requestBodyBytes(),
                editor.concurrentRequestsPerToken(), editor.requestsPerSecond(), editor.pairAttemptsPerMinute(), editor.openConnections(), editor.eventFramesPerSecond(),
                relay.enabled(), relay.url(), relay.reconnectMinSeconds(), relay.reconnectMaxSeconds(), relay.frameBytes(), relay.concurrentRequests())
                .withUploads(UPLOADS, editor.importBodyBytes());
    }

    private void hotloaded(PluginSettings next) {
        try { restarts.execute(() -> apply(next)); }
        catch (RejectedExecutionException closed) { /* The editor is closing. */ }
    }

    private void apply(PluginSettings next) {
        settings = next.editor();
        try {
            if (service.context().isPresent()) module.hotload(next.editor());
            service.settings(shared(next.editor(), next.relay()));
        } catch (IOException | RuntimeException failure) { warn.accept("Editor settings could not be applied: " + failure.getMessage()); }
    }

    /** The open editor, empty while disabled, failed or stopped. */
    public Optional<EditorContext<EditorScope>> context() { return service.context(); }

    public EditorSettings settings() { return settings; }

    /** What grants a permission node on this platform. */
    public String grantedBy(String node) { return host.grantedBy(node); }

    /**
     * A pairing link for the pair command. {@code nearby}: the sender sits at this computer.
     *
     * @throws IOException with the text to show the sender
     */
    public EditorService.Link<EditorScope> pair(EditorTokens.Grant<EditorScope> grant, boolean nearby) throws IOException {
        EditorService.Link<EditorScope> link = service.pair(grant, nearby);
        command("pair-issued", link.pairing().tokenId(), grant.admin(), "issued");
        return link;
    }

    /** Revokes one token or link, or {@code all}, and returns the ids. */
    public List<String> revoke(String idOrAll) throws IOException {
        List<EditorTokens.Open<EditorScope>> links = context().map((EditorContext<EditorScope> open) -> open.tokens().openPairings()).orElse(List.of());
        List<String> ids = service.revoke(idOrAll);
        // Tokens reach the audit through EditorPairingReports; a link nobody opened is written here.
        for (EditorTokens.Open<EditorScope> link : links)
            if (ids.contains(link.tokenId())) command("revoke", link.tokenId(), link.grant().admin(), "revoked by command");
        return ids;
    }

    private void command(String event, String tokenId, Optional<UUID> admin, String result) {
        AnimusEditorModule open = module;
        if (open != null) open.audit(new EditorAudit.Entry(event, Optional.of(tokenId), admin, EditorPairingReports.SERVER, "command", List.of(), result));
    }

    /** Two lines: state with listener, relay and counts; then the fingerprint and the first problem. */
    public List<String> status() {
        List<String> lines = new ArrayList<>(service.status());
        AnimusEditorModule open = module;
        if (service.context().isPresent() && open != null) lines.set(0, lines.getFirst() + " | " + open.parts().previews().count() + " previews");
        String problem = problem();
        if (service.problem().isEmpty() && !problem.isEmpty()) lines.set(lines.size() - 1, lines.getLast() + " | " + problem);
        return List.copyOf(lines);
    }

    /** The short form of {@link #status} for chat. */
    public String headline() { return service.headline(); }

    /** What keeps the editor from working fully, or empty. */
    public String problem() {
        String problem = service.problem();
        return problem.isEmpty() && service.context().isPresent() && host.previews().isEmpty() ? "previews unavailable: " + host.previewsUnavailable() : problem;
    }

    /** Open editor event streams, for diagnostics. */
    public int eventStreams() { return context().map((EditorContext<EditorScope> open) -> open.streams().open()).orElse(0); }

    /** The listener should run now but could not open. */
    public boolean listenerFailed() { return service.listenerFailed(); }

    /** The address the listener is bound to, {@code off}, why it is not bound, or that nobody paired yet. */
    public String listenerState() {
        if (service.context().isEmpty() || !settings.listenerEnabled()) return "off";
        if (service.listenerPort() >= 0) return settings.listenAddress() + ":" + service.listenerPort();
        if (!service.listenerFailed()) return "waits for the first pairing";
        String problem = service.problem();
        return "not bound" + (problem.startsWith(FAILED) ? ": " + problem.substring(FAILED.length()) : "");
    }

    /** How the editor is reached, for the enable line. */
    public String reach() {
        if (service.context().isEmpty()) return "off";
        boolean relay = service.settings().relayEnabled(), listener = service.listenerPort() >= 0;
        if (listener) return ":" + service.listenerPort() + (relay ? " + relay" : "");
        if (!relay && (!settings.listenerEnabled() || service.listenerFailed())) return "unreachable";
        EditorTokens<EditorScope> tokens = context().orElseThrow().tokens();
        return tokens.list().isEmpty() && tokens.openPairings().isEmpty() ? "waits for the first pairing" : "relay";
    }

    @Override public void close() {
        try { settingsListener.close(); }
        catch (Exception ignored) { /* Removing a listener from a list does not fail. */ }
        restarts.shutdownNow();
        service.close();
    }

    /** What the shared service asks of the server, from the host every endpoint uses. */
    record LinkHost(EditorHost host, String minecraftVersion, Consumer<String> logged, Consumer<String> warned) implements art.arcane.volmlib.util.editor.service.EditorHost {
        LinkHost {
            Objects.requireNonNull(host);
            Objects.requireNonNull(minecraftVersion);
            Objects.requireNonNull(logged);
            Objects.requireNonNull(warned);
        }

        @Override public String platform() { return host.platform(); }

        @Override public String version() { return BuildIdentity.VERSION; }

        @Override public String serverName() { return host.serverName(); }

        @Override public String playerName(UUID player) { return host.playerName(player).filter((String name) -> !name.isBlank()).orElse(player.toString().substring(0, 8)); }

        @Override public void log(String line) { logged.accept(line); }

        @Override public void warn(String line) { warned.accept(line); }

        /** The pair command asks for {@code animus.admin} beside its own node, so a pairing ends with either. */
        @Override public void permission(UUID player, String node, Consumer<Admin> result) {
            host.permission(player, node, (Admin own) -> {
                if (own != Admin.ADMIN || !PermissionNodes.EVERY_NPC.contains(node)) result.accept(own);
                else host.permission(player, PermissionNodes.ADMIN, result);
            });
        }

        @Override public String grantedBy(String node) { return host.grantedBy(node); }

        @Override public Optional<Executor> files() { return Optional.of(host.files()); }

        /** Pairings are announced through {@link EditorNotices}. */
        @Override public void notice(Optional<UUID> player, String line) {}
    }
}

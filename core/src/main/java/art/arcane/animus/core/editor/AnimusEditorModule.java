package art.arcane.animus.core.editor;

import art.arcane.animus.core.AnimusLog;
import art.arcane.animus.core.AnimusRuntime;
import art.arcane.animus.core.config.EditorNotifySettings;
import art.arcane.animus.core.config.EditorSettings;
import art.arcane.animus.core.metrics.AnimusMetrics;
import art.arcane.animus.core.metrics.Subsystem;
import art.arcane.animus.core.migration.CitizensDropIn;
import art.arcane.animus.core.npc.NpcDefinition;
import art.arcane.animus.core.npc.NpcRepository;
import art.arcane.animus.core.storage.JsonDocuments;
import art.arcane.animus.core.storage.NpcPaths;
import art.arcane.volmlib.util.editor.EditorTokens;
import art.arcane.volmlib.util.editor.service.EditorContext;
import art.arcane.volmlib.util.editor.service.EditorError;
import art.arcane.volmlib.util.editor.service.EditorModule;
import art.arcane.volmlib.util.editor.service.EditorReplies;
import art.arcane.volmlib.util.editor.service.EditorReports;
import art.arcane.volmlib.util.editor.service.EditorRoute;
import art.arcane.volmlib.util.editor.service.EditorServiceSettings;
import art.arcane.volmlib.util.editor.service.EditorStreams;
import art.arcane.volmlib.util.editor.service.EditorWarnings;
import art.arcane.volmlib.util.editor.transport.EditorRequest;
import art.arcane.volmlib.util.editor.transport.EditorResponse;
import com.google.gson.JsonArray;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.ArrayList;
import java.util.Collection;
import java.util.EnumSet;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import java.util.TreeMap;
import java.util.TreeSet;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CompletionStage;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.function.Consumer;
import java.util.function.Supplier;
import java.util.stream.Stream;

/**
 * Animus's endpoints behind the shared editor gate: documents, changes, previews, imports, terrain, skins and the lists the
 * editor completes from. File work runs on the shared file lane, and a full lane answers {@code busy}; a calling thread
 * never waits for files.
 */
final class AnimusEditorModule implements EditorModule<EditorScope> {
    /** Seconds between two looks for files changed outside Animus while a stream is open, and between two cleanups of old change records. */
    private static final int SCAN = 2, PRUNE = 3600;

    /**
     * What the endpoints work with. {@code npcs} reaches the live NPC registry for spawn, despawn and imports;
     * {@code importHost} says whether Citizens or Shopkeepers still run.
     */
    record Parts(EditorSettings settings, EditorContext<EditorScope> context, EditorHost host, EditorAudit audit, EditorDocuments documents, EditorCatalog catalog, EditorChanges changes,
                 EditorPreviews previews, EditorNotices notices, Supplier<NpcRepository> npcs, Supplier<CitizensDropIn.Host> importHost) {
        Parts with(EditorSettings next) {
            return new Parts(Objects.requireNonNull(next), context, host, audit, documents, catalog, changes, previews, notices, npcs, importHost);
        }
    }

    private volatile Parts parts;
    private final EditorContext<EditorScope> context;
    private final EditorSchemas schemas = new EditorSchemas();
    private final EditorTerrainReads terrain = new EditorTerrainReads(this::parts);
    private final EditorImportRoutes imports = new EditorImportRoutes(this);
    private final EditorDocumentRoutes documents = new EditorDocumentRoutes(this);
    private final EditorSkinRoutes skins = new EditorSkinRoutes(this::parts);
    private final AtomicBoolean scanning = new AtomicBoolean();
    private int seconds;

    AnimusEditorModule(Parts parts) {
        this.parts = Objects.requireNonNull(parts);
        context = parts.context();
    }

    /** The module over a runtime's documents. {@code log} takes the console form of in-game notices. */
    static AnimusEditorModule open(AnimusRuntime runtime, EditorHost host, Supplier<EditorSettings> current, Consumer<String> log, EditorContext<EditorScope> context) throws IOException {
        EditorSettings settings = current.get();
        EditorDocuments documents = new EditorDocuments(runtime.documents(), () -> runtime.recordingSettings().maximumFileBytes());
        EditorNotices notices = new EditorNotices(() -> current.get().notices(), host.notices(), log, System::nanoTime, AnimusLog.shared()::debug, context::later);
        AnimusEditorModule module = new AnimusEditorModule(new Parts(settings, context, host, new EditorAudit(runtime.documents(), context.clock()), documents, new EditorCatalog(documents, context),
                new EditorChanges(documents, context.clock(), Duration.ofHours(settings.idempotencyHours()), runtime.npcs()::moduleProblems), previews(host, context), notices,
                runtime::npcs, runtime::importHost));
        module.pruneAudit();
        return module;
    }

    /** Previews whose end reaches the platform and every stream. */
    static EditorPreviews previews(EditorHost host, EditorContext<EditorScope> context) {
        return new EditorPreviews(context.clock(), (String id, String state) -> {
            host.previews().ifPresent((EditorHost.PreviewPresenter presenter) -> presenter.end(id));
            context.streams().publish(previewEvent(id, state));
        });
    }

    private static JsonObject previewEvent(String id, String state) {
        JsonObject event = new JsonObject();
        event.addProperty("type", "preview");
        event.addProperty("previewId", id);
        event.addProperty("state", state);
        return event;
    }

    Parts parts() { return parts; }

    /** A hotload of {@code [editor]}: bounds apply to the next request. */
    void hotload(EditorSettings next) throws IOException {
        EditorSettings current = parts.settings();
        parts = parts.with(next);
        if (current.idempotencyHours() != next.idempotencyHours()) parts.changes().retention(Duration.ofHours(next.idempotencyHours()));
        if (current.auditDays() != next.auditDays()) pruneAudit();
    }

    private void pruneAudit() throws IOException {
        int days = parts.settings().auditDays(), pruned = parts.audit().prune(days);
        if (pruned > 0) context.host().log("Editor audit: removed " + pruned + " day files older than " + days + " days");
    }

    @Override public Optional<EditorReports<EditorScope>> reports() { return Optional.of(new EditorPairingReports(parts.notices(), this::audit)); }

    @Override public EditorStreams.Feed stream(EditorRequest request, EditorTokens.Token<EditorScope> token, JsonObject open) {
        return new EditorFeed((DocumentKind kind, String id) -> visible(token, kind, id), () -> context.later(Duration.ZERO, () -> {
            if (context.streams().open(token.id()) == 0) parts.previews().endToken(token.id());
        }));
    }

    @Override public void tick() {
        parts.previews().expire();
        seconds++;
        if (seconds % SCAN == 0 && context.streams().open() > 0 && scanning.compareAndSet(false, true)
                && !context.files("Editor catalog scan failed", () -> { try { parts.catalog().scan(); } finally { scanning.set(false); } })) scanning.set(false);
        if (seconds % PRUNE == 60) context.files("Editor change record cleanup failed", parts.changes()::prune);
    }

    @Override public void ended(String tokenId) { parts.previews().endToken(tokenId); }

    @Override public void idle() { parts.catalog().close(); }

    @Override public void close() {
        parts.catalog().close();
        parts.previews().endAll();
    }

    /** Each handler is timed, and a refusal of one that changes the server is announced in game. */
    @Override public Optional<EditorRoute<EditorScope>> route(String method, String[] segments) {
        return match(method, segments).map((EditorRoute<EditorScope> route) -> new EditorRoute<>(route.scope(), route.counted(),
                (EditorRequest request, EditorTokens.Token<EditorScope> token) -> run(route.handler(), action(method, segments), request, token)));
    }

    private CompletionStage<EditorResponse> run(EditorRoute.Handler<EditorScope> handler, Optional<String> action, EditorRequest request, EditorTokens.Token<EditorScope> token) throws EditorError {
        AnimusMetrics metrics = AnimusMetrics.current();
        long started = metrics.start();
        CompletionStage<EditorResponse> result;
        try {
            result = handler.handle(request, token);
        } catch (EditorError refused) {
            action.ifPresent((String name) -> parts.notices().record(EditorNotices.refusal(EditorNotices.Who.of(token), name, refused.code().wireName(), refused.getMessage())));
            throw refused;
        } finally {
            metrics.stop(Subsystem.EDITOR, started);
        }
        if (action.isEmpty()) return result;
        return result.whenComplete((EditorResponse response, Throwable failure) -> {
            if (response != null && response.status() >= 400) parts.notices().record(EditorNotices.refusal(EditorNotices.Who.of(token), action.get(), response));
        });
    }

    /** The server-changing endpoints whose refusals are announced in game: apply, undo, import steps, spawn and despawn. */
    private static Optional<String> action(String method, String[] segments) {
        if (!method.equals("POST")) return Optional.empty();
        if (segments[0].equals("changes")) return Optional.of(segments.length == 1 ? "apply" : "undo");
        if (segments[0].equals("imports") && segments.length == 3) return Optional.of("import " + segments[2]);
        if (segments[0].equals("npcs") && segments.length == 3) return Optional.of(segments[2]);
        return Optional.empty();
    }


    /** The endpoint for a path. One without a scope checks in its handler: apply and undo need the apply scope of every document kind they write. */
    private Optional<EditorRoute<EditorScope>> match(String method, String[] s) {
        String first = s[0], second = s.length > 1 ? s[1] : "", third = s.length > 2 ? s[2] : "";
        int n = s.length;
        EditorRoute<EditorScope> route = switch (method) {
            case "GET" -> switch (first) {
                case "capabilities" -> n == 1 ? EditorRoute.of(EditorScope.READ, this::capabilities) : null;
                case "schemas" -> n == 1 ? EditorRoute.of(EditorScope.READ, (EditorRequest request, EditorTokens.Token<EditorScope> token) ->
                        files(token, (EditorTokens.Token<EditorScope> now) -> EditorResponse.json(200, schemas.response(parts.host().capabilities())))) : null;
                case "lookups" -> n == 1 ? EditorRoute.of(EditorScope.READ, this::lookups) : null;
                case "admin" -> n == 2 && second.equals("position") ? EditorRoute.of(EditorScope.READ, this::adminPosition) : null;
                case "catalog" -> n == 1 ? EditorRoute.of(EditorScope.READ, documents::catalog) : null;
                case "documents" -> n >= 3 ? EditorRoute.of(EditorScope.READ, (EditorRequest request, EditorTokens.Token<EditorScope> token) -> documents.document(s, token)) : null;
                case "skins" -> n == 3 && second.equals("sign") ? EditorRoute.of(EditorScope.APPLY_NPCS, (EditorRequest request, EditorTokens.Token<EditorScope> token) -> skins.status(third, token))
                        : n == 3 && third.equals("texture.png") ? EditorRoute.of(EditorScope.READ, this::skin) : null;
                case "changes" -> n == 2 ? EditorRoute.of(EditorScope.READ, (EditorRequest request, EditorTokens.Token<EditorScope> token) -> changeStatus(second, token)) : null;
                case "imports" -> n == 1 ? EditorRoute.of(EditorScope.IMPORT, imports::status) : null;
                case "terrain" -> n != 2 ? null : switch (second) {
                    case "surface" -> EditorRoute.of(EditorScope.TERRAIN, terrain::surface);
                    case "blocks" -> EditorRoute.of(EditorScope.TERRAIN, terrain::blocks);
                    case "position" -> EditorRoute.of(EditorScope.TERRAIN, terrain::position);
                    default -> null;
                };
                default -> null;
            };
            case "POST" -> switch (first) {
                case "documents" -> n == 2 && second.equals("read") ? EditorRoute.of(EditorScope.READ, documents::read) : null;
                case "validate" -> n == 1 ? EditorRoute.counted(EditorScope.VALIDATE, this::validate) : null;
                case "previews" -> n == 1 ? EditorRoute.counted(EditorScope.PREVIEW, this::preview) : null;
                case "changes" -> n == 1 ? new EditorRoute<>(Optional.empty(), true, this::apply)
                        : n == 3 && third.equals("undo") ? new EditorRoute<>(Optional.empty(), true, (EditorRequest request, EditorTokens.Token<EditorScope> token) -> undo(second, request, token)) : null;
                case "imports" -> n == 1 ? EditorRoute.counted(EditorScope.IMPORT, imports::upload)
                        : n == 2 && second.equals("stage") ? EditorRoute.counted(EditorScope.IMPORT, imports::stage)
                        : n == 3 && Set.of("apply", "rollback").contains(third)
                        ? EditorRoute.counted(EditorScope.IMPORT, (EditorRequest request, EditorTokens.Token<EditorScope> token) -> imports.step(second, third, request, token)) : null;
                case "npcs" -> n == 3 && (third.equals("spawn") || third.equals("despawn"))
                        ? EditorRoute.counted(EditorScope.SPAWN, (EditorRequest request, EditorTokens.Token<EditorScope> token) -> spawn(second, third.equals("spawn"), request, token)) : null;
                case "skins" -> n == 2 && second.equals("sign") ? EditorRoute.counted(EditorScope.APPLY_NPCS, skins::sign) : null;
                default -> null;
            };
            case "DELETE" -> first.equals("previews") && n == 2
                    ? EditorRoute.counted(EditorScope.PREVIEW, (EditorRequest request, EditorTokens.Token<EditorScope> token) -> endPreview(second, token)) : null;
            default -> null;
        };
        return Optional.ofNullable(route);
    }

    private static CompletionStage<EditorResponse> done(EditorResponse response) { return CompletableFuture.completedFuture(response); }

    /** Work on the shared file lane; documents it writes are announced with source {@code editor}. */
    CompletionStage<EditorResponse> files(EditorTokens.Token<EditorScope> token, EditorContext.Work<EditorScope> work) throws EditorError {
        return context.files(token, (EditorTokens.Token<EditorScope> now) -> {
            EditorCatalog.Source outer = EditorCatalog.enter(EditorCatalog.Source.EDITOR);
            try { return work.run(now); }
            finally { EditorCatalog.leave(outer); }
        });
    }

    private CompletionStage<EditorResponse> capabilities(EditorRequest request, EditorTokens.Token<EditorScope> token) {
        EditorServiceSettings link = context.settings();
        Map<String, EditorHost.Feature> features = new LinkedHashMap<>();
        features.put("editor.listener", link.listenerEnabled() ? EditorHost.Feature.yes() : EditorHost.Feature.no("[editor] listenerEnabled is false"));
        features.put("editor.relay", link.relayEnabled() ? EditorHost.Feature.yes() : EditorHost.Feature.no("[editor] relayEnabled is false"));
        features.put("previews", parts.host().previews().isPresent() ? EditorHost.Feature.yes() : EditorHost.Feature.no(parts.host().previewsUnavailable()));
        features.put("imports", EditorHost.Feature.yes());
        features.put("spawn", EditorHost.Feature.yes());
        features.put("terrain", terrain.feature());
        features.put("skins.texture", EditorHost.Feature.no("the server does not cache decoded skin textures; the editor loads them from the skin's texture URL"));
        features.put("skins.sign", parts.host().skinSigner().unavailable().map(EditorHost.Feature::no).orElse(EditorHost.Feature.yes()));
        features.put("skins.find", EditorHost.Feature.yes());
        features.putAll(parts.host().features());
        JsonObject body = new JsonObject(), list = new JsonObject();
        features.forEach((String name, EditorHost.Feature feature) -> {
            JsonObject entry = new JsonObject();
            entry.addProperty("available", feature.available());
            if (!feature.available()) entry.addProperty("reason", feature.reason() == null || feature.reason().isBlank() ? "unavailable" : feature.reason().length() > 512 ? feature.reason().substring(0, 512) : feature.reason());
            list.add(name, entry);
        });
        body.add("features", list);
        JsonArray modules = new JsonArray();
        for (Map.Entry<String, String> module : parts.host().modules()) {
            JsonObject entry = new JsonObject();
            entry.addProperty("id", module.getKey());
            entry.addProperty("status", module.getValue());
            modules.add(entry);
        }
        body.add("modules", modules);
        return done(EditorResponse.json(200, body));
    }

    /**
     * {@code GET /v1/admin/position}: where the player who issued the pairing stands now, so a new NPC can start there. A console
     * pairing, an offline player and a position the platform could not read answer {@code online: false}.
     */
    private CompletionStage<EditorResponse> adminPosition(EditorRequest request, EditorTokens.Token<EditorScope> token) {
        Optional<UUID> admin = token.admin();
        if (admin.isEmpty()) return done(EditorResponse.json(200, standingBody(Optional.empty())));
        return parts.host().standing(admin.get()).thenApply((Optional<EditorHost.Standing> standing) -> EditorResponse.json(200, standingBody(standing)));
    }

    private static JsonObject standingBody(Optional<EditorHost.Standing> standing) {
        JsonObject body = new JsonObject();
        body.addProperty("online", standing.isPresent());
        standing.ifPresent((EditorHost.Standing at) -> {
            body.addProperty("world", at.world());
            body.addProperty("x", at.x());
            body.addProperty("y", at.y());
            body.addProperty("z", at.z());
            body.addProperty("yaw", at.yaw());
            body.addProperty("pitch", at.pitch());
        });
        return body;
    }

    /** Reads the shop files for their owners, so it runs on the file lane. */
    private CompletionStage<EditorResponse> lookups(EditorRequest request, EditorTokens.Token<EditorScope> token) throws EditorError {
        return files(token, (EditorTokens.Token<EditorScope> now) -> {
            EditorHost.Lookups lookups = parts.host().lookups();
            JsonObject body = new JsonObject(), registries = new JsonObject();
            new TreeMap<>(lookups.registries()).forEach((String kind, List<String> ids) -> registries.add(kind, sortedArray(ids)));
            body.add("registries", registries);
            body.add("commands", sortedArray(lookups.commands()));
            body.add("papi", sortedArray(lookups.papi()));
            JsonObject owners = new JsonObject();
            Set<UUID> owning = shopOwners();
            for (NpcDefinition definition : parts.npcs().get().stored()) definition.owner().ifPresent(owning::add);
            for (UUID owner : owning) parts.host().playerName(owner).ifPresent((String name) -> owners.addProperty(owner.toString(), name));
            body.add("owners", owners);
            JsonObject players = new JsonObject();
            new TreeMap<>(parts.host().knownPlayers()).forEach((UUID player, String name) -> { if (name != null && !name.isBlank()) players.addProperty(player.toString(), name); });
            for (Map.Entry<String, JsonElement> owner : owners.entrySet()) players.add(owner.getKey(), owner.getValue());
            body.add("players", players);
            return EditorResponse.json(200, body);
        });
    }

    /** The owners of the stored player shops; a shop whose owner does not read is skipped. */
    private Set<UUID> shopOwners() throws IOException {
        Set<UUID> owners = new TreeSet<>();
        for (EditorDocuments.Location location : parts.documents().list(List.of(DocumentKind.SHOP))) {
            String content = parts.documents().read(location).content();
            if (content == null) continue;
            JsonElement owner = EditorDocuments.source(content).get("owner");
            JsonElement uuid = owner != null && owner.isJsonObject() ? owner.getAsJsonObject().get("uuid") : null;
            if (uuid == null || !uuid.isJsonPrimitive() || !uuid.getAsJsonPrimitive().isString()) continue;
            try { owners.add(UUID.fromString(uuid.getAsString())); }
            catch (IllegalArgumentException malformed) { /* ShopDocument refuses the shop; it has no owner to name. */ }
        }
        return owners;
    }

    private static JsonArray sortedArray(Collection<String> values) {
        JsonArray out = new JsonArray();
        new TreeSet<>(values).forEach(out::add);
        return out;
    }

    /**
     * Kinds that reach NPCs in every folder, through the NPCs that name them or on their own: a token limited to NPC folders
     * neither reads nor writes them.
     */
    static final Set<DocumentKind> EVERY_FOLDER = EnumSet.of(DocumentKind.GROUP, DocumentKind.BEHAVIOR, DocumentKind.PACK, DocumentKind.QUEST, DocumentKind.SERVER_BEHAVIORS,
            DocumentKind.SHOP, DocumentKind.INVENTORY, DocumentKind.MENU, DocumentKind.HOLOGRAM, DocumentKind.TEXT_ANIMATION, DocumentKind.PRESETS);

    static boolean visible(EditorTokens.Token<EditorScope> token, DocumentKind kind, String id) {
        if (kind == DocumentKind.NPC) return token.reaches(folder(id));
        return token.folders().isEmpty() || !EVERY_FOLDER.contains(kind);
    }

    /** Why a token cannot reach a document {@link #visible} hides from it. */
    static String unreachable(DocumentKind kind, String id) {
        return kind == DocumentKind.NPC ? "This token cannot reach NPC folder npcs/" + folder(id) + "."
                : "This token is limited to NPC folders; a " + kind.wireName() + " reaches NPCs in every folder.";
    }

    /** The NPC folder of an NPC id: everything before its last slash. */
    static String folder(String id) { return id.substring(0, Math.max(0, id.lastIndexOf('/'))); }

    /** A change reaches its id and, for a move, the id it leaves. */
    private static void reach(EditorTokens.Token<EditorScope> token, EditorMessages.Change change) throws EditorError {
        reach(token, change.kind(), change.id());
        if (change.move()) reach(token, change.kind(), change.from().orElseThrow());
    }

    static void reach(EditorTokens.Token<EditorScope> token, DocumentKind kind, String id) throws EditorError {
        if (!visible(token, kind, id)) throw new EditorError(EditorError.Code.FOLDER_DENIED, unreachable(kind, id));
    }

    static String decode(String segment) throws EditorError {
        try { return java.net.URLDecoder.decode(segment.replace("+", "%2B"), StandardCharsets.UTF_8); }
        catch (IllegalArgumentException invalid) { throw EditorMessages.invalid("The path is not URL encoded."); }
    }

    private CompletionStage<EditorResponse> skin(EditorRequest request, EditorTokens.Token<EditorScope> token) throws EditorError {
        throw new EditorError(EditorError.Code.NOT_FOUND, "This server keeps no decoded skin textures; read the skin document and load its texture URL.");
    }

    private CompletionStage<EditorResponse> validate(EditorRequest request, EditorTokens.Token<EditorScope> token) throws EditorError {
        JsonObject body = EditorMessages.body(request);
        EditorMessages.fields(body, "$", Set.of("documents"));
        List<EditorMessages.Change> changes = EditorMessages.changes(body, parts.settings().changeSetDocuments());
        for (EditorMessages.Change change : changes) reach(token, change);
        return files(token, (EditorTokens.Token<EditorScope> now) -> {
            JsonArray documents = new JsonArray();
            boolean valid = true;
            Set<String> behaviors = new HashSet<>();
            for (EditorDocuments.Location location : parts.documents().list(List.of(DocumentKind.BEHAVIOR))) behaviors.add(location.id());
            for (EditorMessages.Change change : changes)
                if (change.kind() == DocumentKind.BEHAVIOR) {
                    if (change.delete()) behaviors.remove(change.id()); else behaviors.add(change.id());
                    change.from().ifPresent(behaviors::remove);
                }
            for (EditorMessages.Change change : changes) {
                JsonArray diagnostics = new JsonArray();
                if (!change.delete()) {
                    JsonObject source = change.source().orElseThrow().deepCopy();
                    EditorDocuments.Stored current = parts.documents().read(parts.documents().locate(change.kind(), change.from().orElse(change.id())));
                    if (EditorDocuments.REVISIONED.contains(change.kind())) source.addProperty("revision", current.revision() + 1);
                    diagnostics = parts.documents().validate(change.kind(), change.id(), source);
                    if (change.kind() == DocumentKind.NPC && source.has("behaviors") && source.get("behaviors").isJsonArray()) {
                        int index = 0;
                        for (JsonElement reference : source.getAsJsonArray("behaviors")) {
                            if (reference.isJsonPrimitive() && !behaviors.contains(reference.getAsString()))
                                diagnostics.add(EditorDocuments.diagnostic("warning", "$.behaviors[" + index + "]", "behavior " + reference.getAsString() + " is not in the catalog or this change set", "behavior-missing"));
                            index++;
                        }
                    }
                }
                valid &= !EditorDocuments.hasErrors(diagnostics);
                documents.add(EditorChanges.documentDiagnostics(change.kind(), change.id(), diagnostics));
            }
            JsonObject response = new JsonObject();
            response.addProperty("valid", valid);
            response.add("documents", documents);
            audit("validate", token, request, names(changes), valid ? "valid" : "invalid");
            return EditorResponse.json(200, response);
        });
    }

    private CompletionStage<EditorResponse> preview(EditorRequest request, EditorTokens.Token<EditorScope> token) throws EditorError {
        JsonObject body = EditorMessages.body(request);
        EditorMessages.fields(body, "$", Set.of("previewId", "documents"));
        Optional<String> replace = body.has("previewId") ? Optional.of(EditorMessages.string(body, "previewId", EditorMessages.OBJECT_ID, "$.previewId", "a preview id of 8 to 64 letters, digits, _ or -")) : Optional.empty();
        List<EditorMessages.Change> changes = EditorMessages.changes(body, parts.settings().changeSetDocuments());
        for (EditorMessages.Change change : changes) reach(token, change);
        EditorHost.PreviewPresenter presenter = parts.host().previews()
                .orElseThrow(() -> new EditorError(EditorCodes.PREVIEW_REFUSED, "Previews are unavailable: " + parts.host().previewsUnavailable()));
        UUID viewer = token.admin().orElseThrow(() -> new EditorError(EditorCodes.PLAYER_OFFLINE, "This token was paired from the console; previews show to the pairing player."));
        if (!parts.host().online(viewer)) throw new EditorError(EditorCodes.PLAYER_OFFLINE, "The pairing player is not online.");
        List<NpcDefinition> npcs;
        try { npcs = EditorPreviews.candidates(changes, parts.settings().npcsPerPreview(), parts.documents().recordingBytes()); }
        catch (EditorError refused) {
            audit("preview", token, request, names(changes), refused.code().wireName());
            throw refused;
        }
        List<String> ids = npcs.stream().map((NpcDefinition npc) -> npc.qualifiedId()).toList();
        EditorPreviews.Preview started = parts.previews().start(replace, token.id(), viewer, ids, parts.settings().previewsPerServer(),
                Duration.ofMinutes(parts.settings().previewMinutes()));
        audit("preview", token, request, names(changes), "running");
        return presenter.present(started.id(), viewer, npcs, (String state) -> parts.previews().end(started.id(), state)).handle((Void ignored, Throwable failure) -> {
            if (failure != null) {
                parts.previews().end(started.id(), "ended");
                Throwable cause = failure.getCause() != null ? failure.getCause() : failure;
                return EditorReplies.error(new EditorError(EditorCodes.PREVIEW_REFUSED, "The preview could not be shown: " + cause.getMessage()));
            }
            JsonObject response = new JsonObject();
            response.addProperty("previewId", started.id());
            response.addProperty("viewer", viewer.toString());
            response.addProperty("expiresAt", EditorMessages.instant(started.expires()));
            JsonArray list = new JsonArray();
            ids.forEach(list::add);
            response.add("npcs", list);
            JsonArray hidden = new JsonArray();
            hiddenLive(npcs).forEach(hidden::add);
            response.add("hidden", hidden);
            context.streams().publish(previewEvent(started.id(), "running"));
            return EditorResponse.json(200, response);
        });
    }

    /** The live NPCs (group/id) the candidates stand in for, by id or UUID, as the viewer's runtime hides them. */
    private List<String> hiddenLive(List<NpcDefinition> candidates) {
        Map<String, NpcDefinition> live = parts.npcs().get().snapshot();
        LinkedHashSet<String> hidden = new LinkedHashSet<>();
        for (NpcDefinition candidate : candidates) {
            NpcDefinition same = live.get(candidate.id());
            if (same != null) { hidden.add(same.qualifiedId()); continue; }
            UUID uuid = candidate.uuid();
            for (NpcDefinition existing : live.values())
                if (existing.uuid().equals(uuid)) { hidden.add(existing.qualifiedId()); break; }
        }
        return List.copyOf(hidden);
    }

    private CompletionStage<EditorResponse> endPreview(String id, EditorTokens.Token<EditorScope> token) throws EditorError {
        EditorPreviews.Preview preview = parts.previews().find(id).filter((EditorPreviews.Preview running) -> running.tokenId().equals(token.id()))
                .orElseThrow(() -> new EditorError(EditorError.Code.NOT_FOUND, "No running preview " + id + " for this token."));
        parts.previews().end(preview.id(), "ended");
        return done(EditorReplies.empty(204));
    }

    /** What {@link EditorCommandGuard} reads: the live registry, the raw text grants and the store. Call on the file lane. */
    EditorCommandGuard.Rules rules() { return EditorCommandGuard.Rules.of(parts.host(), parts.documents()); }

    void scopes(EditorTokens.Token<EditorScope> token, Set<DocumentKind> kinds, List<String> npcIds) throws EditorError {
        for (DocumentKind kind : kinds)
            if (!token.has(kind.applyScope())) throw EditorError.scopeMissing(kind.applyScope());
        for (DocumentKind kind : kinds) if (kind != DocumentKind.NPC) reach(token, kind, "");
        for (String id : npcIds) reach(token, DocumentKind.NPC, id);
    }

    private CompletionStage<EditorResponse> apply(EditorRequest request, EditorTokens.Token<EditorScope> token) throws EditorError {
        JsonObject body = EditorMessages.body(request);
        EditorMessages.ChangeSet set = EditorMessages.changeSet(body, parts.settings().changeSetDocuments());
        Set<DocumentKind> kinds = EnumSet.noneOf(DocumentKind.class);
        set.documents().forEach((EditorMessages.Change change) -> kinds.add(change.kind()));
        scopes(token, kinds, set.documents().stream().filter((EditorMessages.Change change) -> change.kind() == DocumentKind.NPC)
                .flatMap((EditorMessages.Change change) -> Stream.concat(Stream.of(change.id()), change.from().stream())).toList());
        String requestHash = EditorTokens.sha256(body.toString());
        parts.changes().queued(set.idempotencyKey());
        try {
            return files(token, (EditorTokens.Token<EditorScope> now) -> {
                try {
                    EditorChanges.Outcome outcome = parts.changes().apply(set, requestHash, now.id(), EditorCommandGuard.writes(now, rules()));
                    published(outcome, token, EditorNotifySettings.Kind.APPLY, "applied");
                    audit("apply", token, request, names(set.documents()), outcome.body().get("status").getAsString());
                    return EditorResponse.json(outcome.status(), outcome.body());
                } finally { parts.changes().finished(set.idempotencyKey()); }
            });
        } catch (EditorError busy) { parts.changes().finished(set.idempotencyKey()); throw busy; }
    }

    /** Reloads, announces in game once the reload is live, and sends the change and catalog events of a committed change. */
    private void published(EditorChanges.Outcome outcome, EditorTokens.Token<EditorScope> token, EditorNotifySettings.Kind kind, String verb) {
        if (!outcome.committed()) return;
        List<String> touched = new ArrayList<>();
        for (JsonElement version : outcome.body().getAsJsonArray("documents")) touched.add(EditorNotices.reference(version.getAsJsonObject()));
        for (JsonElement deleted : outcome.deleted()) touched.add(EditorNotices.reference(deleted.getAsJsonObject()));
        Optional<String> transaction = Optional.of(outcome.body().get("changeId").getAsString());
        announce(parts.host().applied(outcome.kinds(), removedBehaviors(outcome.deleted()), outcome.rollback()), token, kind, verb, touched, transaction);
        JsonObject change = new JsonObject();
        change.addProperty("type", "change");
        change.add("result", outcome.body());
        context.streams().publish(change);
        catalogChanged();
    }

    /** Sends the catalog event for what this file-lane work just wrote, after its change event. */
    void catalogChanged() {
        try { parts.catalog().flush(); }
        catch (IOException failure) { context.warnings().once("catalog flush", EditorWarnings.MINUTE, "Editor catalog event failed: " + failure.getMessage()); }
    }

    /** Records the notice once the reload completes, with the problems it reported. */
    void announce(CompletionStage<List<String>> reload, EditorTokens.Token<EditorScope> token, EditorNotifySettings.Kind kind, String verb, List<String> documents,
                          Optional<String> transaction) {
        EditorNotices.Who who = EditorNotices.Who.of(token);
        reload.whenComplete((List<String> problems, Throwable failure) -> parts.notices().record(new EditorNotices.Event(kind, who, verb, "", documents, transaction,
                failure != null ? List.of("reload failed: " + failure.getMessage()) : problems)));
    }

    private CompletionStage<EditorResponse> changeStatus(String key, EditorTokens.Token<EditorScope> token) throws EditorError {
        if (!key.matches(EditorMessages.KEY)) throw EditorMessages.invalid("Not an idempotency key: " + key);
        if (parts.changes().pending(key)) {
            JsonObject body = new JsonObject();
            body.addProperty("idempotencyKey", key);
            body.addProperty("status", "pending");
            return done(EditorResponse.json(200, body));
        }
        return files(token, (EditorTokens.Token<EditorScope> now) -> EditorResponse.json(200, parts.changes().status(key)));
    }

    private CompletionStage<EditorResponse> undo(String changeId, EditorRequest request, EditorTokens.Token<EditorScope> token) throws EditorError {
        if (!changeId.matches("[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}")) throw new EditorError(EditorError.Code.NOT_FOUND, "No applied change " + changeId + ".");
        JsonObject body = EditorMessages.body(request);
        EditorMessages.fields(body, "$", Set.of("idempotencyKey"));
        String key = EditorMessages.string(body, "idempotencyKey", EditorMessages.KEY, "$.idempotencyKey", "an idempotency key of 16 to 128 letters, digits, _ or -");
        parts.changes().queued(key);
        try {
            return files(token, (EditorTokens.Token<EditorScope> now) -> {
                try {
                    EditorChanges.Outcome outcome = parts.changes().undo(changeId, key, now.id(), (Set<DocumentKind> kinds, List<String> ids) -> scopes(now, kinds, ids),
                            EditorCommandGuard.writes(now, rules()));
                    published(outcome, token, EditorNotifySettings.Kind.ROLLBACK, "undid");
                    audit("undo", token, request, List.of(changeId), outcome.body().get("status").getAsString());
                    return EditorResponse.json(outcome.status(), outcome.body());
                } finally { parts.changes().finished(key); }
            });
        } catch (EditorError busy) { parts.changes().finished(key); throw busy; }
    }

    /** Behavior ids among deleted {@code {kind, id}} references; their sources are gone on purpose. */
    static Set<String> removedBehaviors(JsonArray deleted) {
        Set<String> removed = new TreeSet<>();
        for (JsonElement value : deleted) {
            JsonObject reference = value.getAsJsonObject();
            if (reference.get("kind").getAsString().equals(DocumentKind.BEHAVIOR.wireName())) removed.add(reference.get("id").getAsString());
        }
        return removed;
    }

    private CompletionStage<EditorResponse> spawn(String encoded, boolean spawn, EditorRequest request, EditorTokens.Token<EditorScope> token) throws EditorError {
        String id = decode(encoded);
        if (!NpcPaths.file("npcs/" + id + ".json")) throw new EditorError(EditorError.Code.NOT_FOUND, "No NPC " + id + "; NPC ids are their path under npcs/, such as town/guard.");
        reach(token, DocumentKind.NPC, id);
        String shortId = id.substring(id.lastIndexOf('/') + 1);
        CompletableFuture<EditorResponse> answer = new CompletableFuture<>();
        CompletionStage<EditorResponse> prepared = files(token, (EditorTokens.Token<EditorScope> now) -> {
            NpcRepository repository = parts.npcs().get();
            NpcRepository.Draft before;
            try { before = repository.draft(shortId); }
            catch (IOException unknown) { throw new EditorError(EditorError.Code.NOT_FOUND, "No NPC " + id + "."); }
            NpcDefinition current = repository.find(shortId).orElseThrow(() -> new EditorError(EditorError.Code.NOT_FOUND, "No NPC " + id + "."));
            if (!current.qualifiedId().equals(id)) throw new EditorError(EditorError.Code.NOT_FOUND, "No NPC " + id + ".");
            JsonObject document = before.document();
            document.addProperty("spawned", spawn);
            // Switching an NPC on starts whatever it runs, so it is checked like any other write of the document.
            if (spawn) EditorCommandGuard.require(now, DocumentKind.NPC, id, document, Optional.of(before.document()), rules());
            NpcDefinition candidate = NpcDefinition.parse(JsonDocuments.write(document));
            NpcRepository.Draft draft = new NpcRepository.Draft(before.path(), before.expectedHash(), before.expectedRevision(), document);
            CompletionStage<List<String>> checks = spawn ? parts.host().activationProblems(candidate) : CompletableFuture.completedFuture(List.of());
            checks.whenComplete((List<String> problems, Throwable failure) -> {
                if (failure != null) { answer.complete(context.internal(failure)); return; }
                if (!problems.isEmpty()) {
                    JsonArray diagnostics = new JsonArray();
                    problems.stream().limit(32).forEach((String problem) -> diagnostics.add(EditorDocuments.diagnostic("error", "$", problem, "activation")));
                    answer.complete(EditorReplies.error(EditorCodes.diagnosed(EditorError.Code.INVALID_REQUEST, "The NPC cannot be spawned here.", diagnostics)));
                    return;
                }
                try {
                    files(token, (EditorTokens.Token<EditorScope> later) -> {
                        if (spawn) EditorCommandGuard.require(later, DocumentKind.NPC, id, document, Optional.of(before.document()), rules());
                        try { repository.apply(draft); }
                        catch (IOException conflict) { throw new EditorError(EditorCodes.CONFLICT, conflict.getMessage()); }
                        announce(parts.host().applied(EnumSet.of(DocumentKind.NPC), Set.of(), false), token,
                                spawn ? EditorNotifySettings.Kind.SPAWN : EditorNotifySettings.Kind.DESPAWN, spawn ? "spawned" : "despawned", List.of("npc:" + id), Optional.empty());
                        audit(spawn ? "spawn" : "despawn", token, request, List.of("npc:" + id), "applied");
                        JsonObject body = new JsonObject();
                        body.addProperty("id", id);
                        body.addProperty("spawned", spawn);
                        return EditorResponse.json(200, body);
                    }).whenComplete((EditorResponse response, Throwable error) -> answer.complete(error == null ? response : context.internal(error)));
                } catch (EditorError busy) { answer.complete(EditorReplies.error(busy)); }
            });
            return null;
        });
        return prepared.thenCompose((EditorResponse early) -> early == null ? answer : CompletableFuture.completedFuture(early));
    }

    private static List<String> names(List<EditorMessages.Change> changes) { return changes.stream().map(EditorMessages.Change::name).toList(); }

    void audit(String event, EditorTokens.Token<EditorScope> token, EditorRequest request, List<String> documents, String result) {
        audit(new EditorAudit.Entry(event, Optional.of(token.id()), token.admin(), EditorReplies.address(context.spec().product(), request), request.method() + " " + request.route(), documents, result));
    }

    void audit(EditorAudit.Entry entry) {
        try { parts.audit().record(entry); }
        catch (IOException failure) { context.host().warn("Editor audit write failed: " + failure.getMessage()); }
    }
}

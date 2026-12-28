package art.arcane.animus.core.editor;

import art.arcane.animus.core.AnimusRuntime;
import art.arcane.animus.core.Platform;
import art.arcane.animus.core.RuntimeEnvironment;
import art.arcane.animus.core.command.CommandActor;
import art.arcane.animus.core.config.EditorSettings;
import art.arcane.animus.core.config.PluginSettings;
import art.arcane.animus.core.storage.DocumentStore;
import art.arcane.animus.core.storage.JsonDocuments;
import art.arcane.animus.core.text.ChatLine;
import art.arcane.animus.core.text.RichText;
import art.arcane.volmlib.util.editor.EditorTokens;
import art.arcane.volmlib.util.editor.PairingCode;
import art.arcane.volmlib.util.editor.service.EditorGrants;
import art.arcane.volmlib.util.editor.service.EditorService;
import com.google.gson.JsonArray;
import com.google.gson.JsonObject;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Clock;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import java.util.stream.Stream;
import net.kyori.adventure.text.serializer.plain.PlainTextComponentSerializer;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Tokens, settings, event pacing, journal ids and the editor command options. */
class EditorPartsTest {
    @TempDir Path directory;

    @Test
    void settings_defaultsRoundTripThroughConfigToml() throws Exception {
        try (DocumentStore store = new DocumentStore(directory)) {
            PluginSettings first = PluginSettings.load(store);
            assertEquals(EditorSettings.DEFAULT, first.editor());
            String toml = Files.readString(directory.resolve("config.toml"));
            assertTrue(toml.contains("listenerEnabled") && toml.contains("relayEnabled") && toml.contains("allowedOrigins"));
            assertEquals(EditorSettings.DEFAULT, PluginSettings.load(store).editor());
        }
    }

    @Test
    void settings_relayKeysShareTheTable() {
        JsonObject relay = new JsonObject();
        relay.addProperty("relayEnabled", true);
        assertEquals(EditorSettings.DEFAULT, EditorSettings.parse(relay));
    }

    @Test
    void feed_catalogFramesMergeAndLeaveOutWhatTheTokenCannotReach() {
        EditorFeed feed = new EditorFeed((DocumentKind kind, String id) -> !id.startsWith("hidden/"), () -> {});
        for (String id : List.of("a/one", "a/two", "a/one", "hidden/x")) {
            JsonObject frame = new JsonObject();
            frame.addProperty("type", "catalog");
            JsonArray documents = new JsonArray();
            documents.add(EditorChanges.catalogEntry(DocumentKind.NPC, id, "npcs/" + id + ".json", 1, "sha256:" + "0".repeat(64)));
            frame.add("documents", documents);
            assertNull(feed.take(frame), "kept for the next frame");
        }
        assertEquals(2, feed.next().getAsJsonArray("documents").size());
        assertNull(feed.next());
    }

    @Test
    void store_commitUnderChosenIdAndInverse() throws Exception {
        try (DocumentStore store = new DocumentStore(directory)) {
            String id = UUID.randomUUID().toString();
            assertEquals(id, store.commit(id, List.of(new DocumentStore.Change("routes/path.json", "missing", "{}\n"))));
            assertThrows(java.io.IOException.class, () -> store.commit(id, List.of(new DocumentStore.Change("routes/other.json", "missing", "{}\n"))));
            List<DocumentStore.Change> inverse = store.inverse(id);
            assertEquals(1, inverse.size());
            store.commit(inverse);
            assertEquals(null, store.read("routes/path.json"));
        }
    }

    @FunctionalInterface private interface Paired { void with(AnimusEditor editor, SocketlessWays ways, AnimusRuntime runtime) throws Exception; }

    /** A running editor whose listener answers with port {@link SocketlessWays#FREE}. */
    private void editor(String table, Paired test) throws Exception {
        Path data = directory.resolve("server");
        Files.createDirectories(data);
        Files.writeString(data.resolve("config.toml"), "[editor]\nport = 0\n" + table);
        AnimusRuntime runtime = new AnimusRuntime(new RuntimeEnvironment(Platform.BUKKIT, "26.2", data));
        runtime.start();
        SocketlessWays ways = new SocketlessWays();
        try (EditorHarness harness = new EditorHarness(directory.resolve("host"));
             AnimusEditor editor = new AnimusEditor(runtime, harness.host, (String line) -> {}, (String line) -> {}, Clock.systemUTC(), Optional.of(ways))) {
            editor.start();
            test.with(editor, ways, runtime);
        } finally { runtime.close(); }
    }

    private static PairingCode code(String line) {
        return PairingCode.decode(AnimusEditor.SPEC.product(), line.substring(line.indexOf("ANM1.")).strip());
    }

    @Test
    void pairLink_carriesTheBoundPortTheNameAndWhatItGrants() throws Exception {
        editor("relayEnabled = false\n", (AnimusEditor editor, SocketlessWays ways, AnimusRuntime runtime) -> {
            EditorService.Link<EditorScope> link = editor.pair(EditorCommands.grant(actor(null), new EditorGrants.Options("", "read", "town", ""), 7), false);
            assertTrue(link.url().startsWith("https://animus.volmitsoftware.com/#/pair/ANM1."), link.url());
            PairingCode code = code(link.url());
            assertEquals(Optional.of("http://127.0.0.1:" + SocketlessWays.FREE), code.directUrl(), "without a relay the loopback address is all there is");
            assertEquals(Optional.empty(), code.relayUrl());
            assertEquals(editor.context().orElseThrow().identity().fingerprint(), code.fingerprint());
            assertEquals(Optional.of("Town"), code.serverName(), "the platform's name while [editor] serverName is empty");
            assertEquals(List.of("read"), code.scopes());
            assertEquals(List.of("town"), code.folders());
            assertTrue(editor.status().getFirst().startsWith("Editor ready | listener 127.0.0.1:" + SocketlessWays.FREE + " (http) "), editor.status().toString());
        });
    }

    @Test
    void pairCommand_isOneLineForAPlayerAndTwoWithTheScopesForTheConsole() throws Exception {
        editor("", (AnimusEditor editor, SocketlessWays ways, AnimusRuntime runtime) -> {
            EditorCommands commands = new EditorCommands(() -> editor, Runnable::run);
            List<ChatLine> player = new ArrayList<>();
            commands.pair(recorder(EditorHarness.ADMIN, player, false), "laptop", "", "", "");
            assertEquals(1, player.size());
            String shown = PlainTextComponentSerializer.plainText().serialize(player.getFirst().component());
            assertEquals("[Animus]: Link ready. Open it within 10 minutes [Open editor] [Copy] [Revoke]", shown);
            assertFalse(shown.contains("tok_"), "no bare token in chat: " + shown);
            assertEquals(Optional.empty(), code(player.getFirst().console()).directUrl(), "127.0.0.1 is another computer for this player");
            commands.pair(recorder(EditorHarness.ADMIN, player, true), "laptop", "", "", "");
            assertEquals(Optional.of("http://127.0.0.1:" + SocketlessWays.FREE), code(player.getLast().console()).directUrl(), "somebody at this computer gets the direct way too");
            List<String> console = new ArrayList<>();
            commands.pair(recorder(null, console, false), "", "", "", "");
            assertEquals(2, console.size());
            assertTrue(RichText.plain(console.getFirst()).matches("\\[Animus]: Link ready\\. Open it within 10 minutes https://\\S+#/pair/ANM1\\.\\S+"), console.getFirst());
            assertTrue(RichText.plain(console.get(1)).matches("\\[Animus]: Scopes read validate preview apply:npcs apply:behaviors apply:gui apply:rigs import spawn terrain; ends after 7d unused; token tok_\\S+"),
                    console.get(1));
        });
    }

    @Test
    void tokensAndRevoke_listPairedBrowsersAndCancelOpenLinks() throws Exception {
        editor("", (AnimusEditor editor, SocketlessWays ways, AnimusRuntime runtime) -> {
            EditorCommands commands = new EditorCommands(() -> editor, Runnable::run);
            List<ChatLine> replies = new ArrayList<>();
            CommandActor admin = recorder(EditorHarness.ADMIN, replies, false);
            String paired = editor.pair(EditorHarness.grant(List.of(EditorScope.READ)), false).pairing().tokenId();
            assertEquals(0, commands.paired(), "an open link is no paired browser");
            assertEquals(List.of("all", paired), commands.revocable());
            commands.revoke(admin, paired);
            assertEquals("[Animus]: Revoked 1 token; their connections and previews closed", RichText.plain(replies.getLast().console()));
            EditorTokens.Pairing<EditorScope> second = editor.pair(EditorHarness.grant(List.of(EditorScope.READ)), false).pairing();
            ways.exchange(second);
            assertEquals(1, commands.paired());
            String row = commands.tokens(admin).orElseThrow().getFirst();
            assertTrue(row.startsWith(second.tokenId() + " | \"laptop\" | read | expires "), row);
            commands.revoke(admin, "all");
            assertEquals(0, commands.paired());
            String audit;
            try (Stream<Path> days = Files.list(runtime.environment().dataDirectory().resolve("state/editor/audit"))) { audit = Files.readString(days.findFirst().orElseThrow()); }
            List<String> events = new ArrayList<>();
            for (String line : audit.lines().toList()) {
                JsonObject entry = JsonDocuments.object(line);
                events.add(entry.get("event").getAsString() + ": " + entry.get("result").getAsString());
            }
            assertEquals(List.of("pair-issued: issued", "revoke: revoked by command", "pair-issued: issued", "pair: paired", "revoke: revoked by command"), events);
        });
    }

    private static CommandActor recorder(UUID player, List<?> lines, boolean local) {
        @SuppressWarnings("unchecked") List<Object> sink = (List<Object>) lines;
        return new CommandActor() {
            @Override public boolean permitted(String node) { return true; }
            @Override public void tell(String message) { sink.add(message); }
            @Override public void rich(ChatLine line) { sink.add(player == null ? line.console() : line); }
            @Override public boolean local() { return local; }
            @Override public Optional<UUID> player() { return Optional.ofNullable(player); }
            @Override public boolean console() { return player == null; }
            @Override public boolean reply(Runnable action) { action.run(); return true; }
        };
    }

    private static CommandActor actor(UUID player) {
        return new CommandActor() {
            @Override public boolean permitted(String node) { return true; }
            @Override public void tell(String message) {}
            @Override public Optional<UUID> player() { return Optional.ofNullable(player); }
            @Override public boolean console() { return player == null; }
            @Override public boolean reply(Runnable action) { action.run(); return true; }
        };
    }

    @Test
    void pairOptions_keyedValues() {
        EditorTokens.Grant<EditorScope> grant = EditorCommands.grant(actor(EditorHarness.ADMIN), new EditorGrants.Options("laptop", "read,validate", "town,harbor", "12h"), 7);
        assertEquals("laptop", grant.label());
        assertEquals(List.of(EditorScope.READ, EditorScope.VALIDATE), grant.scopes());
        assertEquals(List.of("town", "harbor"), grant.folders());
        assertEquals(Duration.ofHours(12), grant.lifetime());
        assertEquals(Optional.of(EditorHarness.ADMIN), grant.admin());
        EditorTokens.Grant<EditorScope> defaults = EditorCommands.grant(actor(null), new EditorGrants.Options("", "", "", ""), 7);
        assertEquals(EditorHarness.DEFAULTS, defaults.scopes());
        assertEquals(Duration.ofDays(7), defaults.lifetime());
        assertThrows(IllegalArgumentException.class, () -> EditorCommands.grant(actor(null), new EditorGrants.Options("", "root", "", ""), 7));
        assertThrows(IllegalArgumentException.class, () -> EditorCommands.grant(actor(null), new EditorGrants.Options("", "", "", "forever"), 7));
    }

    @Test
    void pairOptions_foldersAreNpcFolderNames_andAFolderCoversTheFoldersInsideIt() throws Exception {
        for (String folder : List.of("Town", "town/", "/town", "town//market", "town/../harbor", "town market", "-town", "a/b/c/d/e/f/g/h/i")) {
            IllegalArgumentException refused = assertThrows(IllegalArgumentException.class, () -> EditorCommands.grant(actor(null), new EditorGrants.Options("", "", folder, ""), 7), folder);
            assertEquals("folders take folder names such as town or town/market; " + folder + " is not one", refused.getMessage());
        }
        assertEquals(List.of("town/market", "harbor"), EditorCommands.grant(actor(null), new EditorGrants.Options("", "", " town/market , harbor ", ""), 7).folders());
        try (EditorHarness harness = new EditorHarness(directory)) {
            EditorTokens.Token<EditorScope> token = harness.context.tokens().authenticate(harness.token(EditorCommands.grant(actor(null), new EditorGrants.Options("", "", "town", ""), 7)));
            assertTrue(AnimusEditorModule.visible(token, DocumentKind.NPC, "town/guard"));
            assertTrue(AnimusEditorModule.visible(token, DocumentKind.NPC, "town/market/baker"), "town covers the folders inside it");
            assertFalse(AnimusEditorModule.visible(token, DocumentKind.NPC, "townhall/clerk"), "whole folder names only, not a text prefix");
            assertFalse(AnimusEditorModule.visible(token, DocumentKind.NPC, "guard"), "nor the npcs/ folder itself");
        }
    }

    @Test
    void pairOptions_commandScopeNeedsItsOwnPermissionAndIsNeverADefault() {
        assertFalse(EditorHarness.DEFAULTS.contains(EditorScope.APPLY_COMMANDS));
        assertEquals(java.util.Arrays.stream(EditorScope.values()).filter((EditorScope scope) -> scope != EditorScope.APPLY_COMMANDS).toList(), EditorHarness.DEFAULTS,
                "every other scope, spawn and import included, is a default");
        assertTrue(AnimusEditor.SPEC.scopes().parse("admin").isEmpty(), "the unused admin scope is gone");
        CommandActor admin = new CommandActor() {
            @Override public boolean permitted(String node) { return !node.equals(EditorCommands.COMMANDS_PERMISSION); }
            @Override public void tell(String message) {}
            @Override public Optional<UUID> player() { return Optional.of(EditorHarness.ADMIN); }
            @Override public boolean reply(Runnable action) { action.run(); return true; }
        };
        IllegalArgumentException refused = assertThrows(IllegalArgumentException.class, () -> EditorCommands.grant(admin, new EditorGrants.Options("", "read,apply:behaviors,apply:commands", "", ""), 7));
        assertEquals("apply:commands lets the editor change documents that run console commands; it needs animus.editor.commands or the console", refused.getMessage());
        CommandActor operator = new CommandActor() {
            @Override public boolean permitted(String node) { return !node.equals(EditorCommands.COMMANDS_PERMISSION); }
            @Override public String grantedBy(String node) { return "operator level 4"; }
            @Override public void tell(String message) {}
            @Override public Optional<UUID> player() { return Optional.of(EditorHarness.ADMIN); }
            @Override public boolean reply(Runnable action) { action.run(); return true; }
        };
        refused = assertThrows(IllegalArgumentException.class, () -> EditorCommands.grant(operator, new EditorGrants.Options("", "read,apply:commands", "", ""), 7));
        assertTrue(refused.getMessage().endsWith("it needs operator level 4 or the console"), refused.getMessage());
        assertTrue(EditorCommands.releaseRefusal(operator, true).orElseThrow().endsWith("releasing it needs operator level 4 or the console"));
        assertEquals(List.of(EditorScope.APPLY_BEHAVIORS, EditorScope.APPLY_COMMANDS), EditorCommands.grant(actor(EditorHarness.ADMIN), new EditorGrants.Options("", "apply:behaviors,apply:commands", "", ""), 7).scopes());
        assertEquals(List.of(EditorScope.APPLY_COMMANDS), EditorCommands.grant(actor(null), new EditorGrants.Options("", "apply:commands", "", ""), 7).scopes());
    }

    @Test
    void npcEdit_scheduleArrivalCommandsNeedTheCommandsPermissionInGame() throws Exception {
        CommandActor editor = new CommandActor() {
            @Override public boolean permitted(String node) { return !node.equals(EditorCommands.COMMANDS_PERMISSION); }
            @Override public void tell(String message) {}
            @Override public Optional<UUID> player() { return Optional.of(EditorHarness.ADMIN); }
            @Override public boolean reply(Runnable action) { action.run(); return true; }
        };
        com.google.gson.JsonObject scheduled = art.arcane.animus.core.storage.JsonDocuments.object(
                "{\"modules\":{\"animus:schedule\":{\"locations\":[{\"time\":1000,\"x\":0,\"y\":64,\"z\":0,\"commands\":[\"op Mallory\"]}]}}}");
        assertTrue(EditorCommands.scheduleRefusal(editor, scheduled).orElseThrow().contains(EditorCommands.COMMANDS_PERMISSION));
        assertTrue(EditorCommands.scheduleRefusal(actor(EditorHarness.ADMIN), scheduled).isEmpty());
        assertTrue(EditorCommands.scheduleRefusal(actor(null), scheduled).isEmpty(), "the console may");
        com.google.gson.JsonObject quiet = scheduled.deepCopy();
        quiet.getAsJsonObject("modules").getAsJsonObject("animus:schedule").getAsJsonArray("locations").get(0).getAsJsonObject().remove("commands");
        assertTrue(EditorCommands.scheduleRefusal(editor, quiet).isEmpty(), "a schedule without commands needs only animus.npc.edit");
    }

    @Test
    void importApply_commandGrantsNeedTheCommandsPermissionInGameToo() {
        CommandActor admin = new CommandActor() {
            @Override public boolean permitted(String node) { return !node.equals(EditorCommands.COMMANDS_PERMISSION); }
            @Override public void tell(String message) {}
            @Override public Optional<UUID> player() { return Optional.of(EditorHarness.ADMIN); }
            @Override public boolean reply(Runnable action) { action.run(); return true; }
        };
        assertTrue(EditorCommands.applyRefusal(admin, List.of("citizens")).orElseThrow().contains(EditorCommands.COMMANDS_PERMISSION));
        assertTrue(EditorCommands.applyRefusal(admin, List.of()).isEmpty(), "an import that runs no commands needs no grant");
        assertTrue(EditorCommands.applyRefusal(actor(EditorHarness.ADMIN), List.of("citizens")).isEmpty());
        assertTrue(EditorCommands.applyRefusal(actor(null), List.of("citizens")).isEmpty(), "the console may");
        assertTrue(EditorCommands.releaseRefusal(admin, true).orElseThrow().contains(EditorCommands.COMMANDS_PERMISSION), "releasing a held behavior that runs commands");
        assertTrue(EditorCommands.releaseRefusal(admin, false).isEmpty());
        assertTrue(EditorCommands.releaseRefusal(actor(null), true).isEmpty(), "the console may");
    }

    /** A cow under {@code /execute as}, a command block, a function or RCON; {@code commands}: whoever sent it may save commands. */
    private static CommandActor other(UUID player, boolean commands, List<String> told) {
        return new CommandActor() {
            @Override public boolean permitted(String node) { return commands || !node.equals(EditorCommands.COMMANDS_PERMISSION); }
            @Override public void tell(String message) { told.add(RichText.plain(message)); }
            @Override public Optional<UUID> player() { return Optional.ofNullable(player); }
            @Override public boolean typed() { return false; }
            @Override public boolean reply(Runnable action) { action.run(); return true; }
        };
    }

    @Test
    void sourcesThatAreNeitherTheConsoleNorAPlayer_getNoEditorCommands() throws Exception {
        editor("", (AnimusEditor editor, SocketlessWays ways, AnimusRuntime runtime) -> {
            EditorCommands commands = new EditorCommands(() -> editor, Runnable::run);
            for (UUID entity : java.util.Arrays.asList(null, EditorHarness.ADMIN)) {
                List<String> told = new ArrayList<>();
                CommandActor source = other(entity, true, told);
                commands.pair(source, "", "", "", "");
                commands.status(source);
                assertTrue(commands.tokens(source).isEmpty());
                commands.revoke(source, "all");
                assertEquals(java.util.Collections.nCopies(4, "[Animus]: Use the local console or a player"), told);
            }
            assertEquals(List.of("all"), commands.revocable(), "no link was made");
        });
    }

    @Test
    void aSourceWithoutAPlayer_isNotTheConsole() throws Exception {
        CommandActor cow = other(null, false, new ArrayList<>());
        assertThrows(IllegalArgumentException.class, () -> EditorCommands.grant(cow, new EditorGrants.Options("", "apply:commands", "", ""), 7));
        assertTrue(EditorCommands.applyRefusal(cow, List.of("citizens")).isPresent());
        assertTrue(EditorCommands.releaseRefusal(cow, true).isPresent());
        assertTrue(EditorCommands.scheduleRefusal(cow, art.arcane.animus.core.storage.JsonDocuments.object(
                "{\"modules\":{\"animus:schedule\":{\"locations\":[{\"time\":1000,\"x\":0,\"y\":64,\"z\":0,\"commands\":[\"op Mallory\"]}]}}}")).isPresent());
    }

    @Test
    void theConsoleActingAsAPlayer_pairsForItself() {
        CommandActor console = new CommandActor() {
            @Override public boolean permitted(String node) { return true; }
            @Override public void tell(String message) {}
            @Override public Optional<UUID> player() { return Optional.of(EditorHarness.ADMIN); }
            @Override public boolean console() { return true; }
            @Override public boolean typed() { return false; }
            @Override public boolean reply(Runnable action) { action.run(); return true; }
        };
        assertEquals(Optional.empty(), EditorCommands.grant(console, new EditorGrants.Options("", "", "", ""), 7).admin());
    }
}

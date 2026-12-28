package art.arcane.animus.core.editor;

import art.arcane.animus.core.AnimusRuntime;
import art.arcane.animus.core.Platform;
import art.arcane.animus.core.RuntimeEnvironment;
import art.arcane.animus.core.config.PluginSettings;
import art.arcane.volmlib.util.editor.EditorTokens;
import art.arcane.volmlib.util.editor.transport.EditorRequest;
import com.google.gson.JsonArray;
import com.google.gson.JsonObject;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Clock;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.TimeUnit;
import java.util.function.BooleanSupplier;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** {@code [editor]} at start and through a hotload: what opens, what restarts, and that tokens survive. */
class EditorHotloadTest {
    private static final String OTHER_ORIGIN = "https://editor.example.net", LISTENER = "relayEnabled = false\nport = 9801\n",
            BOTH = "relayUrl = \"wss://relay.example\"\nport = 9801\n";
    @TempDir Path directory;
    private Path data;
    private AnimusRuntime runtime;
    private EditorHarness harness;
    private AnimusEditor editor;
    private final SocketlessWays ways = new SocketlessWays();
    private final List<String> log = new CopyOnWriteArrayList<>();
    private int counter;

    @BeforeEach void open() throws Exception {
        data = directory.resolve("server");
        Files.createDirectories(data);
        harness = new EditorHarness(directory.resolve("host"));
    }

    @AfterEach void close() throws Exception {
        if (editor != null) editor.close();
        if (runtime != null) runtime.close();
        harness.close();
    }

    private void start(String table) throws Exception {
        Files.writeString(data.resolve("config.toml"), "[editor]\n" + table);
        runtime = new AnimusRuntime(new RuntimeEnvironment(Platform.BUKKIT, "26.2", data));
        runtime.start();
        startEditor();
    }

    private void startEditor() throws IOException {
        editor = new AnimusEditor(runtime, harness.host, log::add, log::add, Clock.systemUTC(), Optional.of(ways));
        editor.start();
    }

    private void hotload(String table) throws IOException { runtime.applySettings(PluginSettings.parse("[editor]\n" + table, data.resolve("config.toml"))); }

    private EditorTokens.Pairing<EditorScope> pairing() throws IOException { return editor.pair(EditorHarness.grant(EditorHarness.DEFAULTS), false).pairing(); }

    private String token() throws Exception { return ways.exchange(pairing()); }

    private int catalog(String token) throws Exception {
        return ways.send(new EditorRequest(EditorRequest.Transport.RELAY, "GET", "/v1/catalog?kind=npc", Map.of("Authorization", "Bearer " + token), Optional.empty())).status();
    }

    private static void await(BooleanSupplier condition, String what) throws InterruptedException {
        long until = System.nanoTime() + TimeUnit.SECONDS.toNanos(30);
        while (!condition.getAsBoolean()) {
            if (System.nanoTime() > until) throw new AssertionError("Timed out waiting for " + what);
            Thread.sleep(10);
        }
    }

    @Test void nothingOpensUntilSomebodyPairsAndAPairedServerOpensAtStart() throws Exception {
        start(BOTH);
        assertEquals(List.of(), ways.calls, "no port and no relay connection");
        assertEquals("waits for the first pairing", editor.listenerState());
        assertEquals("waits for the first pairing", editor.reach());
        assertFalse(editor.listenerFailed());
        String token = token();
        assertEquals(List.of("dial wss://relay.example", "listen 127.0.0.1:9801"), ways.calls);
        assertEquals("127.0.0.1:9801", editor.listenerState());
        assertEquals(":9801 + relay", editor.reach());
        assertEquals(200, catalog(token));
        editor.close();
        assertEquals("off", editor.reach());
        ways.calls.clear();
        startEditor();
        assertEquals(List.of("dial wss://relay.example", "listen 127.0.0.1:9801"), ways.calls);
        assertEquals(200, catalog(token));
    }

    @Test void aChangedPortOrTlsFileRestartsOnlyTheListener() throws Exception {
        start(BOTH);
        String token = token();
        ways.calls.clear();
        hotload(BOTH.replace("9801", "9802"));
        await(() -> editor.listenerState().equals("127.0.0.1:9802"), "the new port");
        assertEquals(List.of("listener closed", "listen 127.0.0.1:9802"), ways.calls);
        assertEquals(200, catalog(token), "the token issued before the restart still works");
        ways.calls.clear();
        hotload(BOTH.replace("9801", "9802") + "tlsCertificate = \"certificate.pem\"\ntlsPrivateKey = \"key.pem\"\n");
        await(() -> ways.calls.size() == 2, "the listener with TLS");
        assertEquals(List.of("listener closed", "listen 127.0.0.1:9802 with TLS"), ways.calls);
    }

    @Test void originsAndLimitsApplyInPlace() throws Exception {
        start(LISTENER);
        String token = token();
        ways.calls.clear();
        assertEquals(200, validate(token, 2));
        hotload(LISTENER + "allowedOrigins = [\"" + OTHER_ORIGIN + "\"]\nrequestBodyBytes = 2048\nimportBodyBytes = 4096\nchangeSetDocuments = 1\n");
        await(() -> ways.listening.requestBodyBytes() == 2048, "the new body limit");
        assertEquals("/v1/imports", ways.listening.uploadRoute());
        assertEquals(4096, ways.listening.uploadBodyBytes());
        assertEquals(413, validate(token, 2), "Animus's own bounds follow too");
        assertEquals(List.of(OTHER_ORIGIN), editor.context().orElseThrow().settings().allowedOrigins());
        assertEquals(List.of(), ways.calls, "nothing restarted");
    }

    private int validate(String token, int documents) throws Exception {
        JsonObject body = new JsonObject();
        JsonArray list = new JsonArray();
        for (int index = 0; index < documents; index++) {
            JsonObject change = new JsonObject(), source = new JsonObject();
            change.addProperty("kind", "route");
            change.addProperty("id", "path-" + index);
            change.add("baseRevision", null);
            change.add("baseHash", null);
            change.add("source", source);
            list.add(change);
        }
        body.add("documents", list);
        return ways.send(new EditorRequest(EditorRequest.Transport.RELAY, "POST", "/v1/validate",
                Map.of("Authorization", "Bearer " + token, "X-Animus-Counter", Integer.toString(++counter)), Optional.of(body))).status();
    }

    @Test void anUnrelatedChangeRestartsNothing() throws Exception {
        start(BOTH);
        pairing();
        ways.calls.clear();
        hotload(BOTH + "tokenDays = 3\n");
        await(() -> editor.settings().tokenDays() == 3, "the new token lifetime");
        hotload(BOTH + "tokenDays = 3\npreviewMinutes = 5\n");
        await(() -> editor.settings().previewMinutes() == 5, "the new preview time");
        assertEquals(List.of(), ways.calls);
    }

    @Test void theRelaySwitchAndUrlRestartOnlyTheRelay() throws Exception {
        start(LISTENER);
        pairing();
        ways.calls.clear();
        hotload(BOTH);
        await(() -> ways.calls.size() == 1, "the relay connecting");
        hotload(BOTH.replace("wss://relay.example", "wss://other.example"));
        await(() -> ways.calls.size() == 3, "the relay on the new URL");
        hotload(LISTENER);
        await(() -> ways.calls.size() == 4, "the relay stopping");
        assertEquals(List.of("dial wss://relay.example", "relay closed", "dial wss://other.example", "relay closed"), ways.calls);
        await(() -> editor.status().getFirst().contains(" | relay off | "), "the relay's state");
    }

    @Test void aTakenPortIsNamedAndAFreeOneRepairsIt() throws Exception {
        ways.portTaken = true;
        start(BOTH);
        assertFalse(editor.listenerFailed(), "nobody asked it to listen yet");
        String token = token();
        assertTrue(editor.listenerFailed());
        assertTrue(editor.listenerState().startsWith("not bound: cannot bind 127.0.0.1:9801"), editor.listenerState());
        assertEquals("relay", editor.reach());
        assertEquals(1, log.stream().filter((String line) -> line.contains("cannot bind")).count(), "said once: " + log);
        ways.portTaken = false;
        hotload(BOTH.replace("9801", "9802"));
        await(() -> !editor.listenerFailed(), "the free port");
        assertEquals("127.0.0.1:9802", editor.listenerState());
        assertEquals(200, catalog(token));
    }

    @Test void theEditorSwitchClosesAndReopensAndTokensSurvive() throws Exception {
        start(LISTENER);
        String token = token();
        hotload("enabled = false\n" + LISTENER);
        await(() -> editor.context().isEmpty(), "the editor closing");
        assertTrue(ways.calls.contains("listener closed"));
        assertTrue(editor.status().getFirst().startsWith("Editor disabled"), editor.status().toString());
        assertEquals("off", editor.listenerState());
        hotload(LISTENER);
        await(() -> editor.context().isPresent(), "the editor reopening");
        assertEquals(200, catalog(token), "tokens are stored on disk and survive the switch");
        assertTrue(log.contains("Editor disabled by config.toml"), log.toString());
    }

    @Test void aMissingWayInAndMissingPreviewsAreToldAtStart() throws Exception {
        start("relayEnabled = false\nlistenerEnabled = false\n");
        assertEquals("unreachable", editor.reach());
        assertTrue(log.stream().anyMatch((String line) -> line.startsWith("Editor no listener or relay; turn one on in [editor]")), log.toString());
        harness.host.previews = false;
        assertTrue(editor.status().getFirst().endsWith(" | 0 previews"), editor.status().toString());
        hotload(BOTH);
        await(() -> editor.problem().equals("previews unavailable: not built for this platform"), "the previews' problem");
        assertTrue(editor.status().getLast().endsWith(" | previews unavailable: not built for this platform"), editor.status().toString());
    }
}

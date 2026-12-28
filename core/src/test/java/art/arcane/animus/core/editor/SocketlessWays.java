package art.arcane.animus.core.editor;

import art.arcane.volmlib.util.editor.EditorIdentity;
import art.arcane.volmlib.util.editor.EditorTokens;
import art.arcane.volmlib.util.editor.ListenerSettings;
import art.arcane.volmlib.util.editor.relay.RelaySettings;
import art.arcane.volmlib.util.editor.service.EditorWays;
import art.arcane.volmlib.util.editor.transport.EditorRequest;
import art.arcane.volmlib.util.editor.transport.EditorRequestHandler;
import art.arcane.volmlib.util.editor.transport.EditorResponse;
import com.google.gson.JsonObject;
import java.io.IOException;
import java.net.BindException;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.TimeUnit;

/** Ways into the editor that write down what was asked and open no socket. */
final class SocketlessWays implements EditorWays {
    /** The port a listener on port 0 answers with. */
    static final int FREE = 50123;
    final List<String> calls = new CopyOnWriteArrayList<>();
    volatile EditorRequestHandler handler;
    volatile ListenerSettings listening;
    volatile boolean portTaken;

    @Override public Listener listen(ListenerSettings settings, EditorRequestHandler requests) throws IOException {
        calls.add("listen " + settings.listenAddress() + ":" + settings.port() + (settings.tlsCertificate().isEmpty() ? "" : " with TLS"));
        if (portTaken) throw new BindException("Address already in use");
        handler = requests;
        listening = settings;
        return new Listener() {
            @Override public int port() { return settings.port() == 0 ? FREE : settings.port(); }

            @Override public String describe() { return "listener " + settings.listenAddress() + ":" + port() + " (http) 0/64 connections"; }

            @Override public void settings(ListenerSettings next) { listening = next; }

            @Override public void close() { calls.add("listener closed"); }
        };
    }

    @Override public Relay dial(RelaySettings settings, EditorIdentity identity, EditorRequestHandler requests) {
        calls.add("dial " + settings.url());
        handler = requests;
        return new Relay() {
            @Override public boolean isRegistered() { return true; }

            @Override public Optional<String> unreachableReason() { return Optional.empty(); }

            @Override public void close() { calls.add("relay closed"); }
        };
    }

    EditorResponse send(EditorRequest request) throws Exception { return handler.handle(request).toCompletableFuture().get(10, TimeUnit.SECONDS); }

    /** Opens a pairing link as a browser does and returns its token. */
    String exchange(EditorTokens.Pairing<EditorScope> pairing) throws Exception {
        JsonObject body = new JsonObject();
        body.addProperty("tokenId", pairing.tokenId());
        body.addProperty("secret", pairing.secret());
        EditorResponse paired = send(new EditorRequest(EditorRequest.Transport.RELAY, "POST", "/v1/pair", Map.of("Origin", EditorHarness.ORIGIN), Optional.of(body)));
        if (paired.status() != 200) throw new IllegalStateException(paired.body().toString());
        return EditorHarness.json(paired).get("token").getAsString();
    }
}

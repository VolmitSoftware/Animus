package art.arcane.animus.core.editor;

import art.arcane.volmlib.util.editor.EditorIdentity;
import art.arcane.volmlib.util.editor.service.EditorContext;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

class EditorIdentityTest {
    @TempDir Path root;

    @Test
    void shouldReproduceTheSharedRelayHandshakeGolden() throws IOException {
        JsonObject golden = SharedFixtures.object(SharedFixtures.fixture("editor/relay-handshake.json"));
        byte[] seed = new byte[32];
        int index = 0;
        for (JsonElement value : golden.getAsJsonArray("seedBytes")) seed[index++] = value.getAsByte();
        EditorIdentity identity = EditorIdentity.fromSeed(seed);
        assertEquals(golden.get("serverKey").getAsString(), identity.serverKey());
        assertEquals(golden.get("fingerprint").getAsString(), identity.fingerprint());
        assertEquals(golden.get("signature").getAsString(), identity.sign(golden.get("signedText").getAsString()));
        assertEquals(golden.get("signedText").getAsString(), "animus-relay/1 " + golden.get("nonce").getAsString());
    }

    @Test
    void theIdentityAndTokensStayUnderStateEditor() throws Exception {
        try (EditorHarness harness = new EditorHarness(root)) {
            String bearer = harness.token();
            assertTrue(Files.isRegularFile(harness.root.resolve("state/editor/identity.json")));
            assertTrue(Files.isRegularFile(harness.root.resolve("state/editor/tokens.json")));
            EditorContext<EditorScope> reopened = harness.reopened();
            assertEquals(harness.context.identity().serverKey(), reopened.identity().serverKey());
            assertEquals(EditorHarness.DEFAULTS, reopened.tokens().authenticate(bearer).scopes());
        }
    }
}

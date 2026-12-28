package art.arcane.animus.core.editor;

import art.arcane.volmlib.util.editor.PairingCode;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import java.io.IOException;
import java.time.Instant;
import java.util.List;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class PairingCodeTest {
    @Test
    void decodesEveryValidFixtureAndEncodesItBackExactly() throws IOException {
        JsonObject fixtures = SharedFixtures.object(SharedFixtures.fixture("editor/pairing.json"));
        int decoded = 0;
        for (JsonElement element : fixtures.getAsJsonArray("valid")) {
            JsonObject entry = element.getAsJsonObject();
            String code = entry.get("code").getAsString();
            JsonObject payload = entry.getAsJsonObject("payload");
            PairingCode pairing = PairingCode.decode(AnimusEditor.SPEC.product(), code);
            assertEquals(payload.get("tokenId").getAsString(), pairing.tokenId());
            assertEquals(payload.get("secret").getAsString(), pairing.secret());
            assertEquals(payload.get("fingerprint").getAsString(), pairing.fingerprint());
            assertEquals(Instant.parse(payload.get("expiresAt").getAsString()), pairing.expiresAt());
            assertEquals(payload.has("directUrl"), pairing.directUrl().isPresent());
            assertEquals(payload.has("relayUrl"), pairing.relayUrl().isPresent());
            assertEquals(payload.getAsJsonArray("scopes").asList().stream().map(JsonElement::getAsString).toList(), pairing.scopes());
            assertEquals(payload.has("folders") ? payload.getAsJsonArray("folders").asList().stream().map(JsonElement::getAsString).toList() : List.of(), pairing.folders());
            assertEquals(code, pairing.encode());
            decoded++;
        }
        assertEquals(3, decoded);
    }

    @Test
    void refusesEveryInvalidFixture() throws IOException {
        JsonObject fixtures = SharedFixtures.object(SharedFixtures.fixture("editor/pairing.json"));
        int refused = 0;
        for (JsonElement element : fixtures.getAsJsonArray("invalid")) {
            JsonObject entry = element.getAsJsonObject();
            assertThrows(IllegalArgumentException.class, () -> PairingCode.decode(AnimusEditor.SPEC.product(), entry.get("code").getAsString()), entry.get("reason").getAsString());
            refused++;
        }
        assertTrue(refused >= 8);
    }
}

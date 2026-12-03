package art.arcane.animus.core.editor;

import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

import art.arcane.animus.core.gui.GuiDocument;
import art.arcane.animus.core.gui.HologramDocument;
import art.arcane.animus.core.gui.MenuDocument;
import art.arcane.animus.core.gui.TextAnimation;
import art.arcane.animus.core.shop.ShopDocument;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import java.io.IOException;
import java.util.ArrayList;
import java.util.List;
import org.junit.jupiter.api.Test;

/** schema/fixtures/gui/editor-defaults.json, written by animus-web from what its GUI editors create: every document loads here. */
class GuiDefaultsContractTest {
    @Test
    void everyEditorDefaultLoads() throws IOException {
        JsonObject fixture = SharedFixtures.object(SharedFixtures.fixture("gui/editor-defaults.json"));
        List<String> refused = new ArrayList<>();
        int checked = 0;
        for (JsonElement element : fixture.getAsJsonArray("documents")) {
            JsonObject entry = element.getAsJsonObject();
            String id = entry.get("id").getAsString();
            JsonObject document = entry.getAsJsonObject("document");
            List<String> problems = switch (entry.get("kind").getAsString()) {
                case "inventory" -> GuiDocument.parse(id, document).problems();
                case "menu" -> MenuDocument.parse(id, document.toString()).problems();
                case "hologram" -> HologramDocument.parse(id, document).problems();
                case "text-animation" -> TextAnimation.parse(id, document).problems();
                case "shop" -> ShopDocument.parse(id, document).problems();
                default -> { fail("No Java parser for kind " + entry.get("kind").getAsString()); yield List.of(); }
            };
            if (!problems.isEmpty()) refused.add(entry.get("name").getAsString() + ": " + problems);
            checked++;
        }
        assertTrue(refused.isEmpty(), () -> String.join("\n", refused));
        assertTrue(checked >= 9, "expected the editor's new documents, components, actions and variants");
    }
}

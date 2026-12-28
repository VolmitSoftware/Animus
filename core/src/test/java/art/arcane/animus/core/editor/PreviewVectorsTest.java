package art.arcane.animus.core.editor;

import art.arcane.animus.core.behavior.BehaviorPreviewTopics;
import art.arcane.animus.core.behavior.BehaviorRunPreviewTopics;
import art.arcane.animus.core.behavior.builtin.BuiltinPreviewTopics;
import art.arcane.animus.core.behavior.conversation.ConversationPreviewTopics;
import art.arcane.animus.core.behavior.state.StatePreviewTopics;
import art.arcane.animus.core.behavior.trigger.TriggerPreviewTopics;
import art.arcane.animus.core.gui.ChestPreviewTopics;
import art.arcane.animus.core.gui.GuiPreviewTopics;
import art.arcane.animus.core.gui.HoloPreviewTopics;
import art.arcane.animus.core.navigation.LongLegPreviewTopics;
import art.arcane.animus.core.navigation.PathPreviewTopics;
import art.arcane.animus.core.navigation.SeatPreviewTopics;
import art.arcane.animus.core.navigation.WalkPreviewTopics;
import art.arcane.animus.core.presentation.BodyPreviewTopics;
import art.arcane.animus.core.quest.QuestPreviewTopics;
import art.arcane.animus.core.recording.RecordingPreviewTopics;
import art.arcane.animus.core.rig.RigPreviewTopics;
import art.arcane.animus.core.shop.ShopPreviewTopics;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.function.Supplier;
import java.util.stream.Stream;
import org.junit.jupiter.api.DynamicTest;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestFactory;
import static org.junit.jupiter.api.Assertions.*;

/**
 * Compares {@code schema/fixtures/preview/<topic>.json} with what the plugin's own classes calculate. The web editor's
 * tests read the same files. After an intended change rewrite them with
 * {@code ./gradlew :core:editorStorageTest --tests '*PreviewVectorsTest' -Danimus.regenerateGolden=true}.
 */
class PreviewVectorsTest {
    private static final Map<String, Supplier<PreviewCases>> TOPICS = new LinkedHashMap<>();
    static {
        TOPICS.put("gui-expression", GuiPreviewTopics::expressions);
        TOPICS.put("behavior-expression", BehaviorPreviewTopics::expressions);
        TOPICS.put("behavior-run", BehaviorRunPreviewTopics::runs);
        TOPICS.put("builtin-steps", BuiltinPreviewTopics::steps);
        TOPICS.put("state", StatePreviewTopics::state);
        TOPICS.put("effect-place", BuiltinPreviewTopics::places);
        TOPICS.put("conversation", ConversationPreviewTopics::conversation);
        TOPICS.put("look", WalkPreviewTopics::look);
        TOPICS.put("walk-speed", WalkPreviewTopics::walkSpeed);
        TOPICS.put("route-order", WalkPreviewTopics::routeOrder);
        TOPICS.put("route-pause", WalkPreviewTopics::routePause);
        TOPICS.put("path", PathPreviewTopics::path);
        TOPICS.put("long-leg", LongLegPreviewTopics::legs);
        TOPICS.put("ride", SeatPreviewTopics::ride);
        TOPICS.put("resting", SeatPreviewTopics::resting);
        TOPICS.put("body-look", BodyPreviewTopics::look);
        TOPICS.put("speech", PlayerPreviewTopics::speech);
        TOPICS.put("click-order", TriggerPreviewTopics::clickOrder);
        TOPICS.put("reach", PlayerPreviewTopics::reach);
        TOPICS.put("proximity", TriggerPreviewTopics::proximity);
        TOPICS.put("viewers", PlayerPreviewTopics::viewers);
        TOPICS.put("schedule", PlayerPreviewTopics::schedule);
        TOPICS.put("quest-marks", QuestPreviewTopics::marks);
        TOPICS.put("hologram", HoloPreviewTopics::holograms);
        TOPICS.put("menu", HoloPreviewTopics::menus);
        TOPICS.put("chest", ChestPreviewTopics::chests);
        TOPICS.put("shop", ShopPreviewTopics::shops);
        TOPICS.put("rig-playback", RigPreviewTopics::rigs);
        TOPICS.put("numbers", NumberPreviewTopics::numbers);
        TOPICS.put("recording-play", RecordingPreviewTopics::recordings);
        TOPICS.put("command-scope", CommandScopePreviewTopics::scopes);
    }

    @TestFactory Stream<DynamicTest> topicsMatchThePlugin() {
        return TOPICS.entrySet().stream().map((Map.Entry<String, Supplier<PreviewCases>> topic) -> DynamicTest.dynamicTest(topic.getKey(), () -> {
            PreviewCases cases = topic.getValue().get();
            Path file = file(topic.getKey());
            if (Boolean.getBoolean("animus.regenerateGolden")) {
                Files.createDirectories(file.getParent());
                Files.writeString(file, cases.text());
            }
            List<String> differences = cases.differences(SharedFixtures.object(file));
            assertTrue(differences.isEmpty(), () -> topic.getKey() + " differs from the plugin:\n" + String.join("\n", differences));
        }));
    }

    @Test void everyFileHasATopic() throws IOException {
        try (Stream<Path> files = Files.list(file("x").getParent())) {
            assertEquals(TOPICS.keySet().stream().sorted().toList(), files.map((Path path) -> path.getFileName().toString().replace(".json", "")).sorted().toList());
        }
    }

    private static Path file(String topic) { return SharedFixtures.fixture("preview").resolve(topic + ".json"); }
}

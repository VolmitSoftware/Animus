package art.arcane.animus.core.migration;

import java.util.Map;
import art.arcane.animus.core.AnimusRuntime;
import art.arcane.animus.core.CatalogChange;
import art.arcane.animus.core.RuntimeEnvironment;
import art.arcane.animus.core.admin.Administration;
import art.arcane.animus.core.editor.DocumentKind;
import art.arcane.animus.core.npc.NpcDefinition;
import art.arcane.animus.core.npc.NpcRepository;
import art.arcane.animus.core.runtime.DefinitionSpec;
import art.arcane.animus.core.storage.DocumentStore;
import art.arcane.animus.core.storage.JsonDocuments;
import com.google.gson.JsonObject;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.Set;
import java.util.Optional;
import java.util.concurrent.atomic.AtomicBoolean;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import static org.junit.jupiter.api.Assertions.*;

class CitizensDropInTest {
    @TempDir Path root;
    private final AtomicBoolean citizens = new AtomicBoolean(false);
    private static final String SAVES = """
            npc:
              '1':
                uuid: 00000000-0000-0000-0000-000000000001
                name: Guard
                traits:
                  type: PLAYER
                  spawned: true
                  location: {world: world, x: 10.5, y: 64, z: -3.25, yaw: 90, pitch: 0}
                  sentinel: {health: 40, targets: [MONSTERS]}
                  waypoints: {provider: linear, linear: {points: []}}
              '2':
                uuid: 00000000-0000-0000-0000-000000000002
                name: Baker
                traits:
                  type: PLAYER
                  location: {world: world_nether, x: 1, y: 70, z: 2}
                  trader: {guiName: Bakery}
                  assignment: {assignment: baker_script}
              '3':
                uuid: 00000000-0000-0000-0000-000000000003
                name: Horse
                traits:
                  type: HORSE
                  spawned: false
                  location: {world: world, x: 3, y: 64, z: 4}
                  controllable: {enabled: true}
            """;

    @AfterEach void clearGuard() { CitizensGuard.clear(); }

    private CitizensDropIn dropIn(DocumentStore store, NpcRepository npcs) {
        return new CitizensDropIn(store, npcs, new CitizensDropIn.Host(Optional.of(root.resolve("plugins")), citizens::get, () -> false, () -> false));
    }

    private static String joined(List<String> lines) { return String.join("\n", lines); }

    /** The preview's reply, then what review lists for the staged preview: every detail the preview counted. */
    static String previewed(CitizensDropIn flow, String mode, Optional<String> label, Map<String, String> worlds, boolean factorGroups) throws IOException {
        List<String> lines = new ArrayList<>(flow.preview(mode, label, worlds, factorGroups));
        lines.addAll(flow.reviewApplied());
        return String.join("\n", lines);
    }

    @Test void findsNothingWithoutASaveAndSaysNothingOnStartup() throws Exception {
        try (DocumentStore store = new DocumentStore(root.resolve("plugins/Animus"))) {
            NpcRepository npcs = new NpcRepository(store); npcs.loadForStartup();
            assertTrue(dropIn(store, npcs).startupNotice().isEmpty());
            IOException missing = assertThrows(IOException.class, () -> dropIn(store, npcs).preview("reject", Optional.empty(), Map.of(), false));
            assertTrue(missing.getMessage().contains("No Citizens save found"));
        }
    }

    @Test void findsALeftOverCitizensSaveAndReportsTheNextCommand() throws Exception {
        Files.createDirectories(root.resolve("plugins/Citizens"));
        Files.writeString(root.resolve("plugins/Citizens/saves.yml"), SAVES);
        try (DocumentStore store = new DocumentStore(root.resolve("plugins/Animus"))) {
            NpcRepository npcs = new NpcRepository(store); npcs.loadForStartup();
            String notice = dropIn(store, npcs).startupNotice().orElseThrow();
            assertTrue(notice.contains("plugins/Citizens/saves.yml") && notice.contains("/animus import citizens"), notice);
            citizens.set(true);
            assertTrue(dropIn(store, npcs).startupNotice().orElseThrow().contains("Citizens is still enabled"));
        }
    }

    @Test void startupNoticeListsEverySourceItFinds() throws Exception {
        Files.createDirectories(root.resolve("plugins/Citizens"));
        Files.writeString(root.resolve("plugins/Citizens/saves.yml"), SAVES);
        Files.createDirectories(root.resolve("plugins/Shopkeepers/data"));
        Files.writeString(root.resolve("plugins/Shopkeepers/data/save.yml"), "data-version: 4\n");
        Files.createDirectories(root.resolve("plugins/dtlTraders"));
        Files.createDirectories(root.resolve("plugins/Builder/schematics"));
        try (DocumentStore store = new DocumentStore(root.resolve("plugins/Animus"))) {
            NpcRepository npcs = new NpcRepository(store); npcs.loadForStartup();
            String notice = dropIn(store, npcs).startupNotice().orElseThrow();
            for (String source : List.of("plugins/Citizens/saves.yml", "plugins/Shopkeepers/data/save.yml", "plugins/dtlTraders", "plugins/Builder/schematics"))
                assertTrue(notice.contains(source), notice);
            assertTrue(notice.contains("/animus import citizens"), notice);
        }
    }

    /** Each step ends with what to do next; apply finishes the flow. */
    @Test void everyStepEndsWithTheNextStepAndProgressFollowsTheFlow() throws Exception {
        Files.writeString(Files.createDirectories(root.resolve("plugins/Animus/imports")).resolve("saves.yml"), SAVES);
        try (DocumentStore store = new DocumentStore(root.resolve("plugins/Animus"))) {
            NpcRepository npcs = new NpcRepository(store); npcs.loadForStartup();
            CitizensDropIn flow = dropIn(store, npcs);
            CitizensDropIn.Progress found = flow.progress();
            assertEquals(CitizensDropIn.Phase.FOUND, found.phase());
            assertEquals(Optional.of("imports/saves.yml"), found.source());

            List<String> staged = flow.preview("reject", Optional.empty(), Map.of(), false);
            assertEquals(CitizensDropIn.NEXT_STAGED, staged.getLast());
            assertEquals(CitizensDropIn.Phase.STAGED, flow.progress().phase());

            List<String> applied = flow.applyStaged();
            assertEquals("Next: see what converted with /animus import citizens review; undo the import with /animus import citizens rollback", applied.getLast(), joined(applied));
            assertEquals(1, applied.stream().filter((String line) -> line.startsWith("Next: ")).count(), joined(applied));
            assertEquals(CitizensDropIn.Phase.DONE, flow.progress().phase(), "apply leaves nothing to turn on");
            assertTrue(flow.startupNotice().isEmpty());

            List<String> review = flow.reviewApplied();
            assertEquals("Undo the import with /animus import citizens rollback", review.getLast(), joined(review));
            for (List<String> reply : List.of(staged, applied, review))
                for (String line : reply) assertFalse(line.toLowerCase(java.util.Locale.ROOT).startsWith("next ") || line.contains("; next "), line);
        }
    }

    /** An import staged before an upgrade changed the converter is refused at apply, with the step that stages it again. */
    @Test void applyingAnImportStagedByAnOlderConverterSaysToPreviewAgain() throws Exception {
        Files.writeString(Files.createDirectories(root.resolve("plugins/Animus/imports")).resolve("saves.yml"), SAVES);
        try (DocumentStore store = new DocumentStore(root.resolve("plugins/Animus"))) {
            NpcRepository npcs = new NpcRepository(store); npcs.loadForStartup();
            CitizensDropIn flow = dropIn(store, npcs);
            flow.preview("reject", Optional.empty(), Map.of(), false);
            String importId = art.arcane.animus.core.storage.JsonDocuments.object(store.read(CitizensDropIn.STATE)).get("importId").getAsString();
            OlderPreviews.age(store.resolve("imports/" + importId));
            IOException refused = assertThrows(IOException.class, flow::applyStaged);
            assertTrue(refused.getMessage().startsWith(OlderPreviews.refusal(importId)), refused.getMessage());
            assertTrue(refused.getMessage().endsWith(" is schemaVersion 1, this one writes 2; run /animus import citizens preview again, then /animus import citizens apply"), refused.getMessage());
            assertTrue(npcs.reload().isEmpty());
            assertTrue(npcs.all().isEmpty(), "nothing was installed");
            assertEquals(CitizensDropIn.Phase.STAGED, flow.progress().phase(), "the flow can stage again");
        }
    }

    @Test void progressIsNoneWithoutData() throws Exception {
        try (DocumentStore store = new DocumentStore(root.resolve("plugins/Animus"))) {
            NpcRepository npcs = new NpcRepository(store); npcs.loadForStartup();
            CitizensDropIn.Progress progress = dropIn(store, npcs).progress();
            assertEquals(CitizensDropIn.Phase.NONE, progress.phase());
            assertTrue(progress.source().isEmpty());
        }
    }

    @Test void applyTurnsOnEverythingThatConvertedAndRollbackUndoesTheWholeMigration() throws Exception {
        Files.createDirectories(root.resolve("plugins/Animus/imports/dtltraders/shops/Bakery"));
        Files.writeString(root.resolve("plugins/Animus/imports/dtltraders/shops/Bakery/Bakery.yml"), ShopImporterTest.BAKERY);
        Files.writeString(root.resolve("plugins/Animus/imports/saves.yml"), SAVES);
        Files.createDirectories(root.resolve("plugins/Builder/schematics"));
        Files.write(root.resolve("plugins/Builder/schematics/hut.schem"), new byte[]{1, 2, 3});
        Files.write(root.resolve("plugins/Builder/schematics/old.schematic"), new byte[]{4});
        try (DocumentStore store = new DocumentStore(root.resolve("plugins/Animus"))) {
            NpcRepository npcs = new NpcRepository(store); npcs.loadForStartup();
            CitizensDropIn flow = dropIn(store, npcs);
            String staged = previewed(flow, "reject", Optional.empty(), Map.of(), false);
            assertTrue(staged.contains("3 NPCs, 3 valid"), staged);
            assertTrue(staged.contains("Folders: npcs/world/ 2, npcs/world_nether/ 1"), staged);
            assertTrue(staged.contains("1 shops"), staged);
            assertFalse(staged.contains("accept"), staged);
            assertTrue(staged.contains("Kept, not converted (needs an integration): assignment 1, sentinel 1\n"), staged);
            assertTrue(staged.contains("1 .schem/.nbt files") && staged.contains("1 old .schematic"), staged);
            assertTrue(staged.endsWith("Next: /animus import citizens apply, or /animus import citizens discard"), staged);
            assertTrue(npcs.all().isEmpty());
            assertTrue(flow.startupNotice().orElseThrow().contains("staged, not applied"));

            citizens.set(true);
            IOException refused = assertThrows(IOException.class, () -> flow.applyStaged());
            assertTrue(refused.getMessage().contains("Citizens is still enabled"));
            citizens.set(false);

            String applied = joined(flow.applyStaged());
            assertTrue(applied.contains("Shops installed") && applied.contains("NPCs spawn with their patrols, schedules, combat, riding, shops and builds on"), applied);
            assertEquals(3, npcs.all().size());
            NpcDefinition guard = npcs.find("citizens-1").orElseThrow();
            assertEquals("npcs/world/citizens-1.json", guard.path());
            assertTrue(guard.spawned());
            assertEquals(10.5, guard.json().getAsJsonObject("position").get("x").getAsDouble());
            assertNotNull(store.read("shops/dtltraders/bakery.json"));
            assertTrue(Files.exists(store.resolve("schematics/hut.schem")));
            assertThrows(IOException.class, () -> flow.preview("reject", Optional.empty(), Map.of(), false));

            String review = joined(flow.reviewApplied());
            assertTrue(review.contains("Kept, not converted (needs an integration): assignment 1, sentinel 1 https://docs.") && !review.contains("waypoints 1"), "an empty waypoint set is not a kept route: " + review);
            assertFalse(review.contains("accept") || review.contains("Waiting"), review);

            JsonObject armed = guard.json().getAsJsonObject("modules").getAsJsonObject("animus:combat");
            assertTrue(armed.get("enabled").getAsBoolean() && !armed.has("reviewAccepted"), armed.toString());
            assertTrue(art.arcane.animus.core.combat.CombatSettings.active(guard).isPresent(), "the guard fights after apply alone");
            assertTrue(npcs.find("citizens-2").orElseThrow().spawned());
            assertFalse(npcs.find("citizens-3").orElseThrow().spawned(), "Citizens had it despawned");
            JsonObject horse = npcs.find("citizens-3").orElseThrow().json().getAsJsonObject("modules");
            assertTrue(horse.getAsJsonObject("animus:riding").get("enabled").getAsBoolean());
            assertTrue(art.arcane.animus.core.shop.ShopBinding.of(npcs.find("citizens-2").orElseThrow()).isPresent(), "the shop opens after apply alone");
            assertTrue(flow.startupNotice().isEmpty());

            citizens.set(true);
            CitizensGuard.install(citizens::get);
            assertFalse(DefinitionSpec.spawned(npcs.find("citizens-1").orElseThrow()), "Citizens running holds imported NPCs");
            citizens.set(false);
            assertTrue(DefinitionSpec.spawned(npcs.find("citizens-1").orElseThrow()));

            String rolledBack = joined(flow.rollbackApplied());
            assertTrue(rolledBack.contains("undone"), rolledBack);
            assertTrue(npcs.all().isEmpty());
            assertNull(store.read("npcs/world/citizens-1.json"));
            assertNull(store.read("shops/dtltraders/bakery.json"));
            assertFalse(Files.exists(store.resolve("schematics/hut.schem")));
            assertFalse(Files.exists(store.resolve("npcs/world")) || Files.exists(store.resolve("shops/dtltraders")), "rollback leaves no empty folders behind");

            flow.applyStaged();
            assertEquals(3, npcs.all().size());
        }
    }

    /** The preview is one line per source and the Next line; review shows the staged details; discard drops the preview. */
    @Test void thePreviewSumsUpEachSourceAndReviewShowsTheStagedDetails() throws Exception {
        Files.createDirectories(root.resolve("plugins/Animus/imports/dtltraders/shops/Bakery"));
        Files.writeString(root.resolve("plugins/Animus/imports/dtltraders/shops/Bakery/Bakery.yml"), ShopImporterTest.BAKERY);
        Files.writeString(root.resolve("plugins/Animus/imports/saves.yml"), SAVES);
        Files.createDirectories(root.resolve("plugins/Builder/schematics"));
        Files.write(root.resolve("plugins/Builder/schematics/hut.schem"), new byte[]{1, 2, 3});
        try (DocumentStore store = new DocumentStore(root.resolve("plugins/Animus"))) {
            NpcRepository npcs = new NpcRepository(store); npcs.loadForStartup();
            CitizensDropIn flow = dropIn(store, npcs);
            List<String> staged = flow.preview("reject", Optional.empty(), Map.of(), false);
            assertEquals(List.of("Citizens: 3 NPCs, 1 schematic; kept, not converted: assignment 1, sentinel 1",
                    "dtlTraders: 1 shop, 5 entries, 0 issues",
                    "Next: /animus import citizens review, then /animus import citizens apply"), staged, joined(staged));

            String review = joined(flow.reviewApplied());
            assertTrue(review.startsWith("Staged, not installed:"), review);
            assertTrue(review.contains("Folders: npcs/world/ 2, npcs/world_nether/ 1") && review.contains("Kept, not converted (needs an integration): assignment 1, sentinel 1"), review);
            assertTrue(review.endsWith("Next: /animus import citizens apply, or /animus import citizens discard"), review);

            assertEquals(List.of(art.arcane.animus.core.text.Palette.success("Discarded the staged preview; nothing was installed")), flow.discardStaged());
            assertEquals(CitizensDropIn.Phase.FOUND, flow.progress().phase());
            IOException nothing = assertThrows(IOException.class, flow::applyStaged);
            assertTrue(nothing.getMessage().contains("Nothing staged"), nothing.getMessage());

            flow.preview("reject", Optional.empty(), Map.of(), false);
            flow.applyStaged();
            IOException applied = assertThrows(IOException.class, flow::discardStaged);
            assertEquals("The import is installed; /animus import citizens rollback undoes it", applied.getMessage());
        }
    }

    /** A broken NPC the import never wrote is counted after the rollback, never named as one it restored. */
    @Test void anImportRollbackCountsABrokenFileItDidNotTouch() throws Exception {
        Files.writeString(Files.createDirectories(root.resolve("plugins/Animus/imports")).resolve("saves.yml"), SAVES);
        try (DocumentStore store = new DocumentStore(root.resolve("plugins/Animus"))) {
            NpcRepository npcs = new NpcRepository(store); npcs.loadForStartup();
            CitizensDropIn flow = dropIn(store, npcs);
            flow.preview("reject", Optional.empty(), Map.of(), false);
            flow.applyStaged();
            Files.createDirectories(store.resolve("npcs/town"));
            Files.writeString(store.resolve("npcs/town/fern.json"), FERN);
            String rolledBack = art.arcane.animus.core.text.RichText.plain(joined(flow.rollbackApplied()));
            assertTrue(rolledBack.contains("Citizens import undone"), rolledBack);
            assertTrue(rolledBack.contains("1 other file cannot load; /animus validate names it."), rolledBack);
            assertFalse(rolledBack.contains("Fern"), rolledBack);
        }
    }

    static final String FERN = "{\"schemaVersion\":2,\"revision\":1,\"uuid\":\"0a1b2c3d-0000-4000-8000-0000000000f0\",\"id\":\"fern\",\"group\":\"town\",\"name\":\"Fern\","
            + "\"type\":\"minecraft:player\",\"spawned\":false,\"position\":{\"world\":\"world\",\"x\":0,\"y\":\"high\",\"z\":0,\"yaw\":0,\"pitch\":0}}";

    /** A guard that died for good after apply is Animus's own write: rollback undoes the death, then the import. */
    @Test void rollbackUndoesADeathAnimusRecordedOnAnImportedNpc() throws Exception {
        Files.writeString(Files.createDirectories(root.resolve("plugins/Animus/imports")).resolve("saves.yml"), SAVES);
        try (DocumentStore store = new DocumentStore(root.resolve("plugins/Animus"))) {
            NpcRepository npcs = new NpcRepository(store); npcs.loadForStartup();
            CitizensDropIn flow = dropIn(store, npcs);
            flow.preview("reject", Optional.empty(), Map.of(), false);
            flow.applyStaged();
            NpcDefinition guard = npcs.find("citizens-1").orElseThrow();
            assertTrue(art.arcane.animus.core.runtime.HealthRecords.markDead(npcs, store, guard.uuid()).isPresent());
            String rolledBack = joined(flow.rollbackApplied());
            assertTrue(rolledBack.contains("Citizens import undone"), rolledBack);
            assertTrue(npcs.all().isEmpty(), rolledBack);
        }
    }

    /** An edit someone made to an imported NPC stops the rollback, and the reply names that edit with the command that undoes it. */
    @Test void aRollbackStoppedByAnEditNamesThatEditsRollback() throws Exception {
        Files.writeString(Files.createDirectories(root.resolve("plugins/Animus/imports")).resolve("saves.yml"), SAVES);
        try (DocumentStore store = new DocumentStore(root.resolve("plugins/Animus"))) {
            NpcRepository npcs = new NpcRepository(store); npcs.loadForStartup();
            CitizensDropIn flow = dropIn(store, npcs);
            flow.preview("reject", Optional.empty(), Map.of(), false);
            flow.applyStaged();
            NpcRepository.Draft draft = npcs.draft("citizens-2");
            JsonObject renamed = draft.document();
            renamed.addProperty("name", "Head Baker");
            String edit = npcs.apply(new NpcRepository.Draft(draft.path(), draft.expectedHash(), draft.expectedRevision(), renamed));
            List<String> stopped = flow.rollbackApplied();
            String text = joined(stopped);
            assertTrue(text.contains("Rollback stopped: NPC Head Baker changed after the import"), text);
            assertFalse(text.contains("npcs/") || text.contains("/animus reload"), "no file path, no advice that does not help: " + text);
            assertEquals("Next: /animus rollback " + edit.substring(0, 8) + ", then /animus import citizens rollback", stopped.getLast(), text);
            assertEquals(3, npcs.all().size(), "nothing is half undone");

            store.rollback(edit);
            npcs.reloadAfterRollback();
            String undone = joined(flow.rollbackApplied());
            assertTrue(undone.contains("Citizens import undone"), undone);
            assertTrue(npcs.all().isEmpty());
        }
    }

    /** A record that does not convert is named in the preview and review and left out; the others install. */
    @Test void aRecordThatDoesNotConvertIsSkippedAndNamedWhileTheOthersInstall() throws Exception {
        Files.writeString(Files.createDirectories(root.resolve("plugins/Animus/imports")).resolve("saves.yml"), SAVES + """
                  '4':
                    uuid: 00000000-0000-0000-0000-000000000004
                    name: Ghost
                    traits:
                      type: PLAYER
                """);
        try (DocumentStore store = new DocumentStore(root.resolve("plugins/Animus"))) {
            NpcRepository npcs = new NpcRepository(store); npcs.loadForStartup();
            CitizensDropIn flow = dropIn(store, npcs);
            List<String> staged = flow.preview("reject", Optional.empty(), Map.of(), false);
            assertTrue(staged.getFirst().startsWith("Citizens: 3 NPCs (1 skipped)"), joined(staged));
            assertTrue(staged.get(1).startsWith("Skipped citizens-4 Ghost: $.position.world"), joined(staged));
            assertTrue(joined(flow.reviewApplied()).contains("Skipped citizens-4 Ghost: $.position.world"));
            String applied = joined(flow.applyStaged());
            assertEquals(3, npcs.all().size(), applied);
            assertTrue(npcs.find("citizens-4").isEmpty());
            String review = joined(flow.reviewApplied());
            assertTrue(review.contains("3 NPCs installed") && review.contains("Skipped citizens-4 Ghost: $.position.world"), review);
        }
    }

    /** Fields that did not convert are counted per trait under their report status, with the first warnings. */
    @Test void keptFieldsAreCountedByTraitAndStatusWithTheFirstWarnings() throws Exception {
        Files.writeString(Files.createDirectories(root.resolve("plugins/Animus/imports")).resolve("saves.yml"), """
                npc:
                  '1':
                    uuid: 00000000-0000-0000-0000-000000000031
                    name: Miller
                    traits:
                      type: PLAYER
                      location: {world: world, x: 1, y: 64, z: 1}
                      mystery: {answer: 42}
                      assignment: {assignment: mill_script}
                  '2':
                    uuid: 00000000-0000-0000-0000-000000000032
                    name: Rider
                    traits:
                      type: PLAYER
                      location: {world: world, x: 2, y: 64, z: 2}
                      mystery: {answer: 1}
                      mounttrait: {mountedon: '00000000-0000-0000-0000-0000000000ff'}
                """);
        try (DocumentStore store = new DocumentStore(root.resolve("plugins/Animus"))) {
            NpcRepository npcs = new NpcRepository(store); npcs.loadForStartup();
            CitizensDropIn flow = dropIn(store, npcs);
            List<String> staged = flow.preview("reject", Optional.empty(), Map.of(), false);
            assertEquals("Citizens: 2 NPCs; kept, not converted: mystery 2, assignment 1", staged.getFirst(), joined(staged));
            String review = joined(flow.reviewApplied());
            for (String line : List.of("Kept, not converted (needs an integration): assignment 1",
                    "Kept, not converted (no Animus equivalent): mystery 2", "Warning: citizens-2: /traits/mounttrait/mountedon NPC reference missing"))
                assertTrue(review.contains(line), line + " in " + review);
            flow.applyStaged();
            String applied = joined(flow.reviewApplied());
            assertTrue(applied.contains("Kept, not converted (no Animus equivalent): mystery 2 https://docs."), applied);
            assertTrue(applied.contains("Warning: citizens-2: /traits/mounttrait/mountedon NPC reference missing"), applied);
        }
    }

    /** A rollback stopped by a later edit leaves the allow-list and the copied schematics until it finishes. */
    @Test void aStoppedRollbackKeepsTheCopiedSchematicsAndTheCommandNamespaces() throws Exception {
        Files.writeString(Files.createDirectories(root.resolve("plugins/Animus/imports")).resolve("saves.yml"), PATROLS);
        Files.createDirectories(root.resolve("plugins/Builder/schematics"));
        Files.write(root.resolve("plugins/Builder/schematics/hut.schem"), new byte[]{1, 2, 3});
        Path config = root.resolve("plugins/Animus/config.toml");
        try (DocumentStore store = new DocumentStore(root.resolve("plugins/Animus"))) {
            NpcRepository npcs = new NpcRepository(store); npcs.loadForStartup();
            CitizensDropIn flow = dropIn(store, npcs);
            flow.preview("reject", Optional.empty(), Map.of(), false);
            flow.applyStaged();
            assertTrue(Files.exists(store.resolve("schematics/hut.schem")));
            assertTrue(Files.readString(config).contains("\"citizens\""), Files.readString(config));
            NpcRepository.Draft draft = npcs.draft("citizens-5");
            JsonObject renamed = draft.document();
            renamed.addProperty("name", "Night Watch");
            String edit = npcs.apply(new NpcRepository.Draft(draft.path(), draft.expectedHash(), draft.expectedRevision(), renamed));
            String stopped = joined(flow.rollbackApplied());
            assertTrue(stopped.contains("Rollback stopped"), stopped);
            assertTrue(Files.exists(store.resolve("schematics/hut.schem")), stopped);
            assertTrue(Files.readString(config).contains("\"citizens\""), "the imported commands still need their namespace");

            store.rollback(edit);
            npcs.reloadAfterRollback();
            String undone = joined(flow.rollbackApplied());
            assertTrue(undone.contains("Citizens import undone"), undone);
            assertFalse(Files.exists(store.resolve("schematics/hut.schem")), undone);
            assertFalse(Files.readString(config).contains("\"citizens\""), Files.readString(config));
        }
    }

    /** While the import can be undone, rotation keeps the receipt of a later edit to an imported NPC, so that edit can be undone first. */
    @Test void backupRotationKeepsLaterEditsOfImportedNpcsWhileTheImportCanBeUndone() throws Exception {
        Files.writeString(Files.createDirectories(root.resolve("plugins/Animus/imports")).resolve("saves.yml"), SAVES);
        try (DocumentStore store = new DocumentStore(root.resolve("plugins/Animus"))) {
            NpcRepository npcs = new NpcRepository(store); npcs.loadForStartup();
            CitizensDropIn flow = dropIn(store, npcs);
            flow.preview("reject", Optional.empty(), Map.of(), false);
            flow.applyStaged();
            String unrelated = store.commit(List.of(new DocumentStore.Change("npcs/town/fern.json", "missing", FERN)));
            NpcRepository.Draft draft = npcs.draft("citizens-2");
            JsonObject renamed = draft.document();
            renamed.addProperty("name", "Head Baker");
            String edit = npcs.apply(new NpcRepository.Draft(draft.path(), draft.expectedHash(), draft.expectedRevision(), renamed));
            Set<String> pinned = CitizensDropIn.pinned(store);
            assertTrue(pinned.contains(edit), pinned.toString());
            assertFalse(pinned.contains(unrelated), pinned.toString());
            Files.setLastModifiedTime(store.resolve("backups/" + unrelated + ".json"), java.nio.file.attribute.FileTime.from(java.time.Instant.EPOCH));
            store.rotateBackups(1, java.time.Duration.ofDays(1), pinned, java.time.Instant.now().plus(java.time.Duration.ofDays(30)));
            assertTrue(Files.exists(store.resolve("backups/" + edit + ".json")));
            assertFalse(Files.exists(store.resolve("backups/" + unrelated + ".json")), "a receipt the import does not need rotates out");
            List<String> stopped = flow.rollbackApplied();
            assertEquals("Next: /animus rollback " + edit.substring(0, 8) + ", then /animus import citizens rollback", stopped.getLast(), joined(stopped));
        }
    }

    /** A save over one transaction's 10000 entries installs in several journaled transactions that one rollback undoes. */
    @Test void aSaveTooLargeForOneTransactionInstallsInPartsThatOneRollbackUndoes() throws Exception {
        StringBuilder save = new StringBuilder("npc:\n");
        for (int id = 0; id < 5000; id++)
            save.append("  '").append(id).append("':\n    name: Villager ").append(id).append("\n    traits:\n      type: PLAYER\n      location: {world: world, x: ").append(id).append(", y: 64, z: 0}\n");
        Files.writeString(Files.createDirectories(root.resolve("plugins/Animus/imports")).resolve("saves.yml"), save.toString());
        try (DocumentStore store = new DocumentStore(root.resolve("plugins/Animus"))) {
            NpcRepository npcs = new NpcRepository(store); npcs.loadForStartup();
            CitizensDropIn flow = dropIn(store, npcs);
            flow.preview("reject", Optional.empty(), Map.of(), false);
            String applied = joined(flow.applyStaged());
            assertEquals(5000, npcs.all().size(), applied);
            assertEquals(2, JsonDocuments.object(store.read(CitizensDropIn.STATE)).getAsJsonArray("transactions").size(), applied);
            String undone = joined(flow.rollbackApplied());
            assertTrue(undone.contains("Citizens import undone"), undone);
            assertTrue(npcs.all().isEmpty());
        }
    }

    @Test void applyAndReviewSayWhenMoreGuardsAreImportedThanMayFightAtOnce() throws Exception {
        Files.createDirectories(root.resolve("plugins/Animus/imports"));
        Files.writeString(root.resolve("plugins/Animus/imports/saves.yml"), """
                npc:
                  '1':
                    uuid: 00000000-0000-0000-0000-000000000011
                    name: North
                    traits:
                      type: PLAYER
                      spawned: true
                      location: {world: world, x: 1, y: 64, z: 1}
                      sentinel: {health: 20, targets: [MONSTERS]}
                  '2':
                    uuid: 00000000-0000-0000-0000-000000000012
                    name: South
                    traits:
                      type: PLAYER
                      spawned: true
                      location: {world: world, x: 9, y: 64, z: 9}
                      sentinel: {health: 20, targets: [MONSTERS]}
                """);
        try (DocumentStore store = new DocumentStore(root.resolve("plugins/Animus"))) {
            NpcRepository npcs = new NpcRepository(store); npcs.loadForStartup();
            CitizensDropIn flow = dropIn(store, npcs).combatLimit(1);
            flow.preview("reject", Optional.empty(), Map.of(), false);
            String applied = joined(flow.applyStaged());
            assertTrue(applied.contains("Combat: 2 guards imported, at most 1 fight or scan at once ([combat] maximumNpcs)"), applied);
            String review = joined(flow.reviewApplied());
            assertTrue(review.contains("Combat capacity: 2 guards, at most 1 fight or scan at once ([combat] maximumNpcs)"), review);
            String roomy = joined(dropIn(store, npcs).combatLimit(256).reviewApplied());
            assertFalse(roomy.contains("fight or scan at once"), roomy);
        }
    }

    @Test void previewSaysHowManyMobSkinsAreKeptForReview() throws Exception {
        Files.createDirectories(root.resolve("plugins/Animus/imports"));
        Files.writeString(root.resolve("plugins/Animus/imports/saves.yml"), """
                npc:
                  '1':
                    uuid: 00000000-0000-0000-0000-000000000021
                    name: Hopper
                    traits:
                      type: FROG
                      spawned: true
                      location: {world: world, x: 1, y: 64, z: 1}
                      skintrait: {textureRaw: frog, signature: signed}
                """);
        try (DocumentStore store = new DocumentStore(root.resolve("plugins/Animus"))) {
            NpcRepository npcs = new NpcRepository(store); npcs.loadForStartup();
            String preview = previewed(dropIn(store, npcs), "reject", Optional.empty(), Map.of(), false);
            assertTrue(preview.contains("1 NPCs, 1 valid") && preview.contains("1 skins on non-player NPCs unused"), preview);
        }
    }

    /** Citizens writes a waypoints trait with only its provider, and no points, for most NPCs; there is no route to keep. */
    @Test void anEmptyWaypointSetIsNotCountedAsKeptButNotConverted() throws IOException {
        JsonObject empty = JsonDocuments.object("""
                {"modules": {"citizens:review": {"waypoints": {"provider": "linear"}}}}""");
        JsonObject guided = JsonDocuments.object("""
                {"modules": {"citizens:review": {"waypoints": {"provider": "guided", "guided": {"distance": 12.0}}}}}""");
        JsonObject points = JsonDocuments.object("""
                {"modules": {"citizens:review": {"waypoints": {"provider": "linear", "linear": {"points": [{"location": {"world": "w", "x": 1, "y": 2, "z": 3}}]}}}}}""");
        assertEquals(java.util.Map.of(), CitizensDropIn.preserved(List.of(empty, guided)));
        assertEquals(java.util.Map.of("waypoints", 1), CitizensDropIn.preserved(List.of(empty, guided, points)));
    }

    @Test void worldMappingsAndModesPassThroughToTheReviewedPlan() throws Exception {
        Files.createDirectories(root.resolve("plugins/Animus/imports"));
        Files.writeString(root.resolve("plugins/Animus/imports/saves.yml"), SAVES);
        try (DocumentStore store = new DocumentStore(root.resolve("plugins/Animus"))) {
            NpcRepository npcs = new NpcRepository(store); npcs.loadForStartup();
            CitizensDropIn flow = dropIn(store, npcs);
            String staged = previewed(flow, "duplicate", Optional.of("copy"), Map.of("world", "survival"), false);
            assertTrue(staged.contains("Folders: npcs/survival/ 2, npcs/world_nether/ 1") && staged.contains("Application duplicate"), staged);
            flow.applyStaged();
            assertEquals("copy-copy", npcs.find("citizens-1-copy").orElseThrow().group());
            assertEquals("survival", npcs.find("citizens-1-copy").orElseThrow().json().getAsJsonObject("position").get("world").getAsString());
            assertThrows(IOException.class, () -> flow.preview("bogus", Optional.empty(), Map.of(), false));
            assertTrue(JsonDocuments.object(store.read(CitizensDropIn.STATE)).get("state").getAsString().equals("applied"));
        }
    }

    private static final String PATROLS = """
            npc:
              '5':
                uuid: 00000000-0000-0000-0000-000000000005
                name: Watchman
                traits:
                  type: PLAYER
                  spawned: true
                  location: {world: world, x: 0.5, y: 64, z: 0.5}
                  lookclose: {enabled: true, range: 6.0}
                  waypoints:
                    provider: linear
                    linear:
                      points:
                      - location: {world: world, x: 4, y: 64, z: 0}
                        triggers: [{type: delay, delay: 40}]
                      - location: {world: world, x: 4, y: 64, z: 8}
                  text: {text: ['Evening.'], talk-close: true}
                  commandtrait:
                    commands:
                      '0': {command: 'give <p> minecraft:torch 1', hand: RIGHT}
            """;

    @Test void theConvertedLineCountsOnlyLookCloseThatIsOnAndKeepsGuidePointsApart() throws IOException {
        List<JsonObject> definitions = List.of(
                JsonDocuments.object("{\"modules\":{\"animus:look-close\":{\"enabled\":true},\"animus:navigation\":{\"points\":[{},{},{}],\"guides\":[{},{}]}}}"),
                JsonDocuments.object("{\"modules\":{\"animus:look-close\":{\"enabled\":false}}}"),
                JsonDocuments.object("{\"modules\":{\"animus:look-close\":{}}}"));
        assertEquals("Converted: 1 patrol routes (3 waypoints, 2 guide points), look-close on 2 NPCs, 0 text and 0 command behaviors", CitizensDropIn.converted(definitions));
    }

    private static final String TRADERS = """
            npc:
              '0':
                name: Vulnerable
                uuid: 0a1b2c3d-0000-4000-8000-000000000900
                metadata: {protected: false}
                traits:
                  type: PLAYER
                  spawned: true
                  location: {world: world, x: 6.5, y: 61.0, z: 6.5}
                  trader: {}
              '1':
                name: Protected
                uuid: 0a1b2c3d-0000-4000-8000-000000000901
                traits:
                  type: PLAYER
                  spawned: true
                  location: {world: world, x: -6.5, y: 61.0, z: 6.5}
                  trader: {}
            """;

    /** Citizens' {@code /npc vulnerable} NPC takes damage after import; one left protected (the default) does not, and the review says so. */
    @Test void aVulnerableCitizensNpcIsKillableAndTheReviewCountsProtectedOnes() throws Exception {
        Files.createDirectories(root.resolve("plugins/Animus/imports"));
        Files.writeString(root.resolve("plugins/Animus/imports/saves.yml"), TRADERS);
        try (DocumentStore store = new DocumentStore(root.resolve("plugins/Animus"))) {
            NpcRepository npcs = new NpcRepository(store); npcs.loadForStartup();
            CitizensDropIn flow = dropIn(store, npcs);
            String health = "Health: 1 NPC can be hurt and die; 1 NPC stays protected from damage as in Citizens (/animus npc health <npc> setting=killable value=on)";
            String staged = previewed(flow, "reject", Optional.empty(), Map.of(), false);
            assertTrue(staged.contains(health), staged);
            flow.applyStaged();
            JsonObject vulnerable = npcs.find("citizens-0").orElseThrow().json().getAsJsonObject("modules");
            assertTrue(vulnerable.getAsJsonObject("animus:health").get("killable").getAsBoolean(), vulnerable.toString());
            assertTrue(art.arcane.animus.core.combat.CombatSettings.parse(npcs.find("citizens-0").orElseThrow().json()).isPresent(), "the vulnerable NPC takes hits");
            JsonObject kept = npcs.find("citizens-1").orElseThrow().json().getAsJsonObject("modules");
            assertFalse(kept.has("animus:health") && kept.getAsJsonObject("animus:health").get("killable").getAsBoolean(), kept.toString());
            assertTrue(joined(flow.reviewApplied()).contains(health));
        }
    }

    @Test void patrolsRunAfterApplyAndGeneratedBehaviorsInstallAndRollBack() throws Exception {
        Files.createDirectories(root.resolve("plugins/Animus/imports"));
        Files.writeString(root.resolve("plugins/Animus/imports/saves.yml"), PATROLS);
        try (DocumentStore store = new DocumentStore(root.resolve("plugins/Animus"))) {
            NpcRepository npcs = new NpcRepository(store); npcs.loadForStartup();
            CitizensDropIn flow = dropIn(store, npcs);
            String staged = previewed(flow, "reject", Optional.empty(), Map.of(), false);
            assertTrue(staged.contains("Converted: 1 patrol routes (2 waypoints, 0 guide points), look-close on 1 NPCs, 1 text and 1 command behaviors"), staged);
            assertTrue(staged.contains("Kept, not converted: nothing"), staged);
            assertTrue(staged.contains("Commands: 1 imported behaviors and shops run commands as they did before (such as citizens:commands-5/watchman-commands); apply allows citizens in [behaviors.actions] commandNamespaces"), staged);

            String applied = joined(flow.applyStaged());
            assertTrue(applied.contains("Text and command behaviors in behaviors/citizens/ run now"), applied);
            assertNotNull(store.read("behaviors/citizens/text-5/watchman-talk.json"));
            assertNotNull(store.read("behaviors/citizens/commands-5/watchman-commands.json"));
            NpcDefinition watchman = npcs.find("citizens-5").orElseThrow();
            assertEquals(List.of("citizens:text-5/watchman-talk", "citizens:commands-5/watchman-commands"), List.of(watchman.json().getAsJsonArray("behaviors").get(0).getAsString(), watchman.json().getAsJsonArray("behaviors").get(1).getAsString()));
            assertTrue(watchman.spawned());
            JsonObject modules = watchman.json().getAsJsonObject("modules");
            JsonObject navigation = modules.getAsJsonObject("animus:navigation");
            assertTrue(navigation.get("enabled").getAsBoolean() && !navigation.has("reviewAccepted"), navigation.toString());
            assertTrue(art.arcane.animus.core.navigation.WaypointSettings.parse(watchman).isPresent(), "the patrol walks after apply alone");
            assertTrue(modules.getAsJsonObject("animus:look-close").get("enabled").getAsBoolean());

            String review = joined(flow.reviewApplied());
            assertTrue(review.contains("Commands: the import added citizens to [behaviors.actions] commandNamespaces; rollback removes it"), review);

            flow.rollbackApplied();
            assertTrue(npcs.all().isEmpty());
            assertNull(store.read("behaviors/citizens/text-5/watchman-talk.json"));
            assertNull(store.read("behaviors/citizens/commands-5/watchman-commands.json"));
        }
    }

    /**
     * The preview names the namespaces command behaviors need; apply adds exactly those to config.toml, so imported commands run
     * as they did under Citizens while other namespaces stay as the operator set them, and rollback takes them out.
     */
    @Test void applyAllowsTheImportedCommandNamespacesAndRollbackRemovesThem() throws Exception {
        Files.createDirectories(root.resolve("plugins/Animus/imports"));
        Files.writeString(root.resolve("plugins/Animus/imports/saves.yml"), PATROLS);
        Path config = root.resolve("plugins/Animus/config.toml");
        String original = """
                # Server notes stay.

                [behaviors.actions]
                # Who may run commands.
                commandNamespaces = ["quests"]
                actionsPerTick = 64
                """;
        Files.writeString(config, original);
        try (DocumentStore store = new DocumentStore(root.resolve("plugins/Animus"))) {
            NpcRepository npcs = new NpcRepository(store); npcs.loadForStartup();
            CitizensDropIn flow = dropIn(store, npcs);
            String staged = joined(flow.preview("reject", Optional.empty(), Map.of(), false));
            assertTrue(staged.contains("apply allows citizens in [behaviors.actions] commandNamespaces"), staged);
            assertEquals(List.of("citizens"), flow.commandGrants());
            assertEquals(original, Files.readString(config), "staging changes nothing");

            String applied = joined(flow.applyStaged());
            assertTrue(applied.contains("Commands: added citizens to config.toml [behaviors.actions] commandNamespaces"), applied);
            assertTrue(flow.settingsChanged());
            assertEquals(List.of(), flow.commandGrants(), "nothing is left to grant once applied");
            String allowed = Files.readString(config);
            assertTrue(allowed.contains("commandNamespaces = [\"quests\", \"citizens\"]"), allowed);
            assertTrue(allowed.contains("# Server notes stay.") && allowed.contains("# Who may run commands.") && allowed.contains("actionsPerTick = 64"), allowed);
            assertEquals(List.of("quests", "citizens"), art.arcane.animus.core.config.PluginSettings.parse(allowed, config).behaviors().actions().commandNamespaces());

            flow.rollbackApplied();
            assertEquals(original, Files.readString(config), "rollback takes out only what apply added");
            assertEquals(List.of("citizens"), flow.commandGrants(), "the preview stays staged and needs the grant again");
        }
    }

    @Test void theAllowListEditAddsTheActionsTableWhenConfigHasNone() throws Exception {
        assertEquals("packetProofEnabled = false\n\n[behaviors.actions]\ncommandNamespaces = [\"citizens\", \"denizen\"]\n",
                CommandAllowList.with("packetProofEnabled = false\n", List.of("citizens", "denizen")));
        assertEquals("[behaviors.actions]\ncommandNamespaces = []\nqueuedActions = 9\n",
                CommandAllowList.with("[behaviors.actions]\ncommandNamespaces = [\n  \"citizens\",\n]\nqueuedActions = 9\n", List.of()));
        assertEquals(List.of("citizens", "denizen"), CommandAllowList.namespaces(List.of("denizen:a", "citizens:commands-1", "denizen:b")));
    }

    @Test void importCommandsReloadTheCatalogsTheyWriteAndForgetDeletedBehaviors() throws Exception {
        Files.createDirectories(root.resolve("plugins/Animus/imports/dtltraders/shops/Bakery"));
        Files.writeString(root.resolve("plugins/Animus/imports/dtltraders/shops/Bakery/Bakery.yml"), ShopImporterTest.BAKERY);
        Files.writeString(root.resolve("plugins/Animus/imports/saves.yml"), PATROLS);
        List<CatalogChange> reloads = new ArrayList<>();
        try (AnimusRuntime runtime = new AnimusRuntime(RuntimeEnvironment.bukkit("26.3", root.resolve("plugins/Animus")))) {
            runtime.start();
            runtime.importHost(new CitizensDropIn.Host(Optional.of(root.resolve("plugins")), citizens::get, () -> false, () -> false));
            runtime.catalogs((CatalogChange change, java.util.function.Consumer<String> problems) -> reloads.add(change));
            Administration admin = new Administration(runtime);
            admin.citizens((CitizensDropIn dropIn) -> dropIn.preview("reject", Optional.empty(), Map.of(), false));
            assertTrue(reloads.isEmpty(), "staging installs nothing");
            admin.citizens(CitizensDropIn::applyStaged);
            CatalogChange applied = reloads.stream().filter((CatalogChange change) -> !change.kinds().contains(DocumentKind.NPC)).findFirst().orElseThrow();
            assertTrue(applied.kinds().containsAll(Set.of(DocumentKind.SHOP, DocumentKind.BEHAVIOR)), applied.toString());
            assertFalse(applied.rollback());
            assertTrue(reloads.getLast().kinds().containsAll(Set.of(DocumentKind.SHOP, DocumentKind.BEHAVIOR)),
                    "behaviors and shops load again under the command allow-list apply changed: " + reloads);
            reloads.clear();
            admin.citizens(CitizensDropIn::rollbackApplied);
            CatalogChange rolledBack = reloads.stream().filter(CatalogChange::rollback).findFirst().orElseThrow();
            assertTrue(rolledBack.kinds().containsAll(Set.of(DocumentKind.SHOP, DocumentKind.BEHAVIOR)), rolledBack.toString());
            assertEquals(Set.of("citizens:text-5/watchman-talk", "citizens:commands-5/watchman-commands"), rolledBack.removedBehaviors());
        }
    }
}

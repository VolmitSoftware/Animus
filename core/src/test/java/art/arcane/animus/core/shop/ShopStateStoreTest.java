package art.arcane.animus.core.shop;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardOpenOption;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import java.util.concurrent.FutureTask;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import static org.junit.jupiter.api.Assertions.*;

class ShopStateStoreTest {
    private static final UUID ALEX = UUID.fromString("00000000-0000-0000-0000-00000000000a");
    private static final UUID STEVE = UUID.fromString("00000000-0000-0000-0000-00000000000b");
    private static final ShopLedger.Rules LIMIT = new ShopLedger.Rules(new ShopDocument.Limit(10, -1, -1), Optional.empty());
    @TempDir Path folder;

    private ShopStateStore open(List<String> warnings) throws Exception {
        return new ShopStateStore(folder.resolve("state"), folder.resolve("logs"), 5, warnings::add);
    }

    @Test void countersSurviveARestart() throws Exception {
        try (ShopStateStore store = open(new ArrayList<>())) {
            store.ledger().record("town:baker", "bread", LIMIT, ALEX, 6, Instant.now());
        }
        try (ShopStateStore store = open(new ArrayList<>())) {
            assertEquals(4, store.ledger().available("town:baker", "bread", LIMIT, ALEX, Instant.now()));
        }
    }

    @Test void shutdownWritesWithoutWaitingForTheDebounce() throws Exception {
        ShopStateStore store = openWithManualFlush();
        store.ledger().record("town:baker", "bread", LIMIT, ALEX, 1, Instant.now());
        store.log("town:baker", "last purchase");

        assertTimeout(Duration.ofSeconds(3), store::close);
        try (ShopStateStore reopened = openWithManualFlush()) {
            assertEquals(1, reopened.ledger().usedBy("town:baker", "bread", ALEX, Instant.now()));
        }
        assertEquals(List.of("last purchase"), tradeMessages(folder.resolve("logs/town/baker")));
    }

    @Test void aHotloadedFlushDelayAppliesToTheNextWrite() throws Exception {
        try (ShopStateStore store = new ShopStateStore(folder.resolve("state"), folder.resolve("logs"), 600_000, new ArrayList<String>()::add)) {
            store.flushMillis(5);
            store.ledger().record("town:baker", "bread", LIMIT, ALEX, 1, Instant.now());
            Path journal = folder.resolve("state/ledger.journal");
            long deadline = System.nanoTime() + java.util.concurrent.TimeUnit.SECONDS.toNanos(3);
            while (!Files.exists(journal) && System.nanoTime() < deadline) Thread.sleep(10);
            assertTrue(Files.exists(journal), "the change waited for the old ten minute delay");
        }
    }

    @Test void journaledChangesSurviveWithoutACleanShutdown() throws Exception {
        ShopStateStore crashed = open(new ArrayList<>());
        crashed.ledger().record("town:baker", "bread", LIMIT, ALEX, 3, Instant.now());
        crashed.flush();
        assertTrue(Files.exists(folder.resolve("state/ledger.journal")));
        try (ShopStateStore store = open(new ArrayList<>())) {
            assertEquals(7, store.ledger().available("town:baker", "bread", LIMIT, ALEX, Instant.now()));
        }
    }

    @Test void failedJournalAppendPreservesTheCounterOrder() throws Exception {
        Instant now = Instant.now();
        Path journal = folder.resolve("state/ledger.journal");
        try (ShopStateStore store = openWithManualFlush()) {
            Files.createDirectory(journal);
            store.ledger().record("town:baker", "bread", LIMIT, ALEX, 1, now);
            assertThrows(IOException.class, store::flush);

            Files.delete(journal);
            store.ledger().record("town:baker", "bread", LIMIT, STEVE, 2, now);
            store.ledger().record("town:baker", "bread", LIMIT, ALEX, 3, now);
            store.flush();

            List<ShopLedger.Change> changes = Files.readAllLines(journal).stream().map(ShopLedger.Change::parse).toList();
            assertEquals(List.of(ALEX, STEVE, ALEX), changes.stream().map(change -> change.player().orElseThrow()).toList());
            assertEquals(List.of(1L, 2L, 4L), changes.stream().map(ShopLedger.Change::used).toList());
        }
    }

    @Test void failedTradeLogAppendRetriesOnlyTheUnwrittenEntries() throws Exception {
        Path logs = Files.createDirectories(folder.resolve("logs/town"));
        Path broken = Files.createFile(logs.resolve("broken"));
        try (ShopStateStore store = openWithManualFlush()) {
            store.ledger().record("town:baker", "bread", LIMIT, ALEX, 1, Instant.now());
            store.log("town:baker", "first purchase");
            store.log("town:broken", "second purchase");
            store.log("town:baker", "third purchase");
            assertThrows(IOException.class, store::flush);

            Files.delete(broken);
            store.log("town:baker", "fourth purchase");
            store.flush();

            assertEquals(List.of("first purchase", "third purchase", "fourth purchase"), tradeMessages(logs.resolve("baker")));
            assertEquals(List.of("second purchase"), tradeMessages(broken));
            assertEquals(1, Files.readAllLines(folder.resolve("state/ledger.journal")).size());
        }
    }

    @Test void compactionCanWaitForAPurchaseWithoutHoldingItsJournalQueue() throws Exception {
        ShopStateStore store = openWithManualFlush();
        FutureTask<Void> compact = new FutureTask<>(() -> { store.compact(); return null; });
        Thread compactor = Thread.ofPlatform().daemon().unstarted(compact);
        FutureTask<Void> purchase = new FutureTask<>(() -> {
            synchronized (store.ledger()) {
                compactor.start();
                long deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(3);
                while (compactor.getState() != Thread.State.BLOCKED && System.nanoTime() < deadline) Thread.sleep(1);
                assertEquals(Thread.State.BLOCKED, compactor.getState(), "compaction should be waiting for the ledger");
                store.ledger().record("town:baker", "bread", LIMIT, ALEX, 1, Instant.now());
            }
            return null;
        });
        Thread.ofPlatform().daemon().start(purchase);
        purchase.get(5, TimeUnit.SECONDS);
        compact.get(5, TimeUnit.SECONDS);
        store.close();
    }

    @Test void aSnapshotWriteFailureLeavesTheSnapshotCountersInTheJournal() throws Exception {
        Instant now = Instant.now();
        Path state = folder.resolve("state");
        try (ShopStateStore store = openWithManualFlush()) {
            store.ledger().record("town:baker", "bread", LIMIT, ALEX, 1, now);
            store.flush();
            store.ledger().record("town:baker", "bread", LIMIT, ALEX, 2, now);

            Path blockedSnapshot = Files.createDirectory(state.resolve("ledger.json"));
            Path blocker = Files.createFile(blockedSnapshot.resolve("blocker"));
            assertThrows(IOException.class, store::compact);
            List<String> lines = Files.readAllLines(state.resolve("ledger.journal"));
            assertEquals(3, ShopLedger.Change.parse(lines.getLast()).used());
            Files.delete(blocker);
            Files.delete(blockedSnapshot);
        }
    }

    private ShopStateStore openWithManualFlush() throws IOException {
        return new ShopStateStore(folder.resolve("state"), folder.resolve("logs"), 600_000, new ArrayList<String>()::add);
    }

    private static List<String> tradeMessages(Path directory) throws IOException {
        List<String> messages = new ArrayList<>();
        try (var files = Files.list(directory)) {
            for (Path file : files.sorted().toList()) {
                for (String line : Files.readAllLines(file)) messages.add(line.substring(line.indexOf(']') + 2));
            }
        }
        return messages;
    }

    @Test void aDamagedLedgerIsSetAsideAndShopsStartEmpty() throws Exception {
        try (ShopStateStore store = open(new ArrayList<>())) {
            store.ledger().record("town:baker", "bread", LIMIT, ALEX, 6, Instant.now());
        }
        Path ledger = folder.resolve("state/ledger.json");
        Files.writeString(ledger, "{\"imports\": [\"a\"], \"counters\": [ broken");
        try (ShopStateStore store = open(new ArrayList<>())) {
            assertEquals(10, store.ledger().available("town:baker", "bread", LIMIT, ALEX, Instant.now()), "the counters start empty");
            assertTrue(store.problem().contains("ledger.json were damaged"), store.problem());
            assertFalse(Files.exists(ledger) && Files.readString(ledger).contains("broken"), "the damaged file is not read again");
            try (java.util.stream.Stream<Path> files = Files.list(folder.resolve("state"))) {
                assertEquals(1, files.filter((Path file) -> file.getFileName().toString().startsWith("ledger.json.bad-")).count());
            }
            store.ledger().record("town:baker", "bread", LIMIT, ALEX, 1, Instant.now());
        }
        try (ShopStateStore store = open(new ArrayList<>())) {
            assertEquals("", store.problem(), "the next start reads the clean ledger");
            assertEquals(9, store.ledger().available("town:baker", "bread", LIMIT, ALEX, Instant.now()));
        }
    }

    @Test void aDamagedJournalLineIsSkippedAndTheJournalCopied() throws Exception {
        ShopStateStore crashed = open(new ArrayList<>());
        crashed.ledger().record("town:baker", "bread", LIMIT, ALEX, 2, Instant.now());
        crashed.flush();
        Path journal = folder.resolve("state/ledger.journal");
        Files.writeString(journal, "not json\n" + Files.readString(journal));
        try (ShopStateStore store = open(new ArrayList<>())) {
            assertEquals(8, store.ledger().available("town:baker", "bread", LIMIT, ALEX, Instant.now()), "the readable lines still apply");
            assertTrue(store.problem().contains("ledger.journal were damaged (line 1"), store.problem());
        }
    }

    @Test void aTornLastJournalLineIsIgnoredWithAWarning() throws Exception {
        ShopStateStore crashed = open(new ArrayList<>());
        crashed.ledger().record("town:baker", "bread", LIMIT, ALEX, 2, Instant.now());
        crashed.flush();
        Files.writeString(folder.resolve("state/ledger.journal"), "{\"kind\":\"pla", StandardCharsets.UTF_8, StandardOpenOption.APPEND);
        List<String> warnings = new ArrayList<>();
        try (ShopStateStore store = open(warnings)) {
            assertEquals(8, store.ledger().available("town:baker", "bread", LIMIT, ALEX, Instant.now()));
            store.ledger().record("town:baker", "bread", LIMIT, ALEX, 1, Instant.now());
            store.flush();
            List<String> lines = Files.readAllLines(folder.resolve("state/ledger.journal"));
            assertEquals(3, ShopLedger.Change.parse(lines.getLast()).used());
        }
        assertTrue(warnings.stream().anyMatch((String warning) -> warning.contains("incomplete last line")), warnings.toString());
    }

    @Test void importedCountsMergeOnce() throws Exception {
        Files.createDirectories(folder.resolve("state/imports"));
        Files.writeString(folder.resolve("state/imports/first.json"),
                "{\"counts\":[{\"shop\":\"town:baker\",\"entry\":\"bread\",\"player\":\"" + ALEX + "\",\"used\":5}]}");
        try (ShopStateStore store = open(new ArrayList<>())) {
            assertEquals(5, store.ledger().available("town:baker", "bread", LIMIT, ALEX, Instant.now()));
        }
        try (ShopStateStore store = open(new ArrayList<>())) {
            assertEquals(5, store.ledger().available("town:baker", "bread", LIMIT, ALEX, Instant.now()));
        }
    }

    @Test void transactionLogsGoToADailyFilePerShop() throws Exception {
        try (ShopStateStore store = open(new ArrayList<>())) {
            store.log("town:baker", "Alex bought 4x Bread for 12");
        }
        try (var files = Files.walk(folder.resolve("logs/town/baker"))) {
            List<Path> logs = files.filter(Files::isRegularFile).toList();
            assertEquals(1, logs.size());
            assertTrue(Files.readString(logs.getFirst()).contains("Alex bought 4x Bread for 12"));
        }
    }
}

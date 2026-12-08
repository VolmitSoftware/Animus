package art.arcane.animus.core.shop;

import art.arcane.animus.core.storage.DocumentStore;
import art.arcane.animus.core.storage.JsonDocuments;
import com.google.gson.JsonArray;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.channels.FileChannel;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardOpenOption;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.ScheduledThreadPoolExecutor;
import java.util.concurrent.TimeUnit;
import java.util.function.Consumer;
import java.util.stream.Stream;

/**
 * Durable shop counters. Changes are appended to {@code ledger.journal} after a short debounce on a background
 * thread and forced to disk; the journal is folded into {@code ledger.json} when it grows and at shutdown. A torn
 * last journal line from a crash is ignored with a warning. A damaged {@code ledger.json} or journal line never stops the
 * plugin: the file is copied to {@code <name>.bad-<time>}, the counters start without it, and a warning names the file. Imported counts in {@code imports/<id>.json} are merged
 * once, and the snapshot remembers which imports it holds.
 */
public final class ShopStateStore implements AutoCloseable {
    private static final long COMPACT_BYTES = 1024 * 1024;
    private static final DateTimeFormatter TIME = DateTimeFormatter.ofPattern("HH:mm:ss");
    private record TradeLog(Path path, String line) {}

    private final Path directory, logs, journal;
    /** Guarded by this store; a hotload of {@code shops.flushMillis} replaces it for the next scheduled write. */
    private long flushMillis;
    private final Consumer<String> warn;
    private final ShopLedger ledger;
    private final List<String> pending = new ArrayList<>();
    private final ArrayDeque<TradeLog> pendingLogs = new ArrayDeque<>();
    private final Set<String> imports = new HashSet<>();
    private final Object diskWrites = new Object();
    private final Map<Path, Long> incompleteAppends = new HashMap<>();
    private final ScheduledExecutorService writer;
    private boolean scheduled, closed;
    private boolean journalNeedsSeparator;
    /** Guarded by the ledger; purchases that finish after close cannot change its last snapshot. */
    private List<ShopLedger.Change> closingCounters;
    /** Why a damaged ledger file was set aside at load, or empty. */
    private String problem = "";

    public ShopStateStore(Path directory, Path logs, long flushMillis, Consumer<String> warn) throws IOException {
        this.directory = Objects.requireNonNull(directory);
        this.logs = Objects.requireNonNull(logs);
        this.flushMillis = Math.max(0, flushMillis);
        this.warn = Objects.requireNonNull(warn);
        this.journal = directory.resolve("ledger.journal");
        this.ledger = new ShopLedger(this::journal);
        Files.createDirectories(directory);
        load();
        ScheduledThreadPoolExecutor executor = new ScheduledThreadPoolExecutor(1, (Runnable task) -> {
            Thread thread = new Thread(task, "Animus shop state");
            thread.setDaemon(true);
            return thread;
        });
        executor.setExecuteExistingDelayedTasksAfterShutdownPolicy(false);
        writer = executor;
    }

    public ShopLedger ledger() { return ledger; }

    /** Why shop counters started from less than was saved: a damaged ledger file set aside at load. Empty when all loaded. */
    public String problem() { return problem; }

    /** The write delay for changes queued from now on; a write already scheduled keeps its time. */
    public synchronized void flushMillis(long millis) { flushMillis = Math.max(0, millis); }

    /** Appends a transaction line to the shop's daily log, after the same debounce. */
    public void log(String shop, String line) {
        LocalDateTime now = LocalDateTime.now();
        Path path = logs.resolve(shop.replace(':', '/')).resolve(now.toLocalDate() + ".log");
        synchronized (this) {
            if (closed) return;
            pendingLogs.addLast(new TradeLog(path, "[" + now.format(TIME) + "] " + line + "\n"));
            schedule();
        }
    }

    /** Writes everything queued now. */
    public void flush() throws IOException {
        synchronized (diskWrites) {
            writeCounters(queuedCounters());
            writeTradeLogs();
            if (Files.exists(journal) && Files.size(journal) > COMPACT_BYTES) compact();
        }
    }

    /** Folds the journal into the snapshot. */
    public void compact() throws IOException {
        synchronized (diskWrites) {
            List<ShopLedger.Change> counters;
            List<String> lines;
            synchronized (ledger) {
                counters = closingCounters == null ? ledger.snapshot() : closingCounters;
                lines = queuedCounters();
            }
            // An interrupted compaction may replay the journal, so both files must cover the same changes.
            writeCounters(lines);
            writeSnapshot(counters);
            Files.deleteIfExists(journal);
            journalNeedsSeparator = false;
        }
    }

    private synchronized List<String> queuedCounters() { return List.copyOf(pending); }

    private void writeCounters(List<String> lines) throws IOException {
        if (lines.isEmpty()) return;
        // Preserve an unterminated line from an earlier process without joining it to a new counter.
        append(journal, (journalNeedsSeparator ? "\n" : "") + String.join("\n", lines) + "\n");
        journalNeedsSeparator = false;
        synchronized (this) { pending.subList(0, lines.size()).clear(); }
    }

    private void writeTradeLogs() throws IOException {
        List<TradeLog> lines;
        synchronized (this) { lines = List.copyOf(pendingLogs); }
        for (TradeLog entry : lines) {
            append(entry.path(), entry.line());
            synchronized (this) { pendingLogs.removeFirst(); }
        }
    }

    private void writeSnapshot(List<ShopLedger.Change> counters) throws IOException {
        JsonObject snapshot = new JsonObject();
        snapshot.addProperty("schemaVersion", 1);
        JsonArray applied = new JsonArray();
        imports.stream().sorted().forEach(applied::add);
        snapshot.add("imports", applied);
        snapshot.add("counters", com.google.gson.JsonParser.parseString(ShopLedger.Change.writeAll(counters)));
        DocumentStore.atomic(directory.resolve("ledger.json"), JsonDocuments.write(snapshot));
    }

    @Override public void close() {
        synchronized (ledger) {
            synchronized (this) {
                if (closed) return;
                closed = true;
            }
            closingCounters = ledger.snapshot();
        }
        writer.execute(this::saveOnClose);
        writer.shutdown();
        try {
            if (!writer.awaitTermination(5, TimeUnit.SECONDS)) warn.accept("Shop state is still saving after 5 seconds");
        } catch (InterruptedException interrupted) {
            Thread.currentThread().interrupt();
            warn.accept("Stopped waiting for the shop state writer; it is still saving");
        }
    }

    private void saveOnClose() {
        try {
            flush();
            compact();
        } catch (IOException | RuntimeException failure) {
            warn.accept("Shop state could not be saved at shutdown: " + failure.getMessage());
        }
    }

    /**
     * Sets a damaged ledger file aside as {@code <name>.bad-<time>} and warns at WARN level. The snapshot is moved, so the
     * next compaction writes a clean one; the journal is copied and its readable lines still apply.
     */
    private void quarantine(Path file, boolean move, Throwable cause) {
        Path bad = file.resolveSibling(file.getFileName() + ".bad-" + System.currentTimeMillis());
        String reason = cause.getMessage() == null ? cause.getClass().getSimpleName() : cause.getMessage();
        try {
            if (move) Files.move(file, bad); else Files.copy(file, bad);
            problem = "shop counters in " + file.getFileName() + " were damaged (" + reason + "); the file was saved as " + bad.getFileName()
                    + (move ? " and shop limits and stock counts started empty" : " and its unreadable lines were skipped");
        } catch (IOException failure) {
            problem = "shop counters in " + file.getFileName() + " were damaged (" + reason + ") and could not be set aside: " + failure.getMessage()
                    + "; shop limits and stock counts started without them";
        }
        System.getLogger("Animus").log(System.Logger.Level.WARNING, "Shops: " + problem);
    }

    private void journal(ShopLedger.Change change) {
        synchronized (this) {
            if (closed) return;
            pending.add(change.write());
            schedule();
        }
    }

    private void schedule() {
        if (scheduled || writer == null) return;
        scheduled = true;
        writer.schedule(() -> {
            synchronized (this) {
                scheduled = false;
                if (closed) return;
            }
            try { flush(); }
            catch (IOException | RuntimeException failure) { warn.accept("Shop state write failed; it is retried with the next change: " + failure.getMessage()); }
        }, flushMillis, TimeUnit.MILLISECONDS);
    }

    private void append(Path file, String text) throws IOException {
        Files.createDirectories(file.getParent());
        try (FileChannel channel = FileChannel.open(file, StandardOpenOption.CREATE, StandardOpenOption.WRITE)) {
            Long rollback = incompleteAppends.get(file);
            if (rollback != null) channel.truncate(rollback);
            long start = channel.size();
            channel.position(start);
            incompleteAppends.put(file, start);
            try {
                ByteBuffer buffer = StandardCharsets.UTF_8.encode(text);
                while (buffer.hasRemaining()) channel.write(buffer);
                channel.force(false);
            } catch (IOException failure) {
                try {
                    channel.truncate(start);
                    channel.force(false);
                } catch (IOException rollbackFailure) {
                    failure.addSuppressed(rollbackFailure);
                }
                throw failure;
            }
        }
        incompleteAppends.remove(file);
    }

    private void load() throws IOException {
        Path snapshot = directory.resolve("ledger.json");
        if (Files.exists(snapshot)) {
            Set<String> applied = new HashSet<>();
            List<ShopLedger.Change> changes;
            try {
                JsonObject json = JsonDocuments.object(JsonDocuments.read(snapshot));
                for (JsonElement id : json.getAsJsonArray("imports")) applied.add(id.getAsString());
                changes = ShopLedger.Change.parseAll(json.getAsJsonArray("counters").toString());
            } catch (IOException | RuntimeException invalid) {
                changes = List.of();
                applied.clear();
                quarantine(snapshot, true, invalid);
            }
            imports.addAll(applied);
            for (ShopLedger.Change change : changes) ledger.apply(change);
        }
        if (Files.exists(journal)) {
            String contents = Files.readString(journal, StandardCharsets.UTF_8);
            journalNeedsSeparator = !contents.isEmpty() && !contents.endsWith("\n");
            List<String> lines = contents.lines().toList();
            for (int index = 0; index < lines.size(); index++) {
                String line = lines.get(index);
                if (line.isBlank()) continue;
                try { ledger.apply(ShopLedger.Change.parse(line)); }
                catch (RuntimeException torn) {
                    if (index == lines.size() - 1) warn.accept("Ignored an incomplete last line in " + journal);
                    else if (problem.isEmpty()) quarantine(journal, false, new IOException("line " + (index + 1) + ": " + torn.getMessage(), torn));
                }
            }
        }
        Path folder = directory.resolve("imports");
        if (!Files.isDirectory(folder)) return;
        boolean merged = false;
        try (Stream<Path> files = Files.list(folder)) {
            for (Path file : files.filter((Path path) -> path.getFileName().toString().endsWith(".json")).sorted().toList()) {
                String id = file.getFileName().toString().replaceFirst("\\.json$", "");
                if (imports.contains(id)) continue;
                if (Files.exists(journal)) compact();
                try {
                    JsonObject json = JsonDocuments.object(JsonDocuments.read(file));
                    for (JsonElement element : json.getAsJsonArray("counts")) {
                        JsonObject count = element.getAsJsonObject();
                        ledger.importPlayer(count.get("shop").getAsString(), count.get("entry").getAsString(),
                                UUID.fromString(count.get("player").getAsString()), count.get("used").getAsLong());
                    }
                    imports.add(id);
                    merged = true;
                } catch (IOException | RuntimeException invalid) { warn.accept("Skipped imported shop counts " + file + ": " + invalid.getMessage()); }
            }
        }
        if (merged) {
            writeSnapshot(ledger.snapshot());
            pending.clear();
        }
    }
}

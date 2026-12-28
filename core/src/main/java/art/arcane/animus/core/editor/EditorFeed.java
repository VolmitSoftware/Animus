package art.arcane.animus.core.editor;

import art.arcane.volmlib.util.editor.service.EditorStreams;
import com.google.gson.JsonArray;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import java.nio.charset.StandardCharsets;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.function.BiPredicate;

/**
 * What one event stream gets: documents its token may see, with waiting catalog changes merged per document and sent in
 * frames of at most {@link #CATALOG_FRAME_BYTES} of entries.
 */
final class EditorFeed implements EditorStreams.Feed {
    /** The most entry bytes one catalog frame carries, so a frame fits the smallest relay frame limit. */
    static final int CATALOG_FRAME_BYTES = 48 * 1024;

    private final BiPredicate<DocumentKind, String> visible;
    private final Runnable closed;
    /** Catalog changes waiting to be sent, by {@code kind\nid}: a newer version or a delete replaces the older one. */
    private final Map<String, JsonObject> documents = new LinkedHashMap<>(), deleted = new LinkedHashMap<>();

    /** {@code visible} answers for a document's kind and id. {@code closed} runs under the streams' lock, so it only schedules. */
    EditorFeed(BiPredicate<DocumentKind, String> visible, Runnable closed) {
        this.visible = Objects.requireNonNull(visible);
        this.closed = Objects.requireNonNull(closed);
    }

    @Override public JsonObject take(JsonObject event) {
        switch (event.get("type").getAsString()) {
            case "catalog" -> { merge(event); return null; }
            case "change" -> { return touches(event.getAsJsonObject("result").getAsJsonArray("documents")) ? event.deepCopy() : null; }
            default -> { return event.deepCopy(); }
        }
    }

    @Override public void closed() { closed.run(); }

    private boolean touches(JsonArray changed) {
        for (JsonElement element : changed) if (allowed(element.getAsJsonObject())) return true;
        return changed.isEmpty();
    }

    private boolean allowed(JsonObject document) {
        return DocumentKind.parse(document.get("kind").getAsString()).map((DocumentKind kind) -> visible.test(kind, document.get("id").getAsString())).orElse(true);
    }

    /** Later versions replace earlier ones; a delete removes a queued version and the other way round. */
    private void merge(JsonObject event) {
        move(event.getAsJsonArray("documents"), documents, deleted);
        if (event.has("deleted")) move(event.getAsJsonArray("deleted"), deleted, documents);
    }

    private void move(JsonArray entries, Map<String, JsonObject> into, Map<String, JsonObject> other) {
        for (JsonElement element : entries) {
            JsonObject entry = element.getAsJsonObject();
            if (!allowed(entry)) continue;
            String key = entry.get("kind").getAsString() + "\n" + entry.get("id").getAsString();
            other.remove(key);
            into.remove(key);
            into.put(key, entry.deepCopy());
        }
    }

    /** The oldest waiting catalog changes, versions first, up to {@link #CATALOG_FRAME_BYTES}; at least one entry. Null when none wait. */
    @Override public JsonObject next() {
        if (documents.isEmpty() && deleted.isEmpty()) return null;
        JsonArray changed = new JsonArray(), gone = new JsonArray();
        int bytes = 0;
        for (Map<String, JsonObject> waiting : List.of(documents, deleted)) {
            JsonArray into = waiting == documents ? changed : gone;
            for (Iterator<JsonObject> iterator = waiting.values().iterator(); iterator.hasNext(); ) {
                JsonObject entry = iterator.next();
                int size = entry.toString().getBytes(StandardCharsets.UTF_8).length;
                if (bytes > 0 && bytes + size > CATALOG_FRAME_BYTES) break;
                bytes += size;
                into.add(entry);
                iterator.remove();
            }
            if (!waiting.isEmpty()) break;
        }
        JsonObject frame = new JsonObject();
        frame.addProperty("type", "catalog");
        frame.add("documents", changed);
        if (!gone.isEmpty()) frame.add("deleted", gone);
        return frame;
    }
}

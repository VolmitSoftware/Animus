package art.arcane.animus.core.editor;

import art.arcane.volmlib.util.editor.service.EditorError;
import com.google.gson.JsonArray;
import com.google.gson.JsonObject;
import java.util.List;

/** Animus's own error codes beside the shared ones, and refusals that carry field diagnostics or name the scope a token lacks. */
final class EditorCodes {
    static final EditorError.Code CONFLICT = new EditorError.Code("conflict", 409), PREVIEW_REFUSED = new EditorError.Code("preview-refused", 422),
            PLAYER_OFFLINE = new EditorError.Code("player-offline", 409), WORLD_UNLOADED = new EditorError.Code("world-unloaded", 404), TIMEOUT = new EditorError.Code("timeout", 504);
    static final List<EditorError.Code> OWN = List.of(CONFLICT, PREVIEW_REFUSED, PLAYER_OFFLINE, WORLD_UNLOADED, TIMEOUT);

    private EditorCodes() {}

    static EditorError diagnosed(EditorError.Code code, String message, JsonArray diagnostics) {
        JsonObject extra = new JsonObject();
        extra.add("diagnostics", diagnostics);
        return new EditorError(code, message, -1, extra);
    }

    /** A {@code scope-missing} refusal whose message says why the request needs {@code apply:commands}. */
    static EditorError commandsMissing(String message) {
        JsonObject extra = new JsonObject();
        extra.addProperty("scope", EditorScope.APPLY_COMMANDS.wireName());
        return new EditorError(EditorError.Code.SCOPE_MISSING, message, -1, extra);
    }
}

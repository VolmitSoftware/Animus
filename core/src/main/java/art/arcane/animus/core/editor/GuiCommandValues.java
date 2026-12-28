package art.arcane.animus.core.editor;

import art.arcane.animus.core.behavior.BehaviorNodes;
import art.arcane.animus.core.gui.GuiIds;
import art.arcane.animus.core.storage.JsonDocuments;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import java.io.IOException;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import java.util.Set;
import java.util.TreeSet;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * GUIs that run no command themselves but give a value to one: an argument for the chest GUI they open, or a session value,
 * which every chest GUI of one visit shares, and every hologram.
 */
final class GuiCommandValues {
    /** What a GUI with such an action does, for a refusal. */
    static final String ACTS = "runs commands or creates items or money";
    private static final Set<String> TYPES = Set.of("command", "give", "economy");
    private static final Pattern READ = Pattern.compile("(?<![A-Za-z0-9_.])(args|session)\\.([A-Za-z0-9_]+)");

    private GuiCommandValues() {}

    /** Whether the object is an action that runs a command or creates items or money. */
    static boolean acts(JsonObject object) { return BehaviorNodes.text(object, "type").map(TYPES::contains).orElse(false); }

    /** Why the GUI needs the scope for a value it gives to another stored one, naming that one. */
    static Optional<String> passes(DocumentKind kind, String id, JsonElement source, EditorCommandGuard.Stored stored) throws IOException {
        for (JsonObject object : objects(source)) {
            Optional<String> type = BehaviorNodes.text(object, "type");
            if (type.equals(Optional.of("inventory")) && object.get("args") instanceof JsonObject arguments && !arguments.isEmpty()) {
                String target = BehaviorNodes.text(object, "id").orElse("");
                List<String> targets = target.contains("{{") ? stored.ids(DocumentKind.INVENTORY) : List.of(GuiIds.relative(id, target));
                Optional<String> why = read("args", arguments.keySet(), DocumentKind.INVENTORY, targets, stored);
                if (why.isPresent()) return why;
            }
            Optional<String> variable = type.equals(Optional.of("setSession")) && kind != DocumentKind.MENU ? BehaviorNodes.text(object, "var") : Optional.empty();
            if (variable.isPresent()) {
                Optional<String> why = read("session", Set.of(variable.get()), kind, stored.ids(kind).stream().filter((String other) -> !other.equals(id)).toList(), stored);
                if (why.isPresent()) return why;
            }
        }
        return Optional.empty();
    }

    private static Optional<String> read(String root, Set<String> names, DocumentKind kind, List<String> targets, EditorCommandGuard.Stored stored) throws IOException {
        for (String target : targets) {
            Optional<String> text = stored.read(kind, target);
            if (text.isEmpty()) continue;
            JsonObject gui;
            try { gui = JsonDocuments.object(text.get()); }
            catch (IOException unreadable) { continue; }
            for (String name : names)
                if (reads(gui).contains(root + "." + name)) return Optional.of("gives " + root + "." + name + " to " + kind.wireName() + " " + target + ", which " + ACTS);
        }
        return Optional.empty();
    }

    /** What the GUI's own commands, items and amounts read. An entry of its list may come from what the list's source reads. */
    private static Set<String> reads(JsonObject gui) {
        Set<String> found = new TreeSet<>();
        if (!BehaviorNodes.any(gui, GuiCommandValues::acts)) return found;
        for (JsonObject object : objects(gui)) {
            Optional<String> text = acts(object) ? Optional.of(object.toString()) : object.has("var") ? BehaviorNodes.text(object, "source") : Optional.empty();
            Matcher read = READ.matcher(text.orElse(""));
            while (read.find()) found.add(read.group());
        }
        return found;
    }

    private static List<JsonObject> objects(JsonElement root) {
        List<JsonObject> found = new ArrayList<>();
        BehaviorNodes.any(root, (JsonObject object) -> { found.add(object); return false; });
        return found;
    }
}

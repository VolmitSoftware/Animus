package art.arcane.animus.core.editor;

import art.arcane.animus.api.Capabilities;
import art.arcane.animus.core.behavior.schema.OfflineCapabilities;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.TreeSet;
import static art.arcane.animus.core.editor.PreviewCases.map;

/**
 * The cases of {@code command-scope}: which behaviors {@link EditorCommandGuard} lets a pairing write only with
 * {@code apply:commands}, and why. Every built-in capability has its cases, so a key added to the guard changes the file.
 */
final class CommandScopePreviewTopics {
    private CommandScopePreviewTopics() {}

    static PreviewCases scopes() {
        PreviewCases cases = new PreviewCases();
        List<Capabilities.Availability> capabilities;
        try (OfflineCapabilities offline = new OfflineCapabilities()) { capabilities = offline.capabilities(); }
        Set<String> privileged = EditorCommandGuard.privileged(capabilities);
        for (Capabilities.Availability availability : capabilities) {
            String key = availability.descriptor().key().toString();
            step(cases, privileged, key, key, "");
            for (String flag : flags(availability.descriptor())) {
                for (String literal : List.of("false", "true")) step(cases, privileged, key + ", " + flag + " " + literal, key, ",\"arguments\":{\"" + flag + "\":" + literal + "}");
                for (String slot : List.of("bindings", "expressions", "templates"))
                    step(cases, privileged, key + ", " + flag + " from " + slot, key, ",\"arguments\":{\"" + flag + "\":false},\"" + slot + "\":{\"/" + flag + "\":\"flags.done\"}");
            }
        }
        String complete = "animus:complete-quest", off = ",\"arguments\":{\"rewards\":false}";
        step(cases, privileged, "rewards written as text", complete, ",\"arguments\":{\"rewards\":\"false\"}");
        step(cases, privileged, "another argument is filled", complete, off + ",\"bindings\":{\"/quest\":\"flags.quest\"}");
        step(cases, privileged, "a name that only begins the same", complete, off + ",\"bindings\":{\"/rewardsText\":\"flags.done\"}");
        step(cases, privileged, "a part of the argument is filled", complete, off + ",\"templates\":{\"/rewards/0\":\"{{ flags.done }}\"}");
        step(cases, privileged, "bindings that are a list", complete, off + ",\"bindings\":[]");
        step(cases, privileged, "arguments that are a list", "animus:start-quest", ",\"arguments\":[]");

        String say = "{\"type\":\"action\",\"capability\":\"animus:say\"}", give = "{\"type\":\"action\",\"capability\":\"animus:give-item\"}",
                quest = "{\"type\":\"action\",\"capability\":\"animus:advance-quest\"}", command = "{\"type\":\"action\",\"capability\":\"animus:command\"}";
        behavior(cases, privileged, "nothing to run", "{}");
        behavior(cases, privileged, "a capability that is a number", "{\"routines\":{\"main\":{\"type\":\"action\",\"capability\":7}}}");
        behavior(cases, privileged, "a quest, then an item", main(say, quest, give));
        behavior(cases, privileged, "a quest and an item, then a command", main(quest, give, command));
        behavior(cases, privileged, "deep in a choice", main(say, "{\"type\":\"choice\",\"options\":[{\"text\":\"Yes\",\"then\":{\"type\":\"sequence\",\"steps\":[" + say + "," + give + "]}}]}"));
        behavior(cases, privileged, "inside the arguments of another step", main("{\"type\":\"action\",\"capability\":\"animus:say\",\"arguments\":{\"text\":" + command + "}}"));
        behavior(cases, privileged, "outside the routines", "{\"routines\":{\"main\":" + say + "},\"triggers\":[{\"id\":\"click\",\"event\":\"interaction\",\"condition\":" + quest + "}]}");
        String cast = main("{\"type\":\"action\",\"capability\":\"mythic:cast\"}");
        behavior(cases, privileged, "a module the server does not call privileged", cast);
        Set<String> modules = new TreeSet<>(privileged);
        modules.add("mythic:cast");
        cases.add("a privileged module", map("modules", List.of("mythic:cast"), "behavior", JsonParser.parseString(cast)), map("why", why(modules, cast)));
        return cases;
    }

    private static List<String> flags(Capabilities.Descriptor descriptor) {
        List<String> flags = new ArrayList<>();
        if (JsonParser.parseString(descriptor.configurationSchemaJson()).getAsJsonObject().get("properties") instanceof JsonObject properties)
            for (Map.Entry<String, JsonElement> property : properties.entrySet())
                if (property.getValue() instanceof JsonObject schema && schema.get("type") != null && schema.get("type").toString().contains("\"boolean\"")) flags.add(property.getKey());
        return flags;
    }

    private static String main(String... steps) { return "{\"routines\":{\"main\":{\"type\":\"sequence\",\"steps\":[" + String.join(",", steps) + "]}}}"; }

    private static void step(PreviewCases cases, Set<String> privileged, String name, String capability, String more) {
        behavior(cases, privileged, name, main("{\"type\":\"action\",\"capability\":\"" + capability + "\"" + more + "}"));
    }

    private static void behavior(PreviewCases cases, Set<String> privileged, String name, String json) {
        cases.add(name, map("behavior", JsonParser.parseString(json)), map("why", why(privileged, json)));
    }

    /** No raw text grant is configured: the editor cannot see that one. */
    private static String why(Set<String> privileged, String json) {
        EditorCommandGuard.Rules rules = new EditorCommandGuard.Rules(privileged, Set.of(), (DocumentKind kind, String id) -> Optional.empty());
        try { return EditorCommandGuard.needsCommands(DocumentKind.BEHAVIOR, "town:reward", JsonParser.parseString(json), Optional.empty(), rules).orElse("nothing"); }
        catch (IOException impossible) { throw new UncheckedIOException(impossible); }
    }
}

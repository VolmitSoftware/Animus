package art.arcane.animus.core.gui;

import art.arcane.animus.core.editor.PreviewCases;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

import static art.arcane.animus.core.editor.PreviewCases.map;

/** Preview cases of the classes that only this package sees. */
public final class GuiPreviewTopics {
    private GuiPreviewTopics() {}

    private static final Map<String, Object> NAMES = map("viewer.name", "Alex", "viewer.level", 7, "viewer.health", 7.5, "viewer.sneaking", true,
            "viewer.tags", List.of("miner", "guest"), "entry", "stone", "entry.item", Map.of("id", "dirt"), "entry.count", 3);

    public static PreviewCases expressions() {
        PreviewCases cases = new PreviewCases();
        for (String source : GuiExpressionSources.EXPRESSIONS) expression(cases, source);
        for (String source : GuiExpressionSources.TEMPLATES) template(cases, source);
        return cases;
    }

    /** The names of {@link #NAMES} that {@code source} mentions, and the roots they start with. */
    private static Map<String, Object> names(String source) {
        Map<String, Object> names = new LinkedHashMap<>();
        NAMES.forEach((String name, Object value) -> { if (source.contains(name)) names.put(name, value); });
        return names;
    }
    private static Set<String> roots(Map<String, Object> names, String source) {
        Set<String> roots = new LinkedHashSet<>();
        for (String name : names.keySet()) roots.add(name.split("\\.")[0]);
        if (source.contains("viewer.")) roots.add("viewer");
        return roots;
    }

    private static void expression(PreviewCases cases, String source) {
        Map<String, Object> names = names(source);
        Set<String> roots = roots(names, source);
        GuiExpression.Scope scope = names::get;
        Map<String, Object> out;
        try {
            GuiExpression expression = GuiExpression.parse(source, roots);
            try {
                Object value = expression.evaluate(scope);
                out = map("text", GuiExpression.text(value), "type", type(value), "test", test(expression, scope), "number", number(expression, scope));
            } catch (GuiExpression.Invalid failed) { out = map("fails", "evaluate"); }
        } catch (GuiExpression.Invalid refused) { out = map("fails", "parse"); }
        cases.add(source.length() > 200 ? source.substring(0, 20) + "... " + source.length() + " characters" : source,
                map("expression", source, "names", names.isEmpty() ? null : names, "roots", roots.isEmpty() ? null : roots), (Object) out);
    }
    private static Boolean test(GuiExpression expression, GuiExpression.Scope scope) {
        try { return expression.test(scope); } catch (GuiExpression.Invalid failed) { return null; }
    }
    private static Double number(GuiExpression expression, GuiExpression.Scope scope) {
        try { return expression.number(scope); } catch (GuiExpression.Invalid failed) { return null; }
    }
    private static String type(Object value) {
        return switch (value) {
            case Double ignored -> "number";
            case Boolean ignored -> "boolean";
            case String ignored -> "text";
            case List<?> ignored -> "list";
            default -> "map";
        };
    }

    private static void template(PreviewCases cases, String source) {
        Map<String, Object> names = names(source);
        names.put("animation.town/fire", "~");
        Set<String> roots = roots(names, source);
        roots.add(GuiTemplate.ANIMATION);
        Map<String, Object> out;
        try {
            GuiTemplate template = GuiTemplate.parse(source, roots);
            out = map("text", template.render(names::get), "constant", template.constant());
        } catch (GuiExpression.Invalid refused) { out = map("fails", "parse"); }
        cases.add("template: " + source, map("template", source, "names", names, "roots", roots), (Object) out);
    }
}

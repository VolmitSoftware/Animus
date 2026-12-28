package art.arcane.animus.core.editor;

import java.lang.reflect.Field;

/** Constants the plugin's classes keep to themselves, so that no case writes one down a second time. */
public final class PluginNumbers {
    private PluginNumbers() {}

    /** The constant {@code name} of the class {@code type}, named from the package of the core. */
    @SuppressWarnings("unchecked")
    public static <V> V of(String type, String name) {
        try {
            Field field = Class.forName("art.arcane.animus.core." + type).getDeclaredField(name);
            field.setAccessible(true);
            return (V) field.get(null);
        } catch (ReflectiveOperationException missing) { throw new AssertionError(type + "." + name, missing); }
    }
}

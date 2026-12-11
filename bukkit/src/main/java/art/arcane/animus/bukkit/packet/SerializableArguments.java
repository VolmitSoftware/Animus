package art.arcane.animus.bukkit.packet;

import com.mojang.brigadier.arguments.ArgumentType;

/**
 * The server's own serializable argument types, which a 26.4 commands packet requires in place of plain Brigadier ones.
 * Each returns null on a server without them, where the plain types are sent as they are.
 */
public final class SerializableArguments {
    private static final String PACKAGE = "net.minecraft.commands.arguments.";

    private SerializableArguments() {}

    /** An integer of at least {@code minimum}. */
    public static ArgumentType<?> integer(ClassLoader server, int minimum) throws ReflectiveOperationException {
        Class<?> owner = owner(server, "IntegerArgument");
        return owner == null ? null : (ArgumentType<?>) owner.getMethod("integer", int.class).invoke(null, minimum);
    }

    /** The rest of the line. */
    public static ArgumentType<?> greedyString(ClassLoader server) throws ReflectiveOperationException {
        Class<?> owner = owner(server, "StringArgument");
        return owner == null ? null : (ArgumentType<?>) owner.getMethod("greedyString").invoke(null);
    }

    private static Class<?> owner(ClassLoader server, String name) {
        try { return Class.forName(PACKAGE + name, false, server); }
        catch (ClassNotFoundException before264) { return null; }
    }
}

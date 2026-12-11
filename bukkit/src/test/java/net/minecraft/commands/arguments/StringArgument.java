package net.minecraft.commands.arguments;

import com.mojang.brigadier.arguments.ArgumentType;
import com.mojang.brigadier.arguments.StringArgumentType;

/** The 26.4 server's string argument factories, as the command tree hints call them. */
public final class StringArgument {
    private StringArgument() {}
    public static ArgumentType<String> greedyString() { return new Wrapper<>(StringArgumentType.greedyString()); }
}

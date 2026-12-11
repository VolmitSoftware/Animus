package net.minecraft.commands.arguments;

import com.mojang.brigadier.arguments.ArgumentType;
import com.mojang.brigadier.arguments.IntegerArgumentType;

/** The 26.4 server's integer argument factories, as the command tree hints call them. */
public final class IntegerArgument {
    private IntegerArgument() {}
    public static ArgumentType<Integer> integer(int min) { return new Wrapper<>(IntegerArgumentType.integer(min)); }
}

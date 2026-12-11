package net.minecraft.commands.arguments;

import com.mojang.brigadier.StringReader;
import com.mojang.brigadier.arguments.ArgumentType;
import com.mojang.brigadier.exceptions.CommandSyntaxException;

/** Stands in for the 26.4 server's serializable wrapper around a Brigadier argument type. */
public record Wrapper<T>(ArgumentType<T> inner) implements ArgumentType<T> {
    @Override public T parse(StringReader reader) throws CommandSyntaxException { return inner.parse(reader); }
}

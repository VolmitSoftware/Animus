package art.arcane.animus.mod;

import com.mojang.brigadier.CommandDispatcher;
import com.mojang.brigadier.ParseResults;
import com.mojang.brigadier.arguments.ArgumentType;
import com.mojang.brigadier.arguments.StringArgumentType;
import com.mojang.brigadier.context.CommandContext;
import com.mojang.brigadier.suggestion.SuggestionProvider;
import com.mojang.brigadier.suggestion.Suggestions;
import com.mojang.brigadier.suggestion.SuggestionsBuilder;
import java.util.concurrent.CompletableFuture;
import net.minecraft.commands.CommandSourceStack;
import net.minecraft.commands.Commands;
import net.minecraft.server.MinecraftServer;

/** The server's command tree in this Minecraft version: one live dispatcher that parses, suggests and runs. */
final class ModCommands {
    private ModCommands() {}

    /** Completes a command line for the source that is typing it. */
    @FunctionalInterface
    interface Suggester {
        CompletableFuture<Suggestions> suggest(CommandSourceStack source, SuggestionsBuilder builder);
    }

    /** The rest of the line as one string argument. */
    static ArgumentType<String> greedyString() { return StringArgumentType.greedyString(); }

    /** Server-side completion with the typing source. */
    static SuggestionProvider<CommandSourceStack> suggestions(Suggester suggester) {
        return (CommandContext<CommandSourceStack> context, SuggestionsBuilder builder) -> suggester.suggest(context.getSource(), builder);
    }

    /** The tree commands are added to and removed from; a datapack reload replaces it. */
    static CommandDispatcher<CommandSourceStack> tree(MinecraftServer server) { return server.getCommands().getDispatcher(); }

    /** Applies changes made to {@link #tree}; the live dispatcher already sees them. */
    static void rebuild(MinecraftServer server) {}

    /** Runs a command line without its slash. With {@code onlyValid}, a line that does not parse to a command is refused and false returned. */
    static boolean perform(MinecraftServer server, CommandSourceStack source, String command, boolean onlyValid) {
        Commands commands = server.getCommands();
        ParseResults<CommandSourceStack> parsed = commands.getDispatcher().parse(command, source);
        if (onlyValid && (Commands.getParseException(parsed) != null || parsed.getContext().getCommand() == null)) return false;
        commands.performCommand(parsed, command);
        return true;
    }
}

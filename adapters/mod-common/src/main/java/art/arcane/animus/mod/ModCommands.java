package art.arcane.animus.mod;

import com.mojang.brigadier.CommandDispatcher;
import com.mojang.brigadier.arguments.ArgumentType;
import com.mojang.brigadier.context.CommandContext;
import com.mojang.brigadier.exceptions.CommandSyntaxException;
import com.mojang.brigadier.suggestion.SuggestionProvider;
import com.mojang.brigadier.suggestion.Suggestions;
import com.mojang.brigadier.suggestion.SuggestionsBuilder;
import java.util.concurrent.CompletableFuture;
import net.minecraft.commands.CommandSourceStack;
import net.minecraft.commands.Commands;
import net.minecraft.commands.ParseBox;
import net.minecraft.commands.ParseContext;
import net.minecraft.commands.arguments.StringArgument;
import net.minecraft.commands.suggestions.ServerOnlyCustomSuggestion;
import net.minecraft.commands.suggestions.SuggestionContext;
import net.minecraft.server.MinecraftServer;
import net.minecraft.server.level.ServerPlayer;

/**
 * The server's command tree in this Minecraft version. Commands converts its source tree into separate parse and
 * suggestion trees when it is built, so a change to the source tree takes effect only once both are converted again.
 * The conversion accepts only Minecraft's own argument types and suggestion providers, so nodes are built from these.
 */
public final class ModCommands {
    private ModCommands() {}

    /** The source tree a Commands instance was built from, kept by {@code CommandTreeHooks}. */
    public interface Tree {
        CommandDispatcher<CommandSourceStack> animus$tree();
        void animus$rebuild();
    }

    /** Completes a command line for the source that is typing it. */
    @FunctionalInterface
    interface Suggester {
        CompletableFuture<Suggestions> suggest(CommandSourceStack source, SuggestionsBuilder builder);
    }

    /** The rest of the line as one string argument. */
    static ArgumentType<String> greedyString() { return StringArgument.greedyString(); }

    /** Server-side completion; suggestions run with a suggestion context, so the source is rebuilt from the typing player. */
    static SuggestionProvider<CommandSourceStack> suggestions(Suggester suggester) {
        ServerOnlyCustomSuggestion suggestion = (MinecraftServer server, CommandContext<? extends SuggestionContext> context, SuggestionsBuilder builder) ->
                suggester.suggest(context.getSource().entity() instanceof ServerPlayer player ? player.createCommandSourceStack() : server.createCommandSourceStack(), builder);
        return suggestion.toBrigadier();
    }

    /** The tree commands are added to and removed from; a datapack reload replaces it. */
    static CommandDispatcher<CommandSourceStack> tree(MinecraftServer server) { return ((Tree) server.getCommands()).animus$tree(); }

    /** Converts the source tree again so its changes parse, suggest and reach clients. */
    static void rebuild(MinecraftServer server) { ((Tree) server.getCommands()).animus$rebuild(); }

    /** Runs a command line without its slash. With {@code onlyValid}, a line that does not parse to a command is refused and false returned. */
    static boolean perform(MinecraftServer server, CommandSourceStack source, String command, boolean onlyValid) {
        ParseBox.Result parsed = server.getCommands().parseBox().parse(command, ParseContext.of(source));
        if (onlyValid) {
            try {
                parsed.unpack();
            } catch (CommandSyntaxException invalid) {
                return false;
            }
        }
        Commands.performCommand(source, parsed, command);
        return true;
    }
}

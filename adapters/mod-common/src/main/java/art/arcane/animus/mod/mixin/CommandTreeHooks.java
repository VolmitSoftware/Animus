package art.arcane.animus.mod.mixin;

import art.arcane.animus.mod.ModCommands;
import com.mojang.brigadier.CommandDispatcher;
import net.minecraft.commands.CommandSourceStack;
import net.minecraft.commands.Commands;
import net.minecraft.commands.ParseBox;
import net.minecraft.commands.SuggestionBox;
import org.spongepowered.asm.mixin.Final;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Mutable;
import org.spongepowered.asm.mixin.Shadow;
import org.spongepowered.asm.mixin.Unique;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.ModifyArg;

/** Keeps the source tree Commands converts into its parse and suggestion trees, so server behavior commands can be added later. */
@Mixin(Commands.class)
public abstract class CommandTreeHooks implements ModCommands.Tree {
    @Shadow @Final @Mutable private ParseBox parseBox;
    @Shadow @Final @Mutable private SuggestionBox suggestionBox;
    @Unique private CommandDispatcher<CommandSourceStack> animus$tree;

    @ModifyArg(method = "<init>", at = @At(value = "INVOKE",
            target = "Lnet/minecraft/commands/ParseBox;fromFullTree(Lcom/mojang/brigadier/CommandDispatcher;)Lnet/minecraft/commands/ParseBox;"))
    private CommandDispatcher<CommandSourceStack> animus$keepTree(CommandDispatcher<CommandSourceStack> tree) {
        animus$tree = tree;
        return tree;
    }

    @Override public CommandDispatcher<CommandSourceStack> animus$tree() { return animus$tree; }

    @Override public void animus$rebuild() {
        parseBox = ParseBox.fromFullTree(animus$tree);
        suggestionBox = SuggestionBox.fromFullTree(animus$tree);
    }
}

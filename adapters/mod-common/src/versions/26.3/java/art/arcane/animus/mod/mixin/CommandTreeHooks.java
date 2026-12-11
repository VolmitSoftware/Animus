package art.arcane.animus.mod.mixin;

import net.minecraft.commands.Commands;
import org.spongepowered.asm.mixin.Mixin;

/** Commands parses with its live dispatcher in this Minecraft version, so the source tree needs no keeping. */
@Mixin(Commands.class)
public abstract class CommandTreeHooks {}

package art.arcane.animus.mod;

import static org.junit.jupiter.api.Assertions.assertNotNull;

import art.arcane.animus.core.BuildIdentity;
import art.arcane.animus.core.Platform;
import com.mojang.brigadier.CommandDispatcher;
import java.lang.reflect.InvocationTargetException;
import java.nio.file.Path;
import java.util.List;
import net.minecraft.commands.CommandSourceStack;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;

/**
 * Where Commands converts its source tree into parse and suggestion trees (26.4 and later), every argument type and
 * suggestion provider must be one the conversion accepts, or the server cannot build its commands. The tree classes are
 * found by probing, so the test compiles and holds on every target.
 */
class ModCommandsTest {
    @BeforeAll static void bootstrap() { VanillaBootstrap.require(); }

    @Test void theAnimusCommandSurvivesThisVersionsTreeConversion() throws ReflectiveOperationException {
        CommandDispatcher<CommandSourceStack> tree = new CommandDispatcher<>();
        new AnimusModRuntime(Platform.FABRIC, Path.of("unused")).registerCommands(tree);
        assertNotNull(tree.getRoot().getChild(BuildIdentity.ID));
        for (String box : List.of("net.minecraft.commands.ParseBox", "net.minecraft.commands.SuggestionBox")) {
            Class<?> type;
            try {
                type = Class.forName(box);
            } catch (ClassNotFoundException olderVersion) {
                continue;
            }
            try {
                type.getMethod("fromFullTree", CommandDispatcher.class).invoke(null, tree);
            } catch (InvocationTargetException refused) {
                throw new AssertionError(box + " refused the Animus command tree", refused.getCause());
            }
        }
    }
}

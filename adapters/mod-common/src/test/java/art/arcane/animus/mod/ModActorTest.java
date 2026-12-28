package art.arcane.animus.mod;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.lang.reflect.Constructor;
import java.util.Arrays;
import java.util.Comparator;
import net.minecraft.commands.CommandSource;
import net.minecraft.commands.CommandSourceStack;
import net.minecraft.network.chat.Component;
import net.minecraft.server.permissions.PermissionSet;
import net.minecraft.world.phys.Vec2;
import net.minecraft.world.phys.Vec3;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;

class ModActorTest {
    @BeforeAll static void bootstrap() { VanillaBootstrap.require(); }

    private static CommandSource sender() {
        return new CommandSource() {
            @Override public void sendSystemMessage(Component message) {}
            @Override public boolean acceptsSuccess() { return true; }
            @Override public boolean acceptsFailure() { return true; }
            @Override public boolean shouldInformAdmins() { return false; }
        };
    }

    /** The constructor takes a name and a display name too before 26.4. */
    private static CommandSourceStack typedBy(CommandSource sender) throws ReflectiveOperationException {
        Constructor<?> constructor = Arrays.stream(CommandSourceStack.class.getConstructors()).max(Comparator.comparingInt(Constructor::getParameterCount)).orElseThrow();
        Object[] arguments = Arrays.stream(constructor.getParameterTypes()).map((Class<?> type) -> type == CommandSource.class ? sender : type == Vec3.class ? Vec3.ZERO
                : type == Vec2.class ? Vec2.ZERO : type == PermissionSet.class ? PermissionSet.ALL_PERMISSIONS : type == String.class ? "Server"
                : type == Component.class ? Component.literal("Server") : null).toArray();
        return (CommandSourceStack) constructor.newInstance(arguments);
    }

    @Test void aSourceBelongsToWhoeverSentIt() throws ReflectiveOperationException {
        CommandSource console = sender(), operator = sender();
        CommandSourceStack typed = typedBy(console);
        assertTrue(ModActor.sentBy(typed, console));
        assertFalse(ModActor.sentBy(typed.withSource(operator), console), "an operator's /execute keeps the operator as sender");
        assertFalse(ModActor.sentBy(typed.withSuppressedOutput(), console), "a function runs as its starter, but silent");
    }
}

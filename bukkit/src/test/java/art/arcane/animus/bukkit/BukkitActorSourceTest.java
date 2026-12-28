package art.arcane.animus.bukkit;

import java.lang.reflect.Proxy;
import java.util.List;
import org.bukkit.command.BlockCommandSender;
import org.bukkit.command.CommandSender;
import org.bukkit.command.ConsoleCommandSender;
import org.bukkit.command.RemoteConsoleCommandSender;
import org.bukkit.entity.Cow;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

class BukkitActorSourceTest {
    private static BukkitActor actor(Class<? extends CommandSender> type) {
        CommandSender sender = (CommandSender) Proxy.newProxyInstance(type.getClassLoader(), new Class<?>[] {type}, (proxy, method, arguments) -> null);
        return new BukkitActor(sender, new ReplyScheduler(null, null));
    }

    @Test void onlyTheServersConsoleIsTheConsole() {
        assertTrue(actor(ConsoleCommandSender.class).console());
        for (Class<? extends CommandSender> type : List.of(RemoteConsoleCommandSender.class, BlockCommandSender.class, Cow.class)) {
            assertFalse(actor(type).console(), type.getSimpleName());
            assertFalse(actor(type).typed(), type.getSimpleName());
        }
    }

    @Test void aPlayerTypesTheirOwnCommands() {
        BukkitActor player = new BukkitActor(new BukkitActorTest.Heard().player(), new ReplyScheduler(null, null));
        assertTrue(player.typed());
        assertFalse(player.console());
    }
}

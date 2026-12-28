package art.arcane.animus.bukkit;

import art.arcane.animus.core.command.PermissionNodes;
import art.arcane.volmlib.util.editor.service.EditorHost.Admin;
import art.arcane.volmlib.util.editor.service.LuckPermsLookup;
import art.arcane.volmlib.util.editor.service.OfflinePermission;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.bukkit.OfflinePlayer;
import org.bukkit.Server;
import org.bukkit.permissions.Permission;
import org.bukkit.permissions.PermissionDefault;
import org.bukkit.plugin.PluginManager;
import org.bukkit.plugin.RegisteredServiceProvider;

/**
 * A permission node for a player who is not online, for the editor's token recheck. The operator list and the node's
 * declared default answer on plain Bukkit permissions; LuckPerms answers through its own API, and Vault for any other
 * permission plugin behind it. One that neither reaches may grant the node where the server cannot see, so that case stays
 * unknown. Vault and LuckPerms lookups may load the player's data, so this never runs on the server thread.
 */
final class BukkitOfflinePermission {
    /** Permission plugins that can grant nodes to offline players. */
    private static final List<String> PERMISSION_PLUGINS = List.of("LuckPerms", "PermissionsEx", "GroupManager", "UltraPermissions", "PowerRanks", "bPermissions", "zPermissions");

    private BukkitOfflinePermission() {}

    /** {@code animus.admin} brings the nodes under it, which a permission plugin does not know for somebody offline. */
    static Admin check(Server server, UUID player, String node) {
        OfflinePlayer offline = server.getOfflinePlayer(player);
        PluginManager plugins = server.getPluginManager();
        return OfflinePermission.held(node, PermissionNodes.CHILDREN.contains(node) ? List.of(PermissionNodes.ADMIN) : List.of(), (String asked) -> byDefault(plugins, offline, asked),
                (String asked) -> plugin(server, offline, asked), PERMISSION_PLUGINS.stream().anyMatch(plugins::isPluginEnabled));
    }

    private static boolean byDefault(PluginManager plugins, OfflinePlayer offline, String node) {
        Permission declared = plugins.getPermission(node);
        return (declared == null ? PermissionDefault.OP : declared.getDefault()).getValue(offline.isOp());
    }

    /** LuckPerms first: Vault cannot tell its no from a node nobody set. */
    private static Optional<OfflinePermission.Answer> plugin(Server server, OfflinePlayer offline, String node) {
        for (Class<?> service : server.getServicesManager().getKnownServices()) {
            RegisteredServiceProvider<?> registered = service.getName().equals(LuckPermsLookup.SERVICE) ? server.getServicesManager().getRegistration(service) : null;
            Optional<OfflinePermission.Answer> answer = registered == null ? Optional.empty() : LuckPermsLookup.ask(service, registered.getProvider(), offline.getUniqueId(), node);
            if (answer.isPresent()) return answer;
        }
        return server.getPluginManager().isPluginEnabled("Vault") ? VaultPermissions.has(server, offline, node) : Optional.empty();
    }
}

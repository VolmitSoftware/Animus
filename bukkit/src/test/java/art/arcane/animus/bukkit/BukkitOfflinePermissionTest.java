package art.arcane.animus.bukkit;

import static org.junit.jupiter.api.Assertions.assertEquals;

import art.arcane.animus.core.command.PermissionNodes;
import art.arcane.volmlib.util.editor.service.EditorHost.Admin;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import net.luckperms.api.LuckPerms;
import net.luckperms.api.cacheddata.CachedDataManager;
import net.luckperms.api.cacheddata.CachedPermissionData;
import net.luckperms.api.model.user.User;
import net.luckperms.api.model.user.UserManager;
import net.luckperms.api.util.Tristate;
import org.bukkit.OfflinePlayer;
import org.bukkit.Server;
import org.bukkit.permissions.Permission;
import org.bukkit.permissions.PermissionDefault;
import org.bukkit.plugin.PluginManager;
import org.bukkit.plugin.RegisteredServiceProvider;
import org.bukkit.plugin.ServicePriority;
import org.bukkit.plugin.ServicesManager;
import org.junit.jupiter.api.Test;

/** Whether somebody who is away still holds the editor's nodes, on a server without a permission plugin. */
class BukkitOfflinePermissionTest {
    @Test void anOperatorWhoIsAwayHoldsTheEditorsNodes() {
        assertEquals(Admin.ADMIN, BukkitOfflinePermission.check(server(true, Map.of()), UUID.randomUUID(), PermissionNodes.EDITOR_PAIR));
        assertEquals(Admin.NOT_ADMIN, BukkitOfflinePermission.check(server(false, Map.of()), UUID.randomUUID(), PermissionNodes.EDITOR_PAIR));
    }

    @Test void animusAdminBringsTheNodesUnderItAndNoOthers() {
        Map<String, PermissionDefault> declared = Map.of(PermissionNodes.EDITOR_PAIR, PermissionDefault.FALSE, PermissionNodes.EDITOR_COMMANDS, PermissionDefault.FALSE);
        assertEquals(Admin.ADMIN, BukkitOfflinePermission.check(server(true, declared), UUID.randomUUID(), PermissionNodes.EDITOR_PAIR));
        assertEquals(Admin.NOT_ADMIN, BukkitOfflinePermission.check(server(true, declared), UUID.randomUUID(), PermissionNodes.EDITOR_COMMANDS), "animus.admin does not bring console commands");
    }

    @Test void aNoOfLuckPermsWinsOverTheOperatorListAndTheParent() {
        assertEquals(Admin.NOT_ADMIN, BukkitOfflinePermission.check(server(true, Map.of(), Map.of(PermissionNodes.EDITOR_PAIR, Tristate.FALSE)), UUID.randomUUID(), PermissionNodes.EDITOR_PAIR));
        assertEquals(Admin.NOT_ADMIN, BukkitOfflinePermission.check(server(false, Map.of(), Map.of(PermissionNodes.EDITOR_PAIR, Tristate.FALSE, PermissionNodes.ADMIN, Tristate.TRUE)), UUID.randomUUID(), PermissionNodes.EDITOR_PAIR));
        assertEquals(Admin.ADMIN, BukkitOfflinePermission.check(server(true, Map.of(), Map.of()), UUID.randomUUID(), PermissionNodes.EDITOR_PAIR), "nothing set leaves the operator list");
    }

    private static Server server(boolean operator, Map<String, PermissionDefault> declared) { return server(operator, declared, null); }

    private static Server server(boolean operator, Map<String, PermissionDefault> declared, Map<String, Tristate> luckPerms) {
        PluginManager plugins = Stubs.stub(PluginManager.class, (String method, Object[] arguments) ->
                method.equals("getPermission") && declared.containsKey((String) arguments[0]) ? new Permission((String) arguments[0], declared.get((String) arguments[0])) : null);
        OfflinePlayer away = Stubs.stub(OfflinePlayer.class, (String method, Object[] arguments) -> method.equals("isOp") ? operator : null);
        return Stubs.stub(Server.class, (String method, Object[] arguments) -> switch (method) {
            case "getOfflinePlayer" -> away;
            case "getPluginManager" -> plugins;
            case "getServicesManager" -> services(luckPerms);
            default -> null;
        });
    }

    private static ServicesManager services(Map<String, Tristate> set) {
        if (set == null) return Stubs.stub(ServicesManager.class, (String method, Object[] arguments) -> method.equals("getKnownServices") ? Set.of() : null);
        CachedPermissionData permissions = Stubs.stub(CachedPermissionData.class, (String method, Object[] arguments) -> method.equals("checkPermission") ? set.getOrDefault((String) arguments[0], Tristate.UNDEFINED) : null);
        CachedDataManager data = Stubs.stub(CachedDataManager.class, (String method, Object[] arguments) -> method.equals("getPermissionData") ? permissions : null);
        User user = Stubs.stub(User.class, (String method, Object[] arguments) -> method.equals("getCachedData") ? data : null);
        UserManager users = Stubs.stub(UserManager.class, (String method, Object[] arguments) -> method.equals("loadUser") ? CompletableFuture.completedFuture(user) : null);
        LuckPerms api = Stubs.stub(LuckPerms.class, (String method, Object[] arguments) -> method.equals("getUserManager") ? users : null);
        RegisteredServiceProvider<LuckPerms> registered = new RegisteredServiceProvider<>(LuckPerms.class, api, ServicePriority.Normal, null);
        return Stubs.stub(ServicesManager.class, (String method, Object[] arguments) -> switch (method) {
            case "getKnownServices" -> Set.of(LuckPerms.class);
            case "getRegistration" -> registered;
            default -> null;
        });
    }
}

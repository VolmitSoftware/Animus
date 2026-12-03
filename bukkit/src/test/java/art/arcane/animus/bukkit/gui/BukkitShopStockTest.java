package art.arcane.animus.bukkit.gui;

import static art.arcane.animus.bukkit.Stubs.stub;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import art.arcane.animus.core.shop.ShopDocument;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.bukkit.Location;
import org.bukkit.Material;
import org.bukkit.Server;
import org.bukkit.World;
import org.bukkit.block.Block;
import org.bukkit.block.Container;
import org.bukkit.entity.Player;
import org.bukkit.inventory.Inventory;
import org.junit.jupiter.api.Test;

/** Which blocks new shop stock may go in, and that only a player who may build at one claims it. */
class BukkitShopStockTest {
    private static final UUID ALEX = UUID.fromString("a1000000-0000-0000-0000-000000000002");
    private static final ShopDocument.Container AT = new ShopDocument.Container("world", 1, 64, 2);
    private Material type = Material.CHEST;
    private boolean builds = true;
    private final List<String> probed = new ArrayList<>();
    private final Player alex = stub(Player.class, (String method, Object[] arguments) -> method.equals("getUniqueId") ? ALEX : null);
    private final Inventory inventory = stub(Inventory.class, (String method, Object[] arguments) -> null);
    private final Container state = stub(Container.class, (String method, Object[] arguments) -> method.equals("getInventory") ? inventory : null);
    private World world;
    private final Block block = stub(Block.class, (String method, Object[] arguments) -> switch (method) {
        case "getType" -> type;
        case "getState" -> state;
        case "getLocation" -> new Location(world, 1, 64, 2);
        default -> null;
    });
    private final Server server = stub(Server.class, (String method, Object[] arguments) -> switch (method) {
        case "getWorld" -> world;
        case "isPrimaryThread" -> true;
        default -> null;
    });
    private final BukkitShopStock stock = new BukkitShopStock(server, (UUID player, Location at) -> true, (Player player, Block at) -> {
        probed.add(player.getUniqueId() + " " + at.getType());
        return builds;
    });

    BukkitShopStockTest() {
        world = stub(World.class, (String method, Object[] arguments) -> switch (method) {
            case "isChunkLoaded" -> true;
            case "getBlockAt" -> block;
            default -> null;
        });
    }

    @Test void onlyChestsTrappedChestsAndBarrelsHoldNewStock() {
        for (Material kept : List.of(Material.CHEST, Material.TRAPPED_CHEST, Material.BARREL)) assertTrue(BukkitShopStock.stockBlock(kept), kept.name());
        for (Material emptied : List.of(Material.SHULKER_BOX, Material.RED_SHULKER_BOX, Material.DISPENSER, Material.DROPPER, Material.CRAFTER, Material.HOPPER, Material.FURNACE))
            assertFalse(BukkitShopStock.stockBlock(emptied), emptied + " can be emptied without opening it");
    }

    @Test void aShulkerBoxIsRefusedForNewStock() {
        type = Material.SHULKER_BOX;
        assertEquals(Optional.of(BukkitShopStock.ONLY), stock.refusal(alex, AT));
        assertEquals(List.of(), probed, "no protection probe for a block that cannot hold stock");
    }

    @Test void aChestThePlayerMayOnlyOpenIsNotTheirsToClaim() {
        builds = false;
        assertEquals(Optional.of("protection does not let you build at the chest at 1 64 2"), stock.refusal(alex, AT));
        assertEquals(List.of(ALEX + " CHEST"), probed, "the probe asks as the player who claims it");
        builds = true;
        assertEquals(Optional.empty(), stock.refusal(alex, AT));
    }

    @Test void aProbeThatFailsRefusesTheChest() {
        BukkitShopStock failing = new BukkitShopStock(server, (UUID player, Location at) -> true, (Player player, Block at) -> { throw new IllegalStateException("listener broke"); });
        assertEquals(Optional.of("protection does not let you build at the chest at 1 64 2"), failing.refusal(alex, AT));
    }
}

package art.arcane.animus.core.migration;

import java.util.Locale;
import java.util.Map;

/** Entity names older Bukkit versions and Sentinel write, with the ids Minecraft uses now. */
final class EntityAliases {
    private static final Map<String, String> NAMES = Map.ofEntries(Map.entry("MUSHROOM_COW", "mooshroom"), Map.entry("SNOWMAN", "snow_golem"),
            Map.entry("PIG_ZOMBIE", "zombified_piglin"), Map.entry("PIGZOMBIE", "zombified_piglin"), Map.entry("ZOMBIE_PIGMEN", "zombified_piglin"),
            Map.entry("ENDERMEN", "enderman"), Map.entry("SNOWMEN", "snow_golem"), Map.entry("IRON_GOLEMS", "iron_golem"), Map.entry("ENDER_CRYSTAL", "end_crystal"),
            Map.entry("ENDER_SIGNAL", "eye_of_ender"), Map.entry("DROPPED_ITEM", "item"), Map.entry("PRIMED_TNT", "tnt"), Map.entry("FIREWORK", "firework_rocket"),
            Map.entry("LEASH_HITCH", "leash_knot"), Map.entry("FISHING_HOOK", "fishing_bobber"), Map.entry("LIGHTNING", "lightning_bolt"),
            Map.entry("THROWN_EXP_BOTTLE", "experience_bottle"), Map.entry("MINECART_CHEST", "chest_minecart"), Map.entry("MINECART_FURNACE", "furnace_minecart"),
            Map.entry("MINECART_HOPPER", "hopper_minecart"), Map.entry("MINECART_TNT", "tnt_minecart"), Map.entry("MINECART_MOB_SPAWNER", "spawner_minecart"),
            Map.entry("MINECART_COMMAND", "command_block_minecart"));

    /** The current id, without namespace, an older entity name stands for; a current name lower-cased. */
    static String current(String name) {
        return NAMES.getOrDefault(name.toUpperCase(Locale.ROOT), name.toLowerCase(Locale.ROOT));
    }

    /** Whether the upper-case name is one this table renames. */
    static boolean renamed(String upper) { return NAMES.containsKey(upper); }

    private EntityAliases() {}
}

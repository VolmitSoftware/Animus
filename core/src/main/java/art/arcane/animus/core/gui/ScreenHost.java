package art.arcane.animus.core.gui;

import art.arcane.animus.core.inventory.Economy;
import art.arcane.animus.core.inventory.ItemOps;
import art.arcane.animus.core.inventory.TradeInventory;
import art.arcane.animus.core.npc.NpcItem;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

/**
 * What screens need from a server platform. Every method that takes a player runs on that player's owner thread.
 * The platform cancels every click and drag in an Animus window, keeps player items out of it, and reports the four
 * bound clicks, closes and player events to {@link ScreenManager}.
 *
 * @param <P> the platform's online player
 * @param <S> the platform's item stack
 */
public interface ScreenHost<P, S> {
    UUID id(P player);
    String name(P player);
    /** A {@code viewer.*} property such as {@code level} or {@code world}, or null when the platform has none. */
    Object viewer(P player, String property);
    boolean permitted(P player, String node);
    /** What grants the node, in the words of a refusal: the node itself, or on mods {@code operator level 4}. */
    default String grantedBy(String node) { return node; }
    /** The player plays on the computer the server runs on. */
    default boolean local(P player) { return false; }
    /** Takes {@code levels} experience levels when the player has that many; false, and nothing taken, otherwise. */
    boolean takeLevels(P player, int levels);
    void giveLevels(P player, int levels);

    /**
     * Shows the frame. {@code window} is the token of the window already open for this screen, or null. Returns the
     * token of the window now showing, which is the same token when it was updated in place, or empty when the
     * platform cannot draw this frame (for example an unsupported resolution).
     */
    Optional<Object> show(P player, ScreenFrame frame, Object window);
    /** Closes the window if it is still the one given. */
    void close(P player, Object window);

    void message(P player, String text);
    void actionBar(P player, String text);
    void title(P player, String title, String subtitle, int fadeIn, int stay, int fadeOut);
    void sound(P player, String sound, String source, float volume, float pitch);
    /** Runs a command as the player, or as the console when the player is empty. */
    void command(Optional<P> player, String command);
    void broadcast(String text);

    /**
     * Where a player stands and looks. {@code worlds} holds every name the player's world answers to (its name, key
     * and the identity NPC positions use), so a hologram anchor written either way matches.
     */
    record Pose(java.util.Set<String> worlds, double x, double y, double z, double eyeY, float yaw, float pitch, boolean sneaking) {
        public Pose { worlds = java.util.Set.copyOf(worlds); }
        public boolean in(String world) { return worlds.contains(world); }
    }
    /** The player's pose, or empty when it cannot be read on this thread. */
    Optional<Pose> pose(P player);
    /** {@code world} is a {@code namespace:key} or world name. False when that world is not loaded or the move was refused. */
    boolean teleport(P player, String world, double x, double y, double z, float yaw, float pitch);
    /**
     * Shows a boss bar on the named lane for {@code ticks}, replacing the lane's previous bar; 0 ticks hides the lane.
     * {@code color} is pink, blue, red, green, yellow, purple or white; {@code style} solid or segmented_6, 10, 12 or 20.
     */
    void bossBar(P player, String lane, String title, float progress, String color, String style, int ticks);
    /** False when the effect is unknown on this server. */
    boolean effect(P player, String effect, int ticks, int amplifier);
    /** Spawns particles only this player sees. False when the particle is unknown or needs data. */
    boolean particle(P player, String particle, int count, double spread, double x, double y, double z);
    /**
     * Sends coloured text to the players in scope: {@code server}, {@code world} (the source's world) or
     * {@code radius} blocks around the source, optionally only those with a permission. Each send runs on its
     * recipient's owner.
     */
    void broadcast(P source, String text, String scope, double radius, Optional<String> permission);

    TradeInventory<S> inventory(P player);
    ItemOps<S> items();
    /** A real stack for an item, or empty after adding a field error. Name and lore are already coloured. */
    Optional<S> stack(NpcItem item, Optional<String> name, List<String> lore, List<String> errors);
    void drop(P player, S stack);
    Economy economy();
    /**
     * Opens an owned shop's containers on this thread for one trade, after checking that each block still holds an
     * inventory and that protection lets the shop's owner open it. A platform without container shops refuses.
     */
    default art.arcane.animus.core.shop.ShopStock<S> stock(art.arcane.animus.core.shop.ShopDocument shop) {
        return art.arcane.animus.core.shop.ShopStock.refused(NO_CHEST_SHOPS);
    }

    /** Whether players can keep shop stock in container blocks on this platform. */
    default boolean containerShops() { return false; }

    /** The container block the player looks at within reach, and where a shop's NPC would stand in front of it. Empty when there is none. */
    default Optional<art.arcane.animus.core.shop.ShopSpot> lookedAtContainer(P player) { return Optional.empty(); }

    /**
     * Why the player may not keep a shop's stock in this block now: it is not loaded on this thread, it holds no
     * inventory, or protection would not let the player open it. Empty when it may.
     */
    default Optional<String> stockRefusal(P player, art.arcane.animus.core.shop.ShopDocument.Container container) { return Optional.of(NO_CHEST_SHOPS); }

    /**
     * Whether a shop's chest block is gone: its chunk is loaded on this thread and the block holds no inventory any more,
     * as after its owner broke it. False whenever that cannot be told here, such as for an unloaded chunk.
     */
    default boolean containerGone(art.arcane.animus.core.shop.ShopDocument.Container container) { return false; }

    /** Opens the block's inventory for the player as if they opened it by hand; empty when it opened, else why not. */
    default Optional<String> openContainer(P player, art.arcane.animus.core.shop.ShopDocument.Container container) { return Optional.of(NO_CHEST_SHOPS); }

    /** Gives the shop maker item, found by its item marker like the wand; {@code NONE} on a platform without one. */
    default WandGift giveShopItem(P player) { return WandGift.NONE; }

    /** What a platform without container shops says to a buyer of a chest shop. */
    String NO_CHEST_SHOPS = "Chest shops need Paper, Spigot or Folia";
    /** What a platform without container shops says to a player who would make or run a shop. */
    String NO_PLAYER_SHOPS = "Player shops need Paper, Spigot or Folia";

    /** Why this platform cannot draw {@code frame}, such as a chest shape its menus lack; empty when it can. */
    default Optional<String> unshowable(ScreenFrame frame) { return Optional.empty(); }

    /**
     * What the player holds or wears in a hand or armor slot, in the definition item shape with its components. Empty
     * for an empty slot, for {@code body} and {@code saddle}, and on a platform that cannot read it.
     */
    default Optional<NpcItem> worn(P player, art.arcane.animus.core.npc.EquipmentSlot slot) { return Optional.empty(); }

    /** Whether the player holds the Animus selection wand in the main hand, found by its item marker, not its name. */
    default boolean holdsWand(P player) { return false; }
    /** Where {@link #giveWand} put the wand. */
    enum WandGift { GIVEN, MOVED, DROPPED, NONE }
    /**
     * A wand the player already carries goes to the main hand ({@code MOVED}); otherwise a new one goes into the
     * inventory ({@code GIVEN}), or at their feet when it is full ({@code DROPPED}). {@code NONE} on a platform without one.
     */
    default WandGift giveWand(P player) { return WandGift.NONE; }
    /** One chat line with its click chips; a platform without click text sends the console text. */
    default void chat(P player, art.arcane.animus.core.text.ChatLine line) { message(player, line.console()); }
    /** One chat line of formatted parts with click commands, such as dialogue answer buttons; without click text the parts are sent as plain text. */
    default void parts(P player, List<art.arcane.animus.core.text.TextPart> parts) {
        StringBuilder text = new StringBuilder();
        for (art.arcane.animus.core.text.TextPart part : parts) text.append(part.text());
        message(player, text.toString());
    }
    /** Gives experience points. False on a platform that cannot. */
    default boolean experience(P player, int points) { return false; }

    /**
     * A line of text asked of the player: an anvil, a sign or a chat capture. {@code hint} is an optional line shown
     * with it, such as the characters an id allows. {@code answer} runs once on the player's owner with the typed text,
     * or empty when the player cancelled, closed the input or left; it never runs twice.
     */
    record Prompt(String label, String initial, String hint, java.util.function.Consumer<Optional<String>> answer) {
        /** The characters an anvil title shows before it runs past the window's edge. */
        public static final int TITLE = 20;

        public Prompt {
            java.util.Objects.requireNonNull(label); java.util.Objects.requireNonNull(initial); java.util.Objects.requireNonNull(hint); java.util.Objects.requireNonNull(answer);
        }

        public Prompt(String label, String initial, java.util.function.Consumer<Optional<String>> answer) { this(label, initial, "", answer); }

        /** The label cut to fit an anvil title; the chat line keeps the whole label. */
        public String title() { return label.length() <= TITLE ? label : label.substring(0, TITLE - 3).stripTrailing() + "..."; }
    }

    /**
     * Asks the player for text. The caller has already hidden its window. False when this platform has no text input,
     * in which case {@code answer} is never called.
     */
    default boolean prompt(P player, Prompt prompt) { return false; }
}

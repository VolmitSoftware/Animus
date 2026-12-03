package art.arcane.animus.bukkit.gui;

import static art.arcane.animus.bukkit.Stubs.stub;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import art.arcane.animus.core.gui.ScreenHost;
import java.lang.reflect.Method;
import java.lang.reflect.Proxy;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import java.util.function.Function;
import net.md_5.bungee.api.chat.BaseComponent;
import org.bukkit.Material;
import org.bukkit.Server;
import org.bukkit.entity.Player;
import org.bukkit.event.Cancellable;
import org.bukkit.event.Event;
import org.bukkit.event.HandlerList;
import org.bukkit.event.inventory.InventoryOpenEvent;
import org.bukkit.event.inventory.ClickType;
import org.bukkit.event.inventory.InventoryAction;
import org.bukkit.event.inventory.InventoryClickEvent;
import org.bukkit.event.inventory.InventoryCloseEvent;
import org.bukkit.event.inventory.InventoryDragEvent;
import org.bukkit.event.inventory.InventoryType;
import org.bukkit.inventory.Inventory;
import org.bukkit.inventory.InventoryView;
import org.bukkit.inventory.ItemStack;
import org.bukkit.event.player.AsyncPlayerChatEvent;
import org.bukkit.event.player.PlayerEvent;
import org.bukkit.inventory.view.AnvilView;
import org.bukkit.plugin.EventExecutor;
import org.bukkit.plugin.Plugin;
import org.bukkit.plugin.PluginManager;
import org.junit.jupiter.api.Test;

/**
 * Bukkit prompts without a server: who is asked in chat, what is consumed, every cancel path, and every click and drag
 * in a prompt anvil, which never moves an item, including in the tick between the answer and the anvil closing.
 */
class BukkitPromptsTest {
    final UUID id = UUID.randomUUID();
    final List<String> told = new ArrayList<>();
    final List<Runnable> owner = new ArrayList<>();
    final List<Optional<String>> answers = new ArrayList<>();
    final List<String> cleared = new ArrayList<>();
    boolean showing = true;
    int serverCloses;

    final Inventory anvil = inventory("anvil"), own = inventory("own"), crafting = inventory("crafting");
    final Player player = proxy(Player.class, (Object proxy, Method method, Object[] arguments) -> switch (method.getName()) {
        case "getUniqueId" -> id;
        case "getName" -> "Alex";
        case "spigot" -> new Player.Spigot() {
            @Override public void sendMessage(BaseComponent... components) { told.add(BaseComponent.toPlainText(components)); }
        };
        case "getOpenInventory" -> showing ? view() : craftingView();
        case "closeInventory" -> { showing = false; serverCloses++; yield null; }
        case "hashCode" -> 1;
        case "equals" -> proxy == arguments[0];
        default -> throw new UnsupportedOperationException(method.getName());
    });
    final AnvilView view = proxy(AnvilView.class, (Object proxy, Method method, Object[] arguments) -> switch (method.getName()) {
        case "getTopInventory" -> anvil;
        case "getBottomInventory" -> own;
        case "getPlayer" -> player;
        case "convertSlot" -> arguments[0];
        case "getRenameText" -> "jeb_";
        case "getType" -> InventoryType.ANVIL;
        case "hashCode" -> 2;
        case "equals" -> proxy == arguments[0];
        default -> throw new UnsupportedOperationException(method.getName());
    });
    final BukkitPrompts prompts = new BukkitPrompts((Player who, Runnable work) -> owner.add(work));

    @SuppressWarnings("unchecked")
    static <T> T proxy(Class<T> type, java.lang.reflect.InvocationHandler handler) {
        return (T) Proxy.newProxyInstance(BukkitPromptsTest.class.getClassLoader(), new Class<?>[]{type}, handler);
    }

    Inventory inventory(String name) {
        return proxy(Inventory.class, (Object proxy, Method method, Object[] arguments) -> switch (method.getName()) {
            case "clear" -> { if (arguments == null) cleared.add(name); yield null; }
            case "getSize" -> 3;
            case "hashCode" -> name.hashCode();
            case "equals" -> proxy == arguments[0];
            case "toString" -> name;
            default -> throw new UnsupportedOperationException(method.getName());
        });
    }

    AnvilView view() { return view; }

    InventoryView craftingView() {
        return proxy(InventoryView.class, (Object proxy, Method method, Object[] arguments) -> switch (method.getName()) {
            case "getTopInventory" -> crafting;
            default -> throw new UnsupportedOperationException(method.getName());
        });
    }

    void run() { while (!owner.isEmpty()) owner.removeFirst().run(); }

    void ask() { prompts.ask(player, new ScreenHost.Prompt("Player name", "Notch", answers::add)); }

    void watch() { prompts.watch(player, new ScreenHost.Prompt("Name", "old", answers::add), anvil); }

    InventoryClickEvent click(int slot, ClickType type) {
        return new InventoryClickEvent(view, slot < 3 ? InventoryType.SlotType.CRAFTING : InventoryType.SlotType.CONTAINER, slot, type, InventoryAction.UNKNOWN);
    }

    /** Every click type on the input, the empty middle slot and the player's own rows is refused. */
    void refusesEveryClickAwayFromTheResult(String when) {
        for (ClickType type : ClickType.values()) for (int slot : new int[]{BukkitPrompts.INPUT, 1, 5, 38}) {
            InventoryClickEvent event = click(slot, type);
            assertTrue(prompts.click(event), when + ": " + type + " on " + slot + " is the prompt's");
            assertTrue(event.isCancelled(), when + ": " + type + " on " + slot + " moves nothing");
        }
        InventoryDragEvent drag = new InventoryDragEvent(view, null, new ItemStack(Material.PAPER), false, Map.of(BukkitPrompts.INPUT, new ItemStack(Material.PAPER)));
        assertTrue(prompts.drag(drag));
        assertTrue(drag.isCancelled(), when + ": a drag moves nothing");
    }

    @Test void theChatFallbackTellsThePlayerWhatToTypeAndConsumesOnlyTheAnswer() {
        ask();
        assertEquals("Type Player name (now Notch) in chat, or type cancel", told.getLast().replaceAll("§.", ""));
        assertTrue(prompts.chatted(player, " jeb_ "), "the answer is not broadcast");
        assertTrue(answers.isEmpty(), "the answer waits for the owner");
        run();
        assertEquals(List.of(Optional.of("jeb_")), answers);
        assertFalse(prompts.chatted(player, "hello"), "later lines are ordinary chat");
    }

    @Test void typingCancelLeavingOrDyingCancels() {
        ask();
        assertTrue(prompts.chatted(player, "Cancel"));
        ask();
        prompts.forget(player);
        run();
        assertEquals(List.of(Optional.<String>empty(), Optional.<String>empty()), answers);
        assertFalse(prompts.chatted(player, "late"));
    }

    @Test void onlyAClickOnTheResultAnswersAndTheAnvilStaysLockedUntilItCloses() {
        watch();
        refusesEveryClickAwayFromTheResult("waiting");
        assertTrue(answers.isEmpty(), "only the result answers");
        InventoryClickEvent confirm = click(BukkitPrompts.RESULT, ClickType.LEFT);
        assertTrue(prompts.click(confirm));
        assertTrue(confirm.isCancelled(), "the result paper is never taken");
        refusesEveryClickAwayFromTheResult("answered, not yet closed");
        run();
        assertEquals(List.of(Optional.of("jeb_")), answers);
        assertEquals(List.of("anvil"), cleared, "the paper is gone before the anvil closes");
        assertEquals(1, serverCloses);
        assertFalse(prompts.click(click(BukkitPrompts.INPUT, ClickType.LEFT)), "a later window is not the prompt's");
    }

    @Test void onTheResultOnlyTheClicksAMenuMapsAnswerAsOnModServers() {
        watch();
        for (ClickType type : List.of(ClickType.NUMBER_KEY, ClickType.MIDDLE, ClickType.DROP, ClickType.CONTROL_DROP, ClickType.DOUBLE_CLICK, ClickType.SWAP_OFFHAND)) {
            InventoryClickEvent event = click(BukkitPrompts.RESULT, type);
            assertTrue(prompts.click(event), type.name());
            assertTrue(event.isCancelled(), type + " moves nothing");
        }
        run();
        assertTrue(answers.isEmpty(), "a number key, Q or a middle click does not answer: " + answers);
        prompts.click(click(BukkitPrompts.RESULT, ClickType.SHIFT_RIGHT));
        run();
        assertEquals(List.of(Optional.of("jeb_")), answers);
    }

    @Test void escapeEmptiesTheAnvilFirstAndCancelsOnce() {
        watch();
        showing = false;
        assertTrue(prompts.closed(new InventoryCloseEvent(view)));
        assertEquals(List.of("anvil"), cleared, "emptied before the server hands its items back");
        run();
        assertEquals(List.of(Optional.<String>empty()), answers);
        assertEquals(0, serverCloses);
        assertFalse(prompts.closed(new InventoryCloseEvent(view)));
    }

    @Test void escapeInTheTickAfterAnAnswerStillEmptiesTheAnvil() {
        watch();
        prompts.click(click(BukkitPrompts.RESULT, ClickType.LEFT));
        showing = false;
        assertTrue(prompts.closed(new InventoryCloseEvent(view)));
        run();
        assertEquals(List.of(Optional.of("jeb_")), answers, "the answer stands");
        assertEquals(List.of("anvil", "anvil"), cleared);
        assertEquals(0, serverCloses);
    }

    /** Paper's chat event and its signed message, as types of their own: the real ones are not on this test's classpath. */
    public static final class Signed {
        public String message() { return "Greeter"; }
    }

    public static final class PaperChat extends Event {
        private static final HandlerList HANDLERS = new HandlerList();

        public Signed signedMessage() { return new Signed(); }

        @Override public HandlerList getHandlers() { return HANDLERS; }
    }

    @Test void paperChatIsReadThroughTheMessageTypeItsEventReturns() {
        Function<Event, String> text = BukkitPrompts.paperChatText(PaperChat.class);
        assertEquals("Greeter", text.apply(new PaperChat()));
        assertNull(BukkitPrompts.paperChatText(InventoryOpenEvent.class), "an event without a signed message is not Paper's chat");
    }

    /** Paper's chat event for a player, carrying the line it would broadcast. */
    public static final class PaperPlayerChat extends PlayerEvent implements Cancellable {
        private static final HandlerList HANDLERS = new HandlerList();
        private final String line;
        private boolean cancelled;

        public PaperPlayerChat(Player player, String line) { super(player); this.line = line; }
        public Line signedMessage() { return new Line(line); }
        @Override public boolean isCancelled() { return cancelled; }
        @Override public void setCancelled(boolean cancel) { cancelled = cancel; }
        @Override public HandlerList getHandlers() { return HANDLERS; }
        public static HandlerList getHandlerList() { return HANDLERS; }
    }

    public record Line(String text) { public String message() { return text; } }

    @Test void anAnswerIsCancelledInBukkitsChatEventAsWellAsPapers() throws Exception {
        Map<Class<?>, EventExecutor> executors = new HashMap<>();
        PluginManager plugins = proxy(PluginManager.class, (Object proxy, Method method, Object[] arguments) -> {
            if (method.getName().equals("registerEvent")) executors.put((Class<?>) arguments[0], (EventExecutor) arguments[3]);
            return null;
        });
        Server server = stub(Server.class, (String method, Object[] arguments) -> method.equals("getPluginManager") ? plugins : null);
        Plugin plugin = stub(Plugin.class, (String method, Object[] arguments) -> method.equals("getServer") ? server : null);
        prompts.register(plugin, PaperPlayerChat.class);
        assertEquals(Set.of(AsyncPlayerChatEvent.class, PaperPlayerChat.class), executors.keySet());
        ask();
        AsyncPlayerChatEvent bukkit = new AsyncPlayerChatEvent(true, player, "jeb_", new HashSet<>());
        executors.get(AsyncPlayerChatEvent.class).execute(prompts, bukkit);
        assertTrue(bukkit.isCancelled(), "bridges and loggers on Bukkit's chat event never see the answer");
        ask();
        PaperPlayerChat paper = new PaperPlayerChat(player, "Notch");
        executors.get(PaperPlayerChat.class).execute(prompts, paper);
        assertTrue(paper.isCancelled());
        run();
        assertEquals(List.of(Optional.of("jeb_"), Optional.of("Notch")), answers);
        AsyncPlayerChatEvent later = new AsyncPlayerChatEvent(true, player, "hello", new HashSet<>());
        executors.get(AsyncPlayerChatEvent.class).execute(prompts, later);
        assertFalse(later.isCancelled(), "ordinary chat goes through");
    }
}

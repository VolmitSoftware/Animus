package art.arcane.animus.core.shop;

import art.arcane.animus.core.AnimusRuntime;
import art.arcane.animus.core.command.CommandActor;
import art.arcane.animus.core.text.Palette;
import art.arcane.animus.core.config.ShopSettings;
import art.arcane.animus.core.gui.GuiDocument;
import art.arcane.animus.core.gui.GuiScreen;
import art.arcane.animus.core.text.RichText;
import art.arcane.animus.core.gui.Screen;
import art.arcane.animus.core.gui.ScreenHost;
import art.arcane.animus.core.gui.ScreenManager;
import art.arcane.animus.core.gui.Screens;
import art.arcane.animus.core.inventory.Economy;
import art.arcane.animus.core.migration.ShopImporter;
import art.arcane.animus.core.npc.EquipmentSlot;
import art.arcane.animus.core.npc.NpcDefinition;
import art.arcane.animus.core.npc.NpcItem;
import art.arcane.animus.core.storage.DocumentStore;
import art.arcane.animus.core.storage.JsonDocuments;
import art.arcane.animus.core.runtime.NpcRuntime;
import art.arcane.animus.core.toolkit.Toolkit;
import java.io.IOException;
import java.nio.file.Path;
import java.time.Instant;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.Executor;
import java.util.concurrent.RejectedExecutionException;
import java.util.function.Consumer;
import java.util.function.Function;

/**
 * Chest GUIs and shops on one server: the catalog, the open windows, the durable counters and the {@code shop} and
 * {@code gui} subcommands. Player work runs on each player's owner; catalog reads run on the file lane.
 *
 * @param <P> the platform's online player
 * @param <S> the platform's item stack
 */
public final class ShopService<P, S> implements Screens<P, S>, AutoCloseable {
    private final AnimusRuntime runtime;
    private final ScreenHost<P, S> host;
    private final NpcRuntime<P, ?> living;
    private final Executor files;
    private final Function<String, Optional<UUID>> playerNamed;
    private final Consumer<String> log;
    private volatile ShopSettings settings;
    private final Path data;
    private final ScreenManager<P, S> screens;
    private final ShopStateStore store;
    private volatile ShopScreen.Context<S> context;
    private final AutoCloseable settingsListener;
    private volatile ShopCatalog catalog = ShopCatalog.EMPTY;
    private volatile List<String> notes = List.of();
    private volatile Map<String, NpcDefinition> bindingsSource;
    private volatile Map<UUID, ShopBinding> bindings = Map.of();
    private volatile boolean closed;
    private final PlayerShops players;

    /**
     * @param economy the platform's money provider; {@code economy = "none"} in {@code config.toml} replaces it
     * @param playerNamed finds an online player's UUID by exact name, on any thread
     */
    public ShopService(AnimusRuntime runtime, ScreenHost<P, S> host, NpcRuntime<P, ?> living, Executor files,
                       Function<String, Optional<UUID>> playerNamed, Consumer<String> log) throws IOException {
        this.runtime = Objects.requireNonNull(runtime);
        this.host = Objects.requireNonNull(host);
        this.living = Objects.requireNonNull(living);
        this.files = Objects.requireNonNull(files);
        this.playerNamed = Objects.requireNonNull(playerNamed);
        this.log = Objects.requireNonNull(log);
        settings = runtime.shopSettings();
        data = runtime.documents().resolve(ShopCatalog.SHOP_FOLDER).getParent();
        store = new ShopStateStore(data.resolve("state/shops"), data.resolve("logs/shops"), settings.flushMillis(), log);
        players = new PlayerShops(runtime::documents, files, () -> settings, () -> reload((ShopCatalog next) -> {}),
                (UUID player, String text) -> living.players().deliver(player, (P online) -> host.message(online, RichText.colorize(text))), log);
        context = context(settings);
        screens = new ScreenManager<>(host, (UUID npc) -> living.active(npc).isPresent(), log);
        screens.placeholders(runtime::placeholders);
        settingsListener = runtime.onSettings((art.arcane.animus.core.config.PluginSettings next) -> applySettings(next.shops()));
    }

    /** Why shop counters started without some saved data, for the startup banner; empty when everything loaded. */
    public String stateProblem() { return store.problem(); }

    /**
     * A hotload of {@code [shops]}: messages, price format, economy and the on/off switch apply to the next window and
     * trade, and {@code flushMillis} to the next counter write.
     */
    private void applySettings(ShopSettings next) {
        if (closed) return;
        store.flushMillis(next.flushMillis());
        settings = next;
        context = context(next);
    }

    private ShopScreen.Context<S> context(ShopSettings active) {
        ShopTransactions<S> transactions = new ShopTransactions<>(host.items(), economy(active, host.economy()), store.ledger(), Instant::now);
        return new ShopScreen.Context<>(active, transactions, Optional.of(store), Instant::now, players::lost, players::sold, (String id) -> catalog.shop(id));
    }

    /** Re-renders every open shop and chest GUI window on its viewer's owner, after a hotload changed what they show. */
    public void refreshOpen() {
        for (UUID viewer : screens.viewing())
            living.players().deliver(viewer, (P player) -> screens.viewer(viewer).ifPresent((ScreenManager<P, S>.Viewer open) -> open.refresh()));
    }

    /** The money provider shops and GUI economy actions use, after {@code [shops] economy}. */
    public static Economy economy(ShopSettings settings, Economy provider) {
        if (!settings.enabled()) return Economy.none("shops are disabled in config.toml");
        return settings.economy().equals("none") ? Economy.none("economy = \"none\" in config.toml") : provider;
    }

    public ScreenManager<P, S> screens() { return screens; }
    /** How prices read now, with the economy and {@code [shops]} settings a hotload last set. */
    public Prices prices() { return new Prices(context.transactions().economy(), settings); }
    /** An online player's UUID by exact name, on any thread. */
    public Optional<UUID> playerNamed(String name) { return playerNamed.apply(name); }
    public ShopCatalog catalog() { return catalog; }
    /** Container shops: which blocks hold whose stock, limits, and closing a shop whose chest is lost. */
    public PlayerShops players() { return players; }
    public boolean enabled() { return settings.enabled() && !closed; }
    public String status() {
        ShopCatalog current = catalog;
        Optional<String> money = context.transactions().economy().unavailable();
        return "Shops " + (settings.enabled() ? "enabled" : "disabled") + " | shops=" + current.shops().size() + " | guis=" + current.guis().size()
                + " | problems=" + current.problems().size() + " | notes=" + notes.size() + " | open=" + screens.viewing().size()
                + " | economy=" + money.map((String reason) -> "unavailable (" + reason + ")").orElse("ready");
    }

    /** Reads the catalog on the file lane and reports problems to the log and the callback. The result completes once the new catalog is live, or at once when the queue refuses the work. */
    public CompletableFuture<Void> reload(Consumer<ShopCatalog> done) {
        CompletableFuture<Void> published = new CompletableFuture<>();
        try {
            files.execute(() -> {
                try {
                    ShopCatalog next;
                    try {
                        next = ShopCatalog.load(data, runtime.behaviorSettings().actions()::commandAllowed);
                    } catch (IOException | RuntimeException failure) {
                        log.accept("Shop and GUI catalog could not be read: " + failure.getMessage());
                        next = new ShopCatalog(catalog.guis(), catalog.shops(), List.of("catalog: " + failure.getMessage()));
                    }
                    next = next.retaining(catalog, data, runtime.behaviorSettings().actions()::commandAllowed);
                    catalog = next;
                    players.index(next);
                    notes = notes(next, settings.defaultStyle());
                    next.problems().stream().limit(40).forEach((String problem) -> log.accept("Shop or GUI refused: " + problem));
                    notes.stream().limit(40).forEach((String note) -> log.accept("Shop note: " + note));
                    done.accept(next);
                } finally { published.complete(null); }
            });
        } catch (RejectedExecutionException full) { log.accept("Shop catalog reload refused: the file queue is full"); published.complete(null); }
        return published;
    }

    /** Every shop's {@link ShopNotes}, in its own style or the server default, prefixed with the shop id. */
    static List<String> notes(ShopCatalog catalog, ShopDocument.Style fallback) {
        List<String> notes = new ArrayList<>();
        for (ShopDocument shop : catalog.shops().values())
            for (String note : ShopNotes.of(shop, shop.style().orElse(fallback), catalog::gui)) notes.add(shop.id() + " " + note);
        return List.copyOf(notes);
    }

    /**
     * A validated NPC click on the player's owner. Opens the NPC's shop when its definition binds one; the owner of a
     * container shop who may run shops gets its menu instead, as in Shopkeepers. Returns true when the click belonged to a shop.
     */
    public boolean interacted(P player, UUID npc, boolean attack, boolean sneaking) {
        if (!enabled()) return false;
        ShopBinding binding = binding(npc);
        if (binding == null || !binding.opensOn(attack)) return false;
        if (sneaking && host.permitted(player, "animus.admin")) return false;
        UUID clicker = host.id(player);
        Optional<ShopDocument> owned = catalog.shop(binding.shop()).filter((ShopDocument shop) -> shop.stocked() && shop.owns(clicker));
        Optional<Toolkit<?, ?>> menu = Toolkit.of(screens);
        if (owned.isPresent() && menu.isPresent() && host.permitted(player, art.arcane.animus.core.command.PermissionNodes.SHOPS_CREATE)) {
            menu.get().manageShop(clicker, owned.get().id());
            return true;
        }
        openShop(player, binding.shop(), Optional.of(npc), Optional.empty(), Optional.empty());
        return true;
    }

    /** On the player's owner, in the style the shop and its NPC choose. */
    public boolean openShop(P player, String id, Optional<UUID> npc) { return openShop(player, id, npc, Optional.empty(), Optional.empty()); }

    /**
     * On the player's owner. {@code style} replaces the style the shop and its NPC would choose; {@code as} is an NPC's
     * binding to open it with when the window belongs to no NPC.
     */
    private boolean openShop(P player, String id, Optional<UUID> npc, Optional<ShopDocument.Style> style, Optional<ShopBinding> as) {
        if (!enabled()) return false;
        return screens.open(player, npc, (ScreenManager<P, S>.Viewer viewer) -> shop(viewer, id, style, as));
    }

    /** On the player's owner. */
    public boolean openGui(P player, String id, Map<String, String> args, Optional<UUID> npc) {
        if (!enabled()) return false;
        return screens.open(player, npc, (ScreenManager<P, S>.Viewer viewer) -> gui(viewer, id, args));
    }

    @Override public Optional<Screen> gui(ScreenManager<P, S>.Viewer viewer, String id, Map<String, String> args) {
        Optional<GuiDocument> document = catalog.gui(id);
        if (document.isEmpty()) { host.message(viewer.player(), RichText.colorize(settings.message("shopMissing").replace("{shop}", id))); return Optional.empty(); }
        GuiScreen<P, S> screen = new GuiScreen<>(document.get(), viewer, this, args);
        if (!screen.shown()) { host.message(viewer.player(), RichText.colorize(settings.message("shopPermission"))); return Optional.empty(); }
        return Optional.of(screen);
    }

    @Override public Optional<Screen> shop(ScreenManager<P, S>.Viewer viewer, String id) { return shop(viewer, id, Optional.empty(), Optional.empty()); }

    /**
     * The style is the first of {@code override}, the opening NPC's {@code animus:shop} style (or {@code as}'s), the
     * shop's style and {@code [shops] style}. The NPC's villager look applies only when its binding names this shop.
     */
    private Optional<Screen> shop(ScreenManager<P, S>.Viewer viewer, String id, Optional<ShopDocument.Style> override, Optional<ShopBinding> as) {
        ShopCatalog current = catalog;
        Optional<ShopDocument> shop = current.shop(id);
        if (shop.isEmpty()) { host.message(viewer.player(), RichText.colorize(settings.message("shopMissing").replace("{shop}", id))); return Optional.empty(); }
        Optional<ShopBinding> bound = viewer.npc().map(this::binding).or(() -> as).filter((ShopBinding binding) -> binding.shop().equals(id));
        ShopDocument.Style style = override.or(() -> bound.flatMap(ShopBinding::style)).or(() -> shop.get().style()).orElse(settings.defaultStyle());
        ShopScreen.View<P, S> view = new ShopScreen.View<>(style, bound.flatMap(ShopBinding::villager), shop.get().layout().flatMap(current::gui), Optional.of(this));
        return ShopScreen.open(shop.get(), viewer, context, view);
    }

    @Override public Object npc(ScreenManager<P, S>.Viewer viewer, String property) {
        if (viewer.npc().isEmpty()) return null;
        Optional<NpcRuntime.ActiveNpc> active = living.active(viewer.npc().get());
        return switch (property) {
            case "uuid" -> viewer.npc().get().toString();
            case "id" -> active.map(NpcRuntime.ActiveNpc::id).orElse("");
            case "name" -> active.map(NpcRuntime.ActiveNpc::name).orElse("");
            case "spawned" -> active.isPresent();
            case "health" -> active.map((NpcRuntime.ActiveNpc npc) -> npc.state().health()).orElse(0.0);
            default -> null;
        };
    }

    private ShopBinding binding(UUID npc) {
        Map<String, NpcDefinition> snapshot = runtime.npcs().snapshot();
        if (snapshot != bindingsSource) {
            Map<UUID, ShopBinding> next = new HashMap<>();
            for (NpcDefinition definition : snapshot.values()) {
                try { ShopBinding.of(definition).ifPresent((ShopBinding binding) -> next.put(definition.uuid(), binding)); }
                catch (IllegalArgumentException invalid) { /* Definitions are validated on load; an invalid module binds nothing. */ }
            }
            bindings = Map.copyOf(next);
            bindingsSource = snapshot;
        }
        return bindings.get(npc);
    }

    /** Shop ids, for completion. */
    public List<String> shopIds() { return catalog.shops().keySet().stream().sorted().toList(); }

    /** {@code id | title | pages}, one row per loaded shop, for a paged listing. */
    public List<String> rows() {
        return catalog.shops().values().stream().map((ShopDocument shop) -> shop.id() + " | " + RichText.plain(shop.title()) + " | " + shop.pages().size() + " pages").toList();
    }

    public void reloadCommand(CommandActor actor) {
        reload((ShopCatalog next) -> answer(actor, "Reloaded " + next.shops().size() + " shops and " + next.guis().size() + " GUIs; " + next.problems().size() + " problems"));
    }

    /**
     * Opens a shop for the actor, or for the named player. With {@code npc} it opens as that NPC's click opens it, in the
     * NPC's window style and villager look, wherever the NPC is.
     */
    public void open(CommandActor actor, String shop, Optional<String> player, Optional<String> style, Optional<String> npc) {
        Optional<ShopDocument.Style> chosen = style.flatMap(ShopDocument.Style::of);
        if (style.isPresent() && chosen.isEmpty()) { actor.tell(Palette.error("style takes native or chest, not " + style.get())); return; }
        if (catalog.shop(shop).isEmpty()) { actor.tell(Palette.error(noShop(shop))); return; }
        Optional<ShopBinding> as = Optional.empty();
        if (npc.isPresent()) {
            Optional<NpcDefinition> definition = runtime.npcs().find(npc.get());
            if (definition.isEmpty()) { actor.tell(Palette.error("Unknown NPC " + npc.get())); return; }
            as = Optional.ofNullable(binding(definition.get().uuid())).filter((ShopBinding binding) -> binding.shop().equals(shop));
            if (as.isEmpty()) { actor.tell(Palette.error(npc.get() + " does not open " + shop)); return; }
        }
        Optional<ShopBinding> opened = as;
        deliver(actor, player, (P viewer) -> openShop(viewer, shop, Optional.empty(), chosen, opened));
    }

    /** {@code /animus shop create}: New shop for the container the player looks at. */
    public void create(CommandActor actor) {
        UUID id = actor.player().orElseThrow();
        Optional<Toolkit<?, ?>> menu = Toolkit.of(screens);
        if (!host.containerShops() || menu.isEmpty()) { actor.tell(Palette.error(ScreenHost.NO_PLAYER_SHOPS)); return; }
        deliver(actor, Optional.empty(), (P player) -> {
            Optional<ShopSpot> spot = host.lookedAtContainer(player);
            if (spot.isEmpty()) actor.tell(Palette.error("Look at your chest or barrel, within 5 blocks"));
            else menu.get().newShop(id, spot.get());
        });
    }

    /** {@code /animus shop item}: the shop maker item. */
    public void item(CommandActor actor) {
        Optional<Toolkit<?, ?>> menu = Toolkit.of(screens);
        if (!host.containerShops() || menu.isEmpty()) { actor.tell(Palette.error(ScreenHost.NO_PLAYER_SHOPS)); return; }
        menu.get().shopItem(actor.player().orElseThrow());
    }

    /** {@code /animus shop manage}: one shop's menu, or the list of the player's shops. */
    public void manage(CommandActor actor, Optional<String> shop) {
        Optional<Toolkit<?, ?>> menu = Toolkit.of(screens);
        if (!host.containerShops()) { actor.tell(Palette.error(ScreenHost.NO_PLAYER_SHOPS)); return; }
        if (menu.isEmpty()) { actor.tell(Palette.error("The Animus menu is not running on this server")); return; }
        UUID id = actor.player().orElseThrow();
        if (shop.isPresent()) menu.get().manageShop(id, shop.get());
        else menu.get().shopList(id);
    }

    /** Why players cannot make or run shops on this platform; empty where they can. */
    public Optional<String> playerShopsMissing() { return host.containerShops() ? Optional.empty() : Optional.of(ScreenHost.NO_PLAYER_SHOPS); }

    /** Clears the limits and stock counters of a shop, for everyone or one player by name or UUID. */
    public void reset(CommandActor actor, String shop, Optional<String> named) {
        if (catalog.shop(shop).isEmpty()) { actor.tell(Palette.error(noShop(shop))); return; }
        Optional<UUID> player = Optional.empty();
        if (named.isPresent()) {
            player = playerNamed.apply(named.get()).or(() -> { try { return Optional.of(UUID.fromString(named.get())); } catch (IllegalArgumentException invalid) { return Optional.empty(); } });
            if (player.isEmpty()) { actor.tell(Palette.error("Unknown player " + named.get())); return; }
        }
        store.ledger().reset(shop, player);
        actor.tell(Palette.success("Cleared limits and stock of " + shop + named.map((String name) -> " for " + name).orElse("")));
    }

    /**
     * Adds the item in the player's main hand to the shop as one offer: a buy or sell offer at {@code price}, or a trade
     * for what the off hand holds. A shop with no file yet gets one. The catalog reloads once the file is saved.
     */
    public void stock(CommandActor actor, String shop, String mode, Optional<String> price, int page) {
        Optional<ShopDocument.Mode> named = ShopDocument.Mode.of(mode);
        if (named.isEmpty()) { actor.tell(Palette.error("mode takes buy, sell or trade, not " + mode)); return; }
        ShopDocument.Mode chosen = named.get();
        Optional<java.math.BigDecimal> amount;
        try { amount = price.map(java.math.BigDecimal::new); }
        catch (NumberFormatException notNumber) { actor.tell(Palette.error("price takes a number, such as price=10 or price=2.5, not " + price.orElse(""))); return; }
        String path;
        try { path = art.arcane.animus.core.editor.EditorDocuments.pathFor(art.arcane.animus.core.editor.DocumentKind.SHOP, shop); }
        catch (art.arcane.animus.core.editor.EditorError invalid) { actor.tell(Palette.error("A shop id is namespace:path in lowercase, such as town:baker, not " + shop)); return; }
        deliver(actor, Optional.empty(), (P player) -> {
            Optional<NpcItem> held = host.worn(player, EquipmentSlot.MAIN_HAND);
            if (held.isEmpty()) { actor.tell(Palette.error("Hold the item to offer in your main hand")); return; }
            Optional<NpcItem> cost = host.worn(player, EquipmentSlot.OFF_HAND);
            fileWork(actor, "Shop stock", () -> {
                String current = runtime.documents().read(path);
                com.google.gson.JsonObject document = current == null ? ShopOffers.empty(shop) : JsonDocuments.object(current);
                ShopOffers.Added added = ShopOffers.add(document, chosen, held.get(), cost, amount, page);
                String tx = runtime.documents().commit(List.of(new DocumentStore.Change(path, current == null ? "missing" : JsonDocuments.hash(current), JsonDocuments.write(added.document()))));
                answer(actor, Palette.success(stockLine(current == null, shop, chosen, held.get().count(), held.get().id(), added.slot(), page) + "; tx " + tx));
                reload((ShopCatalog next) -> {});
            });
        });
    }

    /** Reads a dtlTraders or Shopkeepers folder from {@code imports/inbox/}, with an optional saves file there too. */
    public void importPreview(CommandActor actor, String folder, Optional<String> saves) {
        if (!folder.matches("[A-Za-z0-9_-]{1,64}") || saves.isPresent() && !saves.get().matches("[A-Za-z0-9_-]{1,64}\\.yml")) {
            actor.tell(Palette.error("Shop import takes a folder and an optional .yml file directly under imports/inbox/"));
            return;
        }
        fileWork(actor, "Shop import", () -> {
            Optional<Path> savesFile = saves.isPresent() ? Optional.of(runtime.documents().resolve("imports/inbox/" + saves.get())) : Optional.empty();
            ShopImporter.Preview preview = new ShopImporter().preview(runtime.documents().resolve("imports/inbox/" + folder), savesFile, runtime.documents());
            answer(actor, "Shop preview " + preview.id() + ": " + preview.shops() + " shops, " + preview.entries() + " entries, "
                    + preview.issues() + " issues, limit data " + preview.limitStatus() + "; nothing installed");
            answer(actor, "Next: /animus import shops apply " + preview.id());
        });
    }

    public void importApply(CommandActor actor, String importId) {
        fileWork(actor, "Shop import", () -> {
            String transaction = new ShopImporter().apply(runtime.documents(), importId);
            answer(actor, Palette.success("Shop import applied; tx " + transaction));
            reload((ShopCatalog next) -> answer(actor, "Loaded " + next.shops().size() + " shops, " + next.problems().size() + " problems; imported limit counts load at restart"));
        });
    }

    @FunctionalInterface private interface FileWork { void run() throws IOException; }

    private void fileWork(CommandActor actor, String label, FileWork work) {
        try {
            files.execute(() -> {
                try { work.run(); }
                catch (IOException | RuntimeException failure) { answer(actor, Palette.error(label + ": " + failure.getMessage())); }
            });
        } catch (RejectedExecutionException full) { actor.tell(Palette.error(CommandActor.BUSY)); }
    }

    /** The shop and chest GUI files that failed to load, then notes on offers a shop's style cannot show exactly, for a paged listing. */
    public List<String> problemRows() {
        List<String> rows = new ArrayList<>(catalog.problems());
        notes.forEach((String note) -> rows.add("note: " + note));
        return rows;
    }

    private void deliver(CommandActor actor, Optional<String> named, Consumer<P> work) {
        Optional<UUID> target = named.isPresent() ? playerNamed.apply(named.get()) : actor.player();
        if (target.isEmpty()) { actor.tell(Palette.error(named.map((String name) -> "Unknown player " + name).orElse("Give player= from the console"))); return; }
        if (!living.players().deliver(target.get(), work)) actor.tell(Palette.error("That player is not online; check the name with tab completion"));
    }

    private void answer(CommandActor actor, String message) { if (!closed && !actor.reply(() -> actor.tell(message))) log.accept(message); }

    /** The refusal for a shop id no shop file has. */
    static String noShop(String id) { return "No shop named " + id + "; /animus shop list shows them"; }

    /** Forgets every window; the caller closes the platform windows. Then saves the counters. */
    @Override public void close() {
        if (closed) return;
        closed = true;
        try { settingsListener.close(); } catch (Exception ignored) { /* Removing a listener cannot fail. */ }
        screens.clear();
        store.close();
    }

    /**
     * The reply to {@code /animus shop stock}, from the shop's side and with the slot counted from 1, such as "Made shop
     * town:smith; it sells 4 bread in slot 1 of page 1". The file keeps the slot from 0.
     */
    static String stockLine(boolean created, String shop, ShopDocument.Mode mode, int count, String item, int slot, int page) {
        String verb = switch (mode) { case BUY -> "sells"; case SELL -> "buys"; case TRADE -> "trades"; };
        String what = count + " " + item.substring(item.indexOf(':') + 1).replace('_', ' ');
        return (created ? "Made shop " + shop + "; it " : shop + " now ") + verb + " " + what + " in slot " + (slot + 1) + " of page " + page;
    }
}

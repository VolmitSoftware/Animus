package art.arcane.animus.core.config;

import art.arcane.animus.core.npc.NpcItem;
import art.arcane.animus.core.platform.MinecraftIds;
import art.arcane.animus.core.shop.ShopDocument;
import art.arcane.animus.core.text.Palette;
import java.text.DecimalFormat;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Set;

/**
 * {@code [shops]} in {@code config.toml}. {@code economy} is {@code auto} (Vault on Bukkit when installed) or
 * {@code none}. {@code style} is the window a shop opens when neither the shop nor its NPC names one: {@code chest} or
 * {@code native}. {@code playerLimit} is how many shops a player may own without an {@code animus.shops.limit.<n>}
 * node, and {@code currency} the item a new offer in a player's shop asks for at first. {@code messages} overrides any
 * of the default texts; placeholders are written {@code {name}}.
 */
public record ShopSettings(boolean enabled, String economy, String style, String priceFormat, int flushMillis, int playerLimit, String currency,
                           Map<String, String> messages) {
    public static final int MAXIMUM_PLAYER_LIMIT = 1000;
    public static final Map<String, String> DEFAULT_MESSAGES = defaults();
    public static final ShopSettings DEFAULT = new ShopSettings(true, "auto", "chest", "#,##0.##", 2000, 3, "minecraft:emerald", DEFAULT_MESSAGES);

    public ShopSettings {
        if (playerLimit < 0 || playerLimit > MAXIMUM_PLAYER_LIMIT) throw new IllegalArgumentException("playerLimit must be within 0.." + MAXIMUM_PLAYER_LIMIT + ", not " + playerLimit);
        if (!NpcItem.validId(currency)) throw new IllegalArgumentException("currency must be an item id such as minecraft:emerald, not " + currency);
        currency = MinecraftIds.normalize(currency);
        if (!Set.of("auto", "none").contains(economy)) throw new IllegalArgumentException("economy must be auto or none");
        if (ShopDocument.Style.of(style).isEmpty()) throw new IllegalArgumentException("style must be chest or native");
        try { new DecimalFormat(priceFormat); }
        catch (IllegalArgumentException invalid) { throw new IllegalArgumentException("priceFormat is not a decimal pattern: " + priceFormat, invalid); }
        if (flushMillis < 100 || flushMillis > 60_000) throw new IllegalArgumentException("flushMillis must be within 100..60000");
        Map<String, String> merged = new LinkedHashMap<>(DEFAULT_MESSAGES);
        for (Map.Entry<String, String> message : messages.entrySet()) {
            if (!DEFAULT_MESSAGES.containsKey(message.getKey())) throw new IllegalArgumentException("messages." + message.getKey() + " is not a shop message");
            if (message.getValue() == null || message.getValue().length() > 512) throw new IllegalArgumentException("messages." + message.getKey() + " must be at most 512 characters");
            merged.put(message.getKey(), message.getValue());
        }
        messages = Map.copyOf(merged);
    }

    public ShopDocument.Style defaultStyle() { return ShopDocument.Style.of(style).orElseThrow(); }

    public String message(String key) { return messages.getOrDefault(key, key); }

    private static Map<String, String> defaults() {
        Map<String, String> texts = new LinkedHashMap<>();
        texts.put("bought", "&aBought {item} for {price}.");
        texts.put("boughtFree", "&aReceived {item}.");
        texts.put("sold", "&aSold {item} for {price}.");
        texts.put("traded", "&aTraded for {item}.");
        texts.put("purchased", "&aPurchased {item} for {price}.");
        texts.put("notTradable", "&7That item is not for sale.");
        texts.put("noPermission", "&cYou do not have permission for that.");
        texts.put("limitReached", "&cYou have reached the limit for {item}.");
        texts.put("outOfStock", "&c{item} is out of stock.");
        texts.put("outOfStockChest", "&c{shop} is out of {item}: {reason}.");
        texts.put("economyUnavailable", "&cMoney trades are unavailable: {reason}");
        texts.put("insufficientFunds", "&cYou need {price} for that.");
        texts.put("notEnoughLevels", "&cYou need {levels} levels for that.");
        texts.put("inventoryFull", "&cYour inventory has no room for {item}.");
        texts.put("notEnoughItems", "&cYou need {reason}.");
        texts.put("nothingToSell", "&cYou have no {item} to sell.");
        texts.put("paymentFailed", "&cThe payment failed; your items were returned.");
        texts.put("failed", "&cThat trade failed and was undone: {reason}");
        texts.put("containerFull", "&cThe shop's chest has no room for your items.");
        texts.put("containerUnavailable", "&cThe shop's chest cannot be used: {reason}");
        texts.put("shopMissing", "&cThe shop {shop} is not available.");
        texts.put("shopPermission", "&cYou cannot use this shop.");
        texts.put("closed", "&c{shop} is closed: {reason}.");
        texts.put("changed", "&e{shop} changed; check the offer again.");
        texts.put("refundFailed", "&cThat trade failed and {price} could not be refunded; tell staff.");
        texts.put("bookCopy", "Copy of {title}");
        texts.put("noPages", "&cThis shop has nothing you can use.");
        texts.put("empty", "&7Nothing here yet");
        texts.put("emptyHint", "&7No offers have been added to this shop");
        texts.put("priceLine", "&7Price: &f{price}");
        texts.put("payLine", "&7Pays: &f{price}");
        texts.put("levelsLine", "&7Levels: &f{levels}");
        texts.put("freeLine", "&7Free");
        texts.put("needsLine", "&7Needs:");
        texts.put("givesLine", "&7Gives:");
        texts.put("goodsLine", "&8- &f{item}");
        texts.put("limitLine", "&7Limit: &f{used}/{limit}");
        texts.put("resetLine", "&7Resets every {period}");
        texts.put("stockLine", "&7Stock: &f{left}");
        texts.put("lockedLine", "&cNeeds permission");
        texts.put("stackLine", "&8Shift-click for a stack");
        texts.put("previous", Palette.PINK + "Previous page");
        texts.put("next", Palette.PINK + "Next page");
        texts.put("close", "&cClose");
        texts.put("mode", Palette.PINK_LIGHT + "Showing: {mode}");
        texts.put("modeHint", "&7Click to switch");
        texts.put("modeBuy", "Buy");
        texts.put("modeSell", "Sell");
        texts.put("modeTrade", "Trade");
        texts.put("confirmTitle", "&8Confirm purchase");
        texts.put("confirm", "&aConfirm");
        texts.put("cancel", "&cCancel");
        texts.put("tokenPrice", "&e{price}");
        texts.put("tokenFree", "&aFree");
        texts.put("tokenPays", "&ePays {price}");
        texts.put("merchantTitle", "{title} - {level}");
        texts.put("level1", "Novice");
        texts.put("level2", "Apprentice");
        texts.put("level3", "Journeyman");
        texts.put("level4", "Expert");
        texts.put("level5", "Master");
        return Map.copyOf(texts);
    }
}

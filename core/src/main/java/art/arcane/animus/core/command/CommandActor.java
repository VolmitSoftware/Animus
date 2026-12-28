package art.arcane.animus.core.command;

import art.arcane.animus.core.text.ChatLine;
import art.arcane.animus.core.text.Palette;
import art.arcane.animus.core.virtual.Vec3;
import art.arcane.animus.core.virtual.WorldPosition;
import art.arcane.volmlib.util.director.help.DirectorMiniMenu;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import net.kyori.adventure.text.minimessage.MiniMessage;

/** Whoever issued an Animus command: a player or the console. Read and answer only on the actor's own owner. */
public interface CommandActor {
    /** Shown when more edits wait than [files] maximumOperations allows; scripts should pause briefly and send the command again. */
    String BUSY = "File queue full ([files] maximumOperations edits are waiting); wait a moment and send it again";
    boolean permitted(String node);
    /** What grants the node, in the words of a refusal: the node itself, or on mods {@code operator level 4}. */
    default String grantedBy(String node) { return node; }
    /** The player plays on the computer the server runs on; false for the console. */
    default boolean local() { return false; }
    /** One reply line in the Animus look; plain text gets the {@code [Animus]} prefix. */
    void tell(String message);
    /** The player's UUID; empty for the console, a command block and any other source without one. */
    Optional<UUID> player();
    /** The server's own console typed the command. RCON, command blocks, functions and other entities are not it. */
    default boolean console() { return false; }
    /** {@link #player()} typed the command, and nobody else through a command block, a function or {@code /execute as}. */
    default boolean typed() { return player().isPresent(); }
    /** Runs the action on the actor's owner later. False when it cannot be accepted. */
    boolean reply(Runnable action);

    /** The actor the platform made, under any wrapper a command runs it in; platform code reads its sender from this one. */
    default CommandActor origin() { return this; }

    /** Where the player stands, for commands that default to it; empty for the console. Read on the actor's owner. */
    default Optional<WorldPosition> position() { return Optional.empty(); }

    /** Which way the player faces, for {@code ^} coordinates; empty for the console. Read on the actor's owner. */
    default Optional<Coordinates.Facing> facing() { return Optional.empty(); }

    /** The block the player looks at within reach, for completing coordinates; empty for the console or open air. */
    default Optional<Vec3> target() { return Optional.empty(); }

    /** Plays {@code sound} to the player on the player's own owner; the console hears nothing. */
    default void play(CommandSound sound) {}

    /** UUIDs of mobs near the player, living entities that are not players, nearest first, for completing combat targets; empty for the console. */
    default List<UUID> nearby() { return List.of(); }

    /** UUIDs of the other players near the player, nearest first, for completing a player's UUID; empty for the console. */
    default List<UUID> nearbyPlayers() { return List.of(); }

    /** Whether the running command was given no NPC, so the player's selection stands in for it. */
    default boolean npcLeftOut() { return false; }

    /** A line exactly as given, without the prefix. */
    default void plain(String line) { tell(line); }

    /** A line with click chips. Platforms that show hover and click override this; the default prints the console text. */
    default void rich(ChatLine line) { plain(line.console()); }

    /** {@code message} as the line {@link #tell} sends: the prefix, then transaction ids, long ids and links as chips. */
    default ChatLine line(String message) { return ChatLine.parse(Palette.reply(message)); }

    /**
     * One {@code /animus} help page: the shared menu look for a player, the plain form for the console. A short page is
     * a few chat lines that leave the chat window as it was.
     */
    default void help(AnimusHelp.Page page) {
        if (player().isEmpty()) AnimusHelp.console(page).forEach(this::plain);
        else if (page.brief()) AnimusHelp.brief(page).forEach(this::rich);
        else page(AnimusHelp.lines(page));
    }

    /** A paged listing in the help look: the page for a player, every row for the console. */
    default void menu(DirectorMiniMenu.ContentMenu menu) {
        if (player().isEmpty()) DirectorMiniMenu.renderContentConsole(menu).forEach(this::plain);
        else page(DirectorMiniMenu.renderContent(menu, AnimusDirector.THEME, AnimusDirector.TEXT));
    }

    /**
     * A whole page of MiniMessage lines, as VolmLib's menus render them: each line in turn, below what the chat already
     * shows, with nothing pushed in front of it.
     */
    default void page(List<String> lines) {
        for (String line : lines) if (line != null && !line.isBlank()) miniMessage(line);
    }

    /** One MiniMessage line. Platforms that show hover and click send it styled; the default prints it as plain text. */
    default void miniMessage(String line) { plain(MiniMessage.miniMessage().stripTags(line)); }
}

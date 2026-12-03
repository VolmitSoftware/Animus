package art.arcane.animus.bukkit.event;

import java.util.Objects;
import java.util.Optional;
import java.util.UUID;
import org.bukkit.entity.Player;
import org.bukkit.event.Cancellable;
import org.bukkit.event.Event;
import org.bukkit.event.HandlerList;

/**
 * A player picked a dialogue choice and the click passed token, player, expiry and NPC validation. Fired on the thread
 * that owns the player, before the behavior hears the answer: cancelling it drops the answer, so the
 * {@code dialogue_choice} trigger does not fire. The prompt is used up either way.
 */
public final class VirtualNpcDialogueChoiceEvent extends Event implements Cancellable {
    private static final HandlerList HANDLERS = new HandlerList();
    private final Player player;
    private final UUID npcId;
    private final String npcKey;
    private final Optional<String> behavior;
    private final String prompt;
    private final String option;
    private boolean cancelled;

    /**
     * For code built against 1.3, without the NPC id: {@link #getNpcKey} answers an empty string.
     *
     * @param player the player who answered
     * @param npcId the NPC's UUID
     * @param behavior the behavior that asked, if known
     * @param prompt the question
     * @param option the chosen answer
     */
    public VirtualNpcDialogueChoiceEvent(Player player, UUID npcId, Optional<String> behavior, String prompt, String option) {
        this(player, npcId, "", behavior, prompt, option);
    }
    /**
     * The event for one answer.
     *
     * @param player the player who answered
     * @param npcId the NPC's UUID
     * @param npcKey the NPC's id
     * @param behavior the behavior that asked, if known
     * @param prompt the question
     * @param option the chosen answer
     * @since 1.4
     */
    public VirtualNpcDialogueChoiceEvent(Player player, UUID npcId, String npcKey, Optional<String> behavior, String prompt, String option) {
        this.player = Objects.requireNonNull(player);
        this.npcId = Objects.requireNonNull(npcId);
        this.npcKey = Objects.requireNonNull(npcKey);
        this.behavior = Objects.requireNonNull(behavior);
        this.prompt = Objects.requireNonNull(prompt);
        this.option = Objects.requireNonNull(option);
    }

    /** {@return the player who answered} */
    public Player getPlayer() { return player; }
    /** {@return the NPC's UUID} */
    public UUID getNpcId() { return npcId; }
    /** {@return the NPC id used in commands and file names, such as {@code guard}; empty when the event was made without it} */
    public String getNpcKey() { return npcKey; }
    /** {@return the behavior that asked, if known} */
    public Optional<String> getBehavior() { return behavior; }
    /** {@return the question} */
    public String getPrompt() { return prompt; }
    /** {@return the chosen answer} */
    public String getOption() { return option; }
    @Override public boolean isCancelled() { return cancelled; }
    @Override public void setCancelled(boolean cancelled) { this.cancelled = cancelled; }
    @Override public HandlerList getHandlers() { return HANDLERS; }
    /** {@return the handlers of this event} */
    public static HandlerList getHandlerList() { return HANDLERS; }
}

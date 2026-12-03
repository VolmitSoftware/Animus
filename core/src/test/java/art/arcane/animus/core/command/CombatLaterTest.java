package art.arcane.animus.core.command;

import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import java.util.function.Consumer;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

/** A combat answer a region settles later reaches the actor who ran the command, as one settled at once does. */
class CombatLaterTest {
    private final List<String> told = new ArrayList<>();
    private final List<Runnable> owner = new ArrayList<>();
    private final CommandActor actor = new CommandActor() {
        @Override public boolean permitted(String node) { return true; }
        @Override public void tell(String message) { told.add(message); }
        @Override public Optional<UUID> player() { return Optional.empty(); }
        @Override public boolean reply(Runnable action) { owner.add(action); return true; }
    };

    @Test void anAnswerSettledOnAnotherThreadIsToldOnTheActorsOwner() {
        List<Consumer<String>> later = new ArrayList<>();
        WorldCommands.combat(actor, () -> { later.add(CombatControl.LATER.get()); return ""; });
        assertEquals(List.of(), told, "nothing to tell until the region answers");
        later.getFirst().accept("guard can fight");
        assertEquals(List.of(), told);
        owner.forEach(Runnable::run);
        assertEquals(List.of("guard can fight"), told);
    }

    @Test void anAnswerAtOnceIsToldAtOnceAndNothingIsBoundAfterTheCommand() {
        WorldCommands.combat(actor, () -> "guard can fight");
        assertEquals(List.of("guard can fight"), told);
        assertFalse(CombatControl.LATER.isBound());
    }
}

package art.arcane.animus.core.runtime;

import java.util.ArrayList;
import java.util.List;

/** Who is asked about a validated click on an NPC, in order. The first who takes the click is the last one asked. */
public final class ClickOrder {
    /** The route's pause never takes a click. {@code MODULES} are the wand, hiring, quests, the shop and the GUI, in that order. */
    public enum Taker { PAUSE, BEHAVIORS, MODULES, RIDE, SEAT }

    private ClickOrder() {}

    /** {@code own} is false when the NPC hands its clicks to another: riding and the seat stay with the NPC that was clicked. */
    public static List<Taker> of(boolean attack, boolean sneaking, boolean mainHand, boolean own) {
        List<Taker> takers = new ArrayList<>(5);
        if (!attack) takers.add(Taker.PAUSE);
        takers.add(Taker.BEHAVIORS);
        takers.add(Taker.MODULES);
        if (!attack && mainHand && own) {
            if (!sneaking) takers.add(Taker.RIDE);
            // A seat takes only its own click, after every behavior, shop, GUI, quest and ride had theirs.
            takers.add(Taker.SEAT);
        }
        return List.copyOf(takers);
    }
}

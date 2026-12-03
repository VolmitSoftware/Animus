package art.arcane.animus.bukkit.packet;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * The bodies one viewer was sent a scoreboard team for, by the name each team holds, oldest first. A client keeps a name
 * in one team only, the one it was sent last, so when that body leaves while another of the same name stays, the other's
 * team must take the name again. Callers hold the viewer session's lock.
 */
final class TeamMembers<B> {
    private final Map<String, List<B>> members = new HashMap<>();

    /** {@code body}'s team, holding {@code member}, went to the viewer. */
    void joined(String member, B body) { members.computeIfAbsent(member, (String name) -> new ArrayList<>(1)).add(body); }

    /** Whether {@code body}'s team went to the viewer and was not removed since. */
    boolean holds(String member, B body) {
        List<B> bodies = members.get(member);
        return bodies != null && bodies.contains(body);
    }

    /**
     * Forgets {@code body}, whose team is being removed. Returns the body whose team must be sent again so the viewer's
     * client puts {@code member} back in it, because {@code body} held the name last; null when none stays or another holds it.
     */
    B left(String member, B body) {
        List<B> bodies = members.get(member);
        if (bodies == null) return null;
        int index = bodies.indexOf(body);
        if (index < 0) return null;
        boolean holder = index == bodies.size() - 1;
        bodies.remove(index);
        if (bodies.isEmpty()) { members.remove(member); return null; }
        return holder ? bodies.getLast() : null;
    }
}

package art.arcane.animus.core.owner;

import static org.junit.jupiter.api.Assertions.assertEquals;

import art.arcane.volmlib.util.editor.service.EditorHost;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import java.util.function.Predicate;
import org.junit.jupiter.api.Test;

/** An owner's nodes: live while online, remembered for a while after, and looked up in the background when never seen or getting old. */
class SeenOwnerPermissionsTest {
    private final UUID alex = UUID.randomUUID();
    private boolean online = true;
    private final List<Runnable> lane = new ArrayList<>();
    private int lookups;
    private long now;
    private EditorHost.Admin items = EditorHost.Admin.ADMIN;
    private final SeenOwnerPermissions permissions = new SeenOwnerPermissions(
            (UUID player) -> online ? Optional.of((Predicate<String>) Set.of("animus.owned.commands")::contains) : Optional.empty(),
            (UUID player, String node) -> { lookups++; return node.equals("animus.owned.items") ? items : EditorHost.Admin.UNKNOWN; }, lane::add, () -> now);

    @Test void anOnlineAnswerIsLiveAndRememberedAfterTheyLeave() {
        assertEquals(OwnerPermissions.Answer.YES, permissions.cached(alex, "animus.owned.commands"));
        online = false;
        assertEquals(OwnerPermissions.Answer.YES, permissions.cached(alex, "animus.owned.commands"), "the last answer seen");
        assertEquals(0, lookups);
    }

    @Test void aNeverSeenOfflineOwnerIsRefusedUntilOneLookupAnswers() {
        online = false;
        assertEquals(OwnerPermissions.Answer.UNKNOWN, permissions.cached(alex, "animus.owned.items"));
        assertEquals(OwnerPermissions.Answer.UNKNOWN, permissions.cached(alex, "animus.owned.items"));
        assertEquals(1, lane.size(), "one lookup for one node");
        lane.removeFirst().run();
        assertEquals(OwnerPermissions.Answer.YES, permissions.cached(alex, "animus.owned.items"));
        assertEquals(OwnerPermissions.Answer.UNKNOWN, permissions.has(alex, "animus.owned.players"), "no permission plugin could answer");
    }

    @Test void anOfflineAnswerIsLookedUpAgainBeforeItExpires() {
        online = false;
        permissions.cached(alex, "animus.owned.items");
        lane.removeFirst().run();
        items = EditorHost.Admin.NOT_ADMIN;
        now = SeenOwnerPermissions.EXPIRES.toNanos() / 2;
        assertEquals(OwnerPermissions.Answer.YES, permissions.cached(alex, "animus.owned.items"), "the answer stands while it is looked up again");
        assertEquals(1, lane.size());
        lane.removeFirst().run();
        assertEquals(OwnerPermissions.Answer.NO, permissions.cached(alex, "animus.owned.items"), "the node was taken away while they were offline");
    }

    @Test void anOfflineAnswerNotUsedInTimeExpires() {
        online = false;
        permissions.cached(alex, "animus.owned.items");
        lane.removeFirst().run();
        now = SeenOwnerPermissions.EXPIRES.toNanos();
        assertEquals(OwnerPermissions.Answer.UNKNOWN, permissions.cached(alex, "animus.owned.items"));
        assertEquals(1, lane.size(), "and is looked up again");
    }
}

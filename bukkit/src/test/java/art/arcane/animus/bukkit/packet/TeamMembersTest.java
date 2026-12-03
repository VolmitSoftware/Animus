package art.arcane.animus.bukkit.packet;

import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

/** A client keeps a name in the team it was sent last; the bodies that share a name for one viewer are counted. */
class TeamMembersTest {
    @Test void theLastGuardLeavingHandsTheNameBackToTheGuardThatStays() {
        TeamMembers<String> teams = new TeamMembers<>();
        teams.joined("Guard", "north");
        teams.joined("Guard", "south");
        assertEquals("north", teams.left("Guard", "south"), "south's team held the name, so north's team must take it again");
        assertTrue(teams.holds("Guard", "north"));
        assertNull(teams.left("Guard", "north"), "nobody else is named Guard");
        assertFalse(teams.holds("Guard", "north"));
    }

    @Test void anOlderGuardLeavingTakesNothingFromTheNewer() {
        TeamMembers<String> teams = new TeamMembers<>();
        teams.joined("Guard", "north");
        teams.joined("Guard", "south");
        assertNull(teams.left("Guard", "north"), "south's team still holds the name on the client");
        assertTrue(teams.holds("Guard", "south"));
    }

    @Test void aBodyWhoseTeamWasNeverSentIsNotHeld() {
        TeamMembers<String> teams = new TeamMembers<>();
        teams.joined("Guard", "north");
        assertFalse(teams.holds("Guard", "south"));
        assertNull(teams.left("Guard", "south"));
        assertFalse(teams.holds("Baker", "north"), "names are counted apart");
        assertTrue(teams.holds("Guard", "north"));
    }
}

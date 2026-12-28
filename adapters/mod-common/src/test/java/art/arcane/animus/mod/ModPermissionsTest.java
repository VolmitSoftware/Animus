package art.arcane.animus.mod;

import java.util.Optional;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

class ModPermissionsTest {
    @Test void nodesBecomeNamespacedPermissionAtoms() {
        assertEquals(Optional.of("animus:admin"), ModPermissions.atom("animus.admin"));
        assertEquals(Optional.of("animus:ride.town"), ModPermissions.atom("animus.ride.town"));
        assertEquals(Optional.of("myserver:ride"), ModPermissions.atom("myserver.ride"));
    }

    @Test void nodesWithoutANamespaceOrWithInvalidCharactersHaveNoAtom() {
        assertEquals(Optional.empty(), ModPermissions.atom("admin"));
        assertEquals(Optional.empty(), ModPermissions.atom("Animus.Admin"));
        assertEquals(Optional.empty(), ModPermissions.atom("animus."));
        assertEquals(Optional.empty(), ModPermissions.atom(".admin"));
        assertEquals(Optional.empty(), ModPermissions.atom("animus.ride town"));
    }

    @Test void theEditorsCommandsNodeTakesTheHighestOperatorLevel() {
        assertEquals(4, ModPermissions.level("animus.editor.commands"));
        assertEquals(2, ModPermissions.level("animus.editor.pair"));
        assertEquals(2, ModPermissions.level("animus.admin"));
        assertEquals("operator level 4", ModPermissions.grantedBy("animus.editor.commands"));
    }

    @Test void onlyTheStatusAndBuildDonationNodesAreOpenToEveryone() {
        assertTrue(ModPermissions.everyone("animus.status"));
        assertTrue(ModPermissions.everyone("animus.build.donate"));
        assertTrue(ModPermissions.everyone("animus.seat"));
        assertFalse(ModPermissions.everyone("animus.admin"));
        assertFalse(ModPermissions.everyone("animus.ride"));
    }
}

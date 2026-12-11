package art.arcane.animus.mod;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.Optional;
import net.minecraft.core.registries.BuiltInRegistries;
import net.minecraft.resources.Identifier;
import net.minecraft.world.entity.EntityType;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;

/** An ice ball (26.4 and later) is known by its entity type id, so targets without the type build and run from the same file. */
class ModShotsTest {
    @BeforeAll static void bootstrap() { VanillaBootstrap.require(); }

    @Test void anIceBallIsKnownByItsEntityTypeWhereThisVersionHasOne() {
        assertFalse(ModShots.iceBall(BuiltInRegistries.ENTITY_TYPE.getValue(Identifier.withDefaultNamespace("snowball"))));
        Optional<EntityType<?>> iceBall = BuiltInRegistries.ENTITY_TYPE.getOptional(Identifier.withDefaultNamespace("ice_ball"));
        iceBall.ifPresent((EntityType<?> type) -> assertTrue(ModShots.iceBall(type)));
    }
}

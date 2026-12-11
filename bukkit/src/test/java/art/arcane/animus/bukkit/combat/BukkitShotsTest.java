package art.arcane.animus.bukkit.combat;

import art.arcane.animus.core.combat.ProjectileFlight;
import art.arcane.animus.core.combat.RealShot;
import art.arcane.animus.core.combat.TargetKind;
import art.arcane.animus.core.combat.TargetRef;
import java.lang.reflect.Method;
import java.lang.reflect.Proxy;
import java.util.Optional;
import java.util.Random;
import java.util.UUID;
import org.bukkit.Location;
import org.bukkit.World;
import org.bukkit.entity.Projectile;
import org.bukkit.util.Vector;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;

/** The 26.4 ice ball, known by its entity type id since the older APIs the plugin compiles against have no class for it. */
class BukkitShotsTest {
    @Test void anIceBallCountsAsItsOwnKind() {
        assertEquals(Optional.of(RealShot.Kind.ICE_BALL), BukkitShots.kind(projectile(new Vector(0, 0, 1.5)), "minecraft:ice_ball"));
    }

    @Test void anotherUnknownProjectilePassesThrough() {
        assertEquals(Optional.empty(), BukkitShots.kind(projectile(new Vector(0, 0, 1.5)), "minecraft:wind_charge"));
    }

    @Test void anIceBallHurtsByItsSpeed() {
        Projectile ball = projectile(new Vector(0, 0, 1.6));
        RealShot shot = BukkitShots.shot(ball, RealShot.Kind.ICE_BALL, new TargetRef(TargetKind.MOB, UUID.randomUUID()), new ProjectileFlight(0), new Random(1));
        assertEquals(RealShot.iceBallDamage(1.6), shot.damage(), 1e-9);
        assertEquals(3, shot.damage(), 1e-9, "a frostbite's throw at 1.6 blocks a tick");
    }

    private static Projectile projectile(Vector velocity) {
        UUID worldId = UUID.randomUUID();
        World world = (World) Proxy.newProxyInstance(World.class.getClassLoader(), new Class<?>[] {World.class}, (Object self, Method method, Object[] args) -> switch (method.getName()) {
            case "getUID" -> worldId;
            case "equals" -> self == args[0];
            case "hashCode" -> System.identityHashCode(self);
            default -> null;
        });
        return (Projectile) Proxy.newProxyInstance(Projectile.class.getClassLoader(), new Class<?>[] {Projectile.class}, (Object self, Method method, Object[] args) -> switch (method.getName()) {
            case "getLocation" -> new Location(world, 0, 64, 0);
            case "getVelocity" -> velocity.clone();
            case "getFireTicks" -> 0;
            case "equals" -> self == args[0];
            case "hashCode" -> System.identityHashCode(self);
            default -> null;
        });
    }
}

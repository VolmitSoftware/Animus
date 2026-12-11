package art.arcane.animus.mod;

import org.junit.jupiter.api.Assumptions;

/**
 * Vanilla's bootstrap for tests that need items, menus or registries. NeoForge's patched classes bootstrap only inside FML,
 * and a failed bootstrap marks itself done, so the first failure is kept and every later caller is skipped with it.
 */
final class VanillaBootstrap {
    private static Throwable failure;
    private static boolean attempted;

    private VanillaBootstrap() {}

    static synchronized void require() {
        if (!attempted) {
            attempted = true;
            try {
                net.minecraft.SharedConstants.tryDetectVersion();
                net.minecraft.server.Bootstrap.bootStrap();
            } catch (LinkageError outsideLoader) {
                failure = outsideLoader.getCause() == null ? outsideLoader : outsideLoader.getCause();
            }
        }
        Assumptions.assumeTrue(failure == null, () -> "vanilla cannot bootstrap outside this loader: " + failure);
    }
}

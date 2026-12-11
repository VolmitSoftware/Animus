package art.arcane.animus.bukkit;

import art.arcane.animus.bukkit.combat.NativeMobController;
import art.arcane.animus.bukkit.packet.NativePacketAdapter;
import art.arcane.animus.core.BuildIdentity;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.stream.Stream;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.MethodSource;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

/** Every Bukkit support gate reads the build's Minecraft targets; none keeps its own list of versions. */
class SupportedVersionsTest {
    private static final Pattern VERSION_LITERAL = Pattern.compile("\"\\d+\\.\\d+(?:\\.\\d+)?\"");

    static List<String> supported() { return BuildIdentity.MINECRAFT_VERSIONS; }

    @Test
    void noBukkitSourceNamesAnExactMinecraftVersion() throws IOException {
        List<String> found = new ArrayList<>();
        try (Stream<Path> sources = Files.walk(Path.of("src/main/java"))) {
            for (Path source : sources.filter((Path path) -> path.toString().endsWith(".java")).toList()) {
                List<String> lines = Files.readAllLines(source);
                for (int line = 0; line < lines.size(); line++) {
                    Matcher literal = VERSION_LITERAL.matcher(lines.get(line));
                    while (literal.find()) found.add(source.getFileName() + ":" + (line + 1) + " " + literal.group());
                }
            }
        }
        assertEquals(List.of(), found);
    }

    @ParameterizedTest
    @MethodSource("supported")
    void mobControlPassesTheGateForEveryTarget(String version) {
        // Past the gate it looks for the server's own classes, which a unit test has none of.
        assertThrows(ClassNotFoundException.class, () -> new NativeMobController(null, version, (org.bukkit.World world, int x, int z) -> true));
    }

    @Test
    void mobControlRefusesAnotherVersion() {
        assertThrows(IllegalArgumentException.class, () -> new NativeMobController(null, "1.21.1", (org.bukkit.World world, int x, int z) -> true));
    }

    @ParameterizedTest
    @MethodSource("supported")
    void bodyPacketsPassTheGateForEveryTarget(String version) {
        assertThrows(NullPointerException.class, () -> NativePacketAdapter.bind(null, version));
    }

    @Test
    void bodyPacketsRefuseAnotherVersion() {
        assertThrows(IllegalArgumentException.class, () -> NativePacketAdapter.bind(null, "1.21.1"));
    }
}

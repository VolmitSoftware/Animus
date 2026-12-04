package art.arcane.animus.core.behavior.catalog;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import static org.junit.jupiter.api.Assertions.assertEquals;

class BehaviorSourceReaderTest {
    private static final BehaviorCatalog.Limits LIMITS = new BehaviorCatalog.Limits(16, 64, 8, 262144, 1024 * 1024, 8192);

    /** Windows has no directory handles, so the reader goes by path there; both ways must read the same tree. */
    @Test void aScanByPathReadsWhatAScanByHandleReads(@TempDir Path folder) throws IOException {
        Path root = Files.createDirectory(folder.resolve("data"));
        Files.createDirectories(root.resolve("behaviors/town"));
        Files.writeString(root.resolve("behaviors/town/greet.json"), "{}");
        Files.writeString(root.resolve("behaviors/notes.txt"), "kept out");
        Files.createDirectories(root.resolve("packs/market/behaviors"));
        Files.writeString(root.resolve("packs/market/pack.json"), "{\"id\":\"market\"}");
        Files.writeString(root.resolve("packs/market/behaviors/sell.json"), "{}");

        BehaviorSourceReader.Scan byHandle = new BehaviorSourceReader(root, LIMITS).scan(true);
        BehaviorSourceReader.Scan byPath = new BehaviorSourceReader(root, LIMITS, true).scan(true);

        assertEquals(2, byPath.sources().size(), byPath.sources().keySet().toString());
        assertEquals("{}", byPath.sources().get("behaviors/town/greet.json").text());
        assertEquals("{\"id\":\"market\"}", byPath.manifests().get("market").text());
        assertEquals(byHandle.sources(), byPath.sources());
        assertEquals(byHandle.manifests(), byPath.manifests());
        assertEquals(byHandle.manifest(), byPath.manifest());
        assertEquals(byHandle.entries(), byPath.entries());
    }
}

package art.arcane.animus.core.config;

import art.arcane.volmlib.util.editor.service.EditorServiceSettings;
import java.net.URI;
import java.net.URISyntaxException;
import java.util.Locale;

/**
 * The relay client's keys in the {@code [editor]} table of {@code config.toml}. The server connects out to {@code relayUrl}
 * (its {@code /agent} path) and the browser reaches it through the same relay's {@code /app} path. The relay operator can
 * read the traffic it forwards until relay end-to-end encryption ships. A hotload that changes any of these keys restarts
 * only the relay client.
 */
public record EditorRelaySettings(boolean enabled, String url, int reconnectMinSeconds, int reconnectMaxSeconds, int frameBytes,
                                  int concurrentRequests) {
    public static final String DEFAULT_URL = "wss://gloss-relay-437930007071.us-central1.run.app";
    /** The relay's own {@code MAX_FRAME_BYTES}: a larger frame makes it drop the whole server connection. */
    public static final int RELAY_FRAME_BYTES = 1024 * 1024;
    public static final EditorRelaySettings DEFAULT = new EditorRelaySettings(true, DEFAULT_URL, 1, 60, RELAY_FRAME_BYTES, 64);

    public EditorRelaySettings {
        url = url.strip();
        checkUrl(url);
        require("relayReconnectMinSeconds", reconnectMinSeconds, 1, 3600);
        require("relayReconnectMaxSeconds", reconnectMaxSeconds, reconnectMinSeconds, 3600);
        require("relayFrameBytes", frameBytes, 64 * 1024, 16 * 1024 * 1024);
        frameBytes = Math.min(frameBytes, RELAY_FRAME_BYTES);
        require("relayConcurrentRequests", concurrentRequests, 1, 1024);
    }

    /** {@code relayUrl} is {@code wss://host[:port][/path]}, or {@code ws://} on a loopback host for local testing. */
    private static void checkUrl(String url) {
        URI uri;
        try { uri = new URI(url); }
        catch (URISyntaxException invalid) { throw new IllegalArgumentException("relayUrl is not a URL", invalid); }
        String scheme = uri.getScheme() == null ? "" : uri.getScheme().toLowerCase(Locale.ROOT);
        String host = uri.getHost() == null ? "" : uri.getHost().toLowerCase(Locale.ROOT);
        if (host.isEmpty() || uri.getRawUserInfo() != null || uri.getRawQuery() != null || uri.getRawFragment() != null)
            throw new IllegalArgumentException("relayUrl must be wss://host[:port][/path] without user, query or fragment");
        if (!scheme.equals("wss") && !(scheme.equals("ws") && EditorServiceSettings.loopback(host)))
            throw new IllegalArgumentException("relayUrl must use wss:// (ws:// only on 127.0.0.1 or localhost)");
    }

    private static void require(String field, int value, int minimum, int maximum) {
        if (value < minimum || value > maximum) throw new IllegalArgumentException(field + " must be within " + minimum + ".." + maximum + ", not " + value);
    }
}

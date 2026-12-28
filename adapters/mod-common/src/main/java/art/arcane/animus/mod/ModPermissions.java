package art.arcane.animus.mod;

import art.arcane.animus.core.command.PermissionNodes;
import java.util.Optional;
import java.util.regex.Pattern;

/**
 * Permission nodes on mod servers. {@code animus.status}, {@code animus.build.donate}, {@code animus.quests.use} and {@code animus.seat} are open to everyone. Every other node is granted to
 * operators of its {@link #level}, or by a permission mod through the vanilla permission atom whose identifier is the node with its first
 * dot as the namespace separator: {@code animus.ride.town} is {@code animus:ride.town}.
 */
final class ModPermissions {
    public static final String STATUS = "animus.status";
    public static final String BUILD_DONATE = "animus.build.donate";
    public static final String QUESTS_USE = "animus.quests.use";
    public static final String SEAT = "animus.seat";
    private static final Pattern NAMESPACE = Pattern.compile("[a-z0-9_.-]+"), PATH = Pattern.compile("[a-z0-9_./-]+");

    private ModPermissions() {}

    public static boolean everyone(String node) { return STATUS.equals(node) || BUILD_DONATE.equals(node) || QUESTS_USE.equals(node) || SEAT.equals(node); }

    /** The operator level that grants a node: 4 for {@code animus.editor.commands}, which amounts to the console, else 2. */
    public static int level(String node) { return PermissionNodes.EDITOR_COMMANDS.equals(node) ? 4 : 2; }

    /** What grants a node, in the words of a refusal. */
    public static String grantedBy(String node) { return "operator level " + level(node); }

    /** The permission atom identifier for a node, or empty when the node cannot name one. */
    public static Optional<String> atom(String node) {
        if (node == null) return Optional.empty();
        int dot = node.indexOf('.');
        if (dot <= 0 || dot == node.length() - 1) return Optional.empty();
        String namespace = node.substring(0, dot), path = node.substring(dot + 1);
        if (!NAMESPACE.matcher(namespace).matches() || !PATH.matcher(path).matches()) return Optional.empty();
        return Optional.of(namespace + ":" + path);
    }
}

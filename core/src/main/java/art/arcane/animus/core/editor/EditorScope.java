package art.arcane.animus.core.editor;

/** Editor token scopes, in the order of schema/editor-v1.schema.json's scope enum. */
public enum EditorScope implements art.arcane.volmlib.util.editor.service.EditorScope {
    READ("read", "See documents"),
    VALIDATE("validate", "Check documents"),
    PREVIEW("preview", "Preview NPCs in game"),
    APPLY_NPCS("apply:npcs", "Change NPCs, routes, recordings and skins"),
    APPLY_BEHAVIORS("apply:behaviors", "Change behaviors and quests"),
    APPLY_GUI("apply:gui", "Change shops, GUIs and holograms"),
    APPLY_RIGS("apply:rigs", "Change rigs and animations"),
    /**
     * Changes to documents that run commands or other privileged capabilities, which amounts to console access. Never a
     * default; pairing it needs {@code animus.editor.commands}.
     */
    APPLY_COMMANDS("apply:commands", "Change documents that run console commands"),
    IMPORT("import", "Import saves of other plugins"),
    SPAWN("spawn", "Spawn and despawn NPCs"),
    TERRAIN("terrain", "See the terrain around NPCs");

    private final String wireName;
    private final String words;

    EditorScope(String wireName, String words) {
        this.wireName = wireName;
        this.words = words;
    }

    @Override public String wireName() { return wireName; }

    @Override public String words() { return words; }
}

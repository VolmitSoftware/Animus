package art.arcane.animus.core.presentation;

import art.arcane.animus.core.text.RichText;
import art.arcane.animus.core.npc.ArmorStandLook;
import art.arcane.animus.core.npc.BodyTraits;
import art.arcane.animus.core.npc.HologramStyle;
import art.arcane.animus.core.npc.NpcAppearance;
import art.arcane.animus.core.npc.NpcPose;
import java.util.ArrayList;
import java.util.List;
import java.util.Objects;
import java.util.Optional;
import java.util.UUID;

/**
 * What one body shows. Its text renders in text displays riding the body: one display for every line, or one per
 * row when the hologram sets a line height or margins. A sitting body rides a hidden seat. Every platform presents
 * the same look from the same definition.
 */
public record BodyLook(String profileName, List<TextRow> rows, TextStyle style, boolean hideProfileName, boolean aboveNativeNameplate,
                       NpcPose pose, Optional<ArmorStandLook> armorStand, BodyTraits traits, int motion) {
    public static final int SEAT_FLAGS = 0x10 | 0x08;
    /**
     * Shared-flag bits of {@link #motion}: a sneaking body of any type, which dims its name; a sprinting body; and one
     * gliding on elytra, which also shows the fall-flying pose.
     */
    public static final int SNEAKING = 0x02, SPRINTING = 0x08, GLIDING = 0x80;
    /** The shared-flag bit of a burning body, which every client draws in flames. */
    public static final int ON_FIRE = 0x01;
    /** A {@link #motion} bit outside the shared flags: the body holds its main-hand item in use, as a drawn bow. */
    public static final int USING_ITEM = 0x100;
    /** A {@link #motion} bit outside the shared flags: the body fights in melee, which mobs whose arms follow a fight show. */
    public static final int FIGHTING = 0x200;
    /** The living-entity flag of a trident's riptide spin, which a spinning body shows. */
    public static final int SPIN_ATTACK = 0x04;
    /** The mob flag of an aggressive mob, with which a skeleton draws its bow and a drowned raises its trident. */
    public static final byte AGGRESSIVE = 0x04;
    public static final byte BILLBOARD_CENTER = 3;
    public static final int LINE_WIDTH = 4096;
    /** Vanilla's text display background; a blank row, such as a silent speech bubble, draws none at all. */
    public static final int TEXT_BACKGROUND = 0x40000000;
    /** Vanilla's text display view range is a multiple of this many blocks. */
    public static final float VIEW_RANGE_BLOCKS = 64f;

    /** One text display: its text and its height above the lowest row, in blocks. */
    public record TextRow(String text, double offset) {
        public TextRow { Objects.requireNonNull(text); }
    }

    /** The display settings every row shares: billboard id, style flags (shadow 0x01, see-through 0x02), view range and interpolation ticks. */
    public record TextStyle(byte billboard, byte flags, float viewRange, int interpolationDelay, int interpolationDuration) {
        public static final TextStyle DEFAULT = new TextStyle(BILLBOARD_CENTER, (byte) 0, 1f, 0, 0);

        static TextStyle of(HologramStyle style) {
            byte billboard = switch (style.billboard()) { case "fixed" -> 0; case "vertical" -> 1; case "horizontal" -> 2; default -> BILLBOARD_CENTER; };
            byte flags = (byte) ((style.shadowed() ? 0x01 : 0) | (style.seeThrough() ? 0x02 : 0));
            float range = style.viewRange().isPresent() ? (float) (style.viewRange().getAsDouble() / VIEW_RANGE_BLOCKS) : 1f;
            return new TextStyle(billboard, flags, range, style.interpolationDelay(), style.interpolationDuration());
        }
    }

    public BodyLook {
        rows = List.copyOf(rows);
        Objects.requireNonNull(style); Objects.requireNonNull(pose); Objects.requireNonNull(armorStand); Objects.requireNonNull(traits);
        if ((motion & ~(ON_FIRE | SNEAKING | SPRINTING | GLIDING | USING_ITEM | FIGHTING)) != 0) throw new IllegalArgumentException("motion holds only the burning, sneaking, sprinting, gliding, using-item and fighting bits");
    }

    /** This look in another pose and motion, as a recording playback shows it. */
    public BodyLook moving(NpcPose nextPose, int nextMotion) {
        return new BodyLook(profileName, rows, style, hideProfileName, aboveNativeNameplate, nextPose, armorStand, traits, nextMotion);
    }

    /** This look glowing, as a selected NPC shows to the player who selected it. */
    public BodyLook glowing() {
        BodyTraits glow = new BodyTraits(true, traits.teamColor(), traits.baby(), traits.usingItem(), traits.listed(), traits.gravity(), traits.attributes(), traits.variant());
        return new BodyLook(profileName, rows, style, hideProfileName, aboveNativeNameplate, pose, armorStand, glow, motion);
    }

    /** The shared flags this look sends: its pose, invisibility, glow, motion and burning. */
    public byte sharedFlags(boolean invisible) { return (byte) (sharedFlags(pose, invisible, traits.glowing()) | (motion & (ON_FIRE | SNEAKING | SPRINTING | GLIDING))); }

    /** Whether the body holds its main-hand item in use: the definition's {@code usingItem}, or a bow drawn in a fight. */
    public boolean usingItem() { return traits.usingItem() || (motion & USING_ITEM) != 0; }
    /** Whether the body fights in melee now. */
    public boolean fighting() { return (motion & FIGHTING) != 0; }

    /** The living-entity flags this look sends: the raised item and the riptide spin a spinning body shows. */
    public byte livingFlags() { return (byte) (livingFlags(usingItem()) | (pose == NpcPose.SPINNING ? SPIN_ATTACK : 0)); }

    /** The vanilla {@code Pose} constant this look shows; gliding shows {@code FALL_FLYING}. */
    public String nativePose() { return (motion & GLIDING) != 0 ? "FALL_FLYING" : nativePose(pose); }

    /** Every row's text, top row first, one row per line. */
    public Optional<String> text() {
        if (rows.isEmpty()) return Optional.empty();
        List<String> lines = new ArrayList<>();
        for (TextRow row : rows) lines.add(row.text());
        return Optional.of(String.join("\n", lines));
    }
    /**
     * The vanilla pose a look change in place sends: a seated player rides its seat standing, and a sitting camel, whose
     * sitting comes from its body settings rather than the look, stays seated.
     */
    public String lookPose(String typeKey) {
        if (pose == NpcPose.SITTING) return "STANDING";
        String shown = nativePose();
        return shown.equals("STANDING") && typeKey.equals("minecraft:camel") && traits.variant().flag("sitting") ? "SITTING" : shown;
    }
    public int extraIds() { return rows.size() + (seated() ? 1 : 0); }
    public boolean seated() { return pose == NpcPose.SITTING; }
    /**
     * Whether the body needs its own scoreboard team: to hide its profile name, to colour its name and glow, or to keep its
     * profile name showing under text rows. The client draws no name tag on a living entity that carries passengers
     * unless its team sets the tag's visibility, and the rows ride the body.
     */
    public boolean team() { return hideProfileName || aboveNativeNameplate || traits.glowing() || traits.teamColor().isPresent(); }

    public static BodyLook of(UUID uuid, String typeKey, String name, NpcAppearance appearance) {
        boolean player = typeKey.equals(BodyRules.PLAYER);
        boolean nativeName = player && appearance.nameplateVisible() && fitsProfile(name) && !RichText.formatted(name);
        HologramStyle hologram = appearance.hologramStyle();
        // Lines in one display carry their style on to the rows below, as the client draws legacy codes; rows of their
        // own displays start unstyled. The name is its own field, so it starts unstyled either way.
        List<String> lines = new ArrayList<>();
        for (String line : appearance.hologram()) lines.add(RichText.colorize(line));
        boolean nameRow = appearance.nameplateVisible() && !nativeName;
        if (nameRow) {
            String coloured = RichText.colorize(appearance.traits().colorCode().map((Character code) -> "&" + code + name).orElse(name));
            boolean styledAbove = lines.stream().anyMatch((String line) -> line.indexOf(RichText.SECTION) >= 0);
            lines.add(styledAbove && !hologram.separateRows() ? "§r" + coloured : coloured);
        }
        List<TextRow> rows = new ArrayList<>();
        if (lines.isEmpty()) { /* nothing to show */ }
        else if (!hologram.separateRows()) rows.add(new TextRow(String.join("\n", lines), 0));
        else rows.addAll(stacked(lines, hologram, nameRow));
        // A speech bubble is the first line of the top row, or a row of its own kept blank while silent, so the body keeps its rows.
        if (appearance.bubble().isPresent()) {
            String said = appearance.bubble().get().isEmpty() ? "" : RichText.colorize(appearance.bubble().get());
            if (rows.isEmpty()) rows.add(new TextRow(said, 0));
            else if (!said.isEmpty()) {
                TextRow top = rows.getFirst();
                rows.set(0, new TextRow(said + "\n" + (said.indexOf(RichText.SECTION) >= 0 ? "§r" : "") + top.text(), top.offset()));
            }
        }
        // A name the profile does not show is the NPC's own, so no player or other NPC shares its team entry.
        String profile = nativeName ? name : uuid.toString().replace("-", "").substring(0, 16);
        return new BodyLook(profile, rows, TextStyle.of(hologram), player && !nativeName, nativeName && !rows.isEmpty(), appearance.pose(),
                appearance.armorStand(), appearance.traits(), 0);
    }

    /**
     * Rows stacked from the bottom as Citizens stacks hologram lines: each line sits its bottom margin plus the line height
     * above the one below and adds its top margin; without a name row the lowest line sits where the name would.
     */
    private static List<TextRow> stacked(List<String> lines, HologramStyle hologram, boolean nameRow) {
        double height = hologram.lineHeight().orElse(HologramStyle.DEFAULT_LINE_HEIGHT);
        int hologramLines = hologram.margins().size();
        TextRow[] rows = new TextRow[lines.size()];
        double base = nameRow ? 0 : -height;
        if (nameRow) rows[lines.size() - 1] = new TextRow(lines.get(lines.size() - 1), 0);
        for (int index = hologramLines - 1; index >= 0; index--) {
            HologramStyle.Margin margin = hologram.margins().get(index);
            base += margin.bottom() + height;
            rows[index] = new TextRow(lines.get(index), base);
            base += margin.top();
        }
        return List.of(rows);
    }

    /** A plain body: the profile name is its nameplate and nothing else is presented. */
    public static BodyLook named(String profileName) {
        return new BodyLook(profileName, List.of(), TextStyle.DEFAULT, false, false, NpcPose.STANDING, Optional.empty(), BodyTraits.DEFAULT, 0);
    }

    private static boolean fitsProfile(String name) {
        try { BodyRules.validateProfileName(name); return true; }
        catch (IllegalArgumentException tooLong) { return false; }
    }

    /** The background colour of a text row showing {@code text}. */
    public static int background(String text) { return text.isEmpty() ? 0 : TEXT_BACKGROUND; }

    public static byte sharedFlags(NpcPose pose, boolean invisible) { return sharedFlags(pose, invisible, false); }

    public static byte sharedFlags(NpcPose pose, boolean invisible, boolean glowing) {
        // Crawling and bellyflop share the swimming pose; only swimming sets the swimming flag, as a crawling player does not.
        int flags = switch (pose) { case SNEAKING -> 0x02; case SWIMMING -> 0x10; default -> 0; };
        return (byte) (flags | (invisible ? 0x20 : 0) | (glowing ? 0x40 : 0));
    }

    /** The living-entity flags of a body that raises its main-hand item, as a player drawing a bow or blocking does. */
    public static byte livingFlags(boolean usingItem) { return (byte) (usingItem ? 0x01 : 0); }

    /** The vanilla {@code Pose} constant name for this pose. */
    public static String nativePose(NpcPose pose) {
        return switch (pose) {
            case SNEAKING -> "CROUCHING"; case SLEEPING -> "SLEEPING"; case SWIMMING, CRAWLING, BELLYFLOP -> "SWIMMING"; case SPINNING -> "SPIN_ATTACK";
            case STANDING, SITTING -> "STANDING";
        };
    }

    public static byte armorStandFlags(ArmorStandLook look) {
        return (byte) ((look.small() ? 0x01 : 0) | (look.arms() ? 0x04 : 0) | (look.basePlate() ? 0 : 0x08) | (look.marker() ? 0x10 : 0));
    }

    /**
     * Height above the passenger point at which the lowest text row's bottom sits; the client scales the body and its
     * passenger point by {@code scale}. A llama holds its head above its hitbox, so its text sits higher by {@link #NECK}.
     */
    public static double lift(String type, double bodyHeight, double seatY, boolean aboveNativeNameplate, double scale) {
        double neck = type.equals("minecraft:llama") || type.equals("minecraft:trader_llama") ? NECK : 0;
        return scale * (bodyHeight - seatY + neck) + (aboveNativeNameplate ? 0.55 : 0.3);
    }

    private static final double NECK = 0.45;
}

package art.arcane.animus.core.presentation;

import art.arcane.animus.core.npc.ArmorStandLook;
import art.arcane.animus.core.npc.BodyTraits;
import art.arcane.animus.core.npc.BodyVariant;
import art.arcane.animus.core.npc.NpcAttributes;
import art.arcane.animus.core.npc.HologramStyle;
import art.arcane.animus.core.npc.NpcAppearance;
import art.arcane.animus.core.npc.NpcPose;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.OptionalDouble;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

class BodyLookTest {
    static final UUID ID = UUID.fromString("0a1b2c3d-0000-4000-8000-00000000abcd");
    static NpcAppearance appearance(List<String> lines, boolean nameplate, NpcPose pose) {
        return new NpcAppearance(Map.of(), lines, nameplate, pose, Optional.empty());
    }

    @Test void shortPlainPlayerNamesKeepTheNativeNameplate() {
        BodyLook look = BodyLook.of(ID, "minecraft:player", "Town Guard", NpcAppearance.PLAIN);
        assertEquals("Town Guard", look.profileName());
        assertEquals(Optional.empty(), look.text());
        assertFalse(look.hideProfileName());
        assertEquals(0, look.extraIds());
    }

    @Test void longOrFormattedPlayerNamesMoveToATextDisplayAndHideTheProfileName() {
        BodyLook look = BodyLook.of(ID, "minecraft:player", "Captain of the Northern Watch", NpcAppearance.PLAIN);
        assertEquals("0a1b2c3d00004000", look.profileName());
        assertDoesNotThrow(() -> BodyRules.validateProfileName(look.profileName()));
        assertEquals(Optional.of("Captain of the Northern Watch"), look.text());
        assertTrue(look.hideProfileName());
        assertEquals(1, look.extraIds());
        BodyLook colored = BodyLook.of(ID, "minecraft:player", "&6Guard", NpcAppearance.PLAIN);
        assertEquals(Optional.of("§6Guard"), colored.text());
        assertTrue(colored.hideProfileName());
        assertEquals("0a1b2c3d00004000", colored.profileName(), "a hidden profile name is the NPC's own");
        assertEquals("Tom & Jerry", BodyLook.of(ID, "minecraft:player", "Tom & Jerry", NpcAppearance.PLAIN).profileName());
    }

    @Test void hologramLinesStackAboveTheNameWithFormattingCodes() {
        BodyLook native_ = BodyLook.of(ID, "minecraft:player", "Guard", appearance(List.of("&aQuest", "Talk to me"), true, NpcPose.STANDING));
        assertEquals("Guard", native_.profileName());
        assertEquals(Optional.of("§aQuest\nTalk to me"), native_.text(), "lines in one display carry their style on, as the client draws it");
        assertFalse(native_.hideProfileName());
        assertTrue(native_.aboveNativeNameplate());
        BodyLook shown = BodyLook.of(ID, "minecraft:horse", "Old Bess", appearance(List.of("For hire"), true, NpcPose.STANDING));
        assertEquals(Optional.of("For hire\nOld Bess"), shown.text());
        assertFalse(shown.aboveNativeNameplate());
    }

    @Test void aSpeechBubbleChangesTheTopRowsTextAndNeverTheRowCount() {
        NpcAppearance plain = NpcAppearance.PLAIN.withBubble("");
        BodyLook quiet = BodyLook.of(ID, "minecraft:player", "Guard", plain);
        assertEquals(List.of(new BodyLook.TextRow("", 0)), quiet.rows(), "a player with a native name keeps an empty row for its bubble");
        assertTrue(quiet.aboveNativeNameplate(), "the bubble row sits above the native nameplate");
        BodyLook speaking = BodyLook.of(ID, "minecraft:player", "Guard", NpcAppearance.PLAIN.withBubble("&eHello"));
        assertEquals(List.of(new BodyLook.TextRow("§eHello", 0)), speaking.rows());

        BodyLook named = BodyLook.of(ID, "minecraft:villager", "Baker", appearance(List.of("Bread"), true, NpcPose.STANDING).withBubble(""));
        BodyLook talking = BodyLook.of(ID, "minecraft:villager", "Baker", appearance(List.of("Bread"), true, NpcPose.STANDING).withBubble("&eFresh!"));
        assertEquals(named.rows().size(), talking.rows().size());
        assertEquals(Optional.of("Bread\nBaker"), named.text());
        assertEquals(Optional.of("§eFresh!\n§rBread\nBaker"), talking.text());

        HologramStyle separate = new HologramStyle("center", false, false, OptionalDouble.empty(), OptionalDouble.of(0.3), 0, 0, List.of(HologramStyle.Margin.NONE));
        NpcAppearance rows = new NpcAppearance(Map.of(), List.of("Bread"), true, NpcPose.STANDING, Optional.empty(), separate, BodyTraits.DEFAULT);
        BodyLook stacked = BodyLook.of(ID, "minecraft:villager", "Baker", rows.withBubble(""));
        BodyLook stackedTalking = BodyLook.of(ID, "minecraft:villager", "Baker", rows.withBubble("Fresh!"));
        assertEquals(stacked.rows().size(), stackedTalking.rows().size());
        assertEquals("Fresh!\nBread", stackedTalking.rows().getFirst().text());
        assertEquals(stacked.rows().getFirst().offset(), stackedTalking.rows().getFirst().offset());

        assertEquals(Optional.empty(), BodyLook.of(ID, "minecraft:player", "Guard", NpcAppearance.PLAIN).text(), "no row without a bubble reserved");
    }

    @Test void hiddenNameplatesShowOnlyHologramLines() {
        BodyLook player = BodyLook.of(ID, "minecraft:player", "Guard", appearance(List.of(), false, NpcPose.STANDING));
        assertTrue(player.hideProfileName());
        assertEquals("0a1b2c3d00004000", player.profileName(), "another Guard or a player named Guard shares no team entry with it");
        assertEquals(Optional.empty(), player.text());
        assertEquals(0, player.extraIds());
        BodyLook horse = BodyLook.of(ID, "minecraft:horse", "Old Bess", appearance(List.of("Sale"), false, NpcPose.STANDING));
        assertEquals(Optional.of("Sale"), horse.text());
        assertEquals(Optional.empty(), BodyLook.of(ID, "minecraft:horse", "Old Bess", appearance(List.of(), false, NpcPose.STANDING)).text());
    }

    @Test void nonPlayerNamesRenderAsTextDisplays() {
        BodyLook look = BodyLook.of(ID, "minecraft:armor_stand", "Statue of the Founder", NpcAppearance.PLAIN);
        assertEquals(Optional.of("Statue of the Founder"), look.text());
        assertFalse(look.hideProfileName());
        assertEquals(1, look.extraIds());
    }

    @Test void sittingReservesASeat() {
        BodyLook look = BodyLook.of(ID, "minecraft:player", "Guard", appearance(List.of(), true, NpcPose.SITTING));
        assertTrue(look.seated());
        assertEquals(1, look.extraIds());
        assertEquals(2, BodyLook.of(ID, "minecraft:player", "Captain of the Northern Watch", appearance(List.of(), true, NpcPose.SITTING)).extraIds());
    }

    @Test void poseFlagsMatchNativeBits() {
        assertEquals(0, BodyLook.sharedFlags(NpcPose.STANDING, false));
        assertEquals(0x02, BodyLook.sharedFlags(NpcPose.SNEAKING, false));
        assertEquals(0x10, BodyLook.sharedFlags(NpcPose.SWIMMING, false));
        assertEquals(0x20, BodyLook.sharedFlags(NpcPose.STANDING, true));
        assertEquals(0, BodyLook.sharedFlags(NpcPose.SLEEPING, false));
        assertEquals("STANDING", BodyLook.nativePose(NpcPose.STANDING));
        assertEquals("CROUCHING", BodyLook.nativePose(NpcPose.SNEAKING));
        assertEquals("SLEEPING", BodyLook.nativePose(NpcPose.SLEEPING));
        assertEquals("SWIMMING", BodyLook.nativePose(NpcPose.SWIMMING));
        assertEquals("STANDING", BodyLook.nativePose(NpcPose.SITTING));
    }

    @Test void gsitPosesUseTheVanillaPosesGSitSends() {
        assertEquals("SWIMMING", BodyLook.nativePose(NpcPose.CRAWLING));
        assertEquals("SWIMMING", BodyLook.nativePose(NpcPose.BELLYFLOP));
        assertEquals("SPIN_ATTACK", BodyLook.nativePose(NpcPose.SPINNING));
        assertEquals(0, BodyLook.sharedFlags(NpcPose.CRAWLING, false), "a crawling player has no swimming flag");
        assertEquals(0, BodyLook.sharedFlags(NpcPose.BELLYFLOP, false));
        assertEquals(BodyLook.SPIN_ATTACK, BodyLook.of(ID, "minecraft:player", "Spinner", appearance(List.of(), true, NpcPose.SPINNING)).livingFlags());
        assertEquals(0, BodyLook.of(ID, "minecraft:player", "Crawler", appearance(List.of(), true, NpcPose.CRAWLING)).livingFlags());
        assertEquals("SPIN_ATTACK", BodyLook.of(ID, "minecraft:player", "Spinner", appearance(List.of(), true, NpcPose.SPINNING)).lookPose("minecraft:player"));
    }

    @Test void aSittingCamelStaysSeatedWhenItsLookIsSentAgain() {
        BodyTraits sitting = new BodyTraits(false, Optional.empty(), false, false, false, false, NpcAttributes.NONE, new BodyVariant("camel", Map.of(), java.util.Set.of("sitting")));
        NpcAppearance camel = new NpcAppearance(Map.of(), List.of(), true, NpcPose.STANDING, Optional.empty(), HologramStyle.DEFAULT, sitting);
        BodyLook look = BodyLook.of(ID, "minecraft:camel", "Dune", camel);
        assertEquals("SITTING", look.lookPose("minecraft:camel"), "a glow or a playback look must not stand the camel up");
        assertEquals("STANDING", BodyLook.of(ID, "minecraft:camel", "Dune", NpcAppearance.PLAIN).lookPose("minecraft:camel"));
        assertEquals("CROUCHING", BodyLook.of(ID, "minecraft:player", "Guard", appearance(List.of(), true, NpcPose.SNEAKING)).lookPose("minecraft:player"));
        assertEquals("STANDING", BodyLook.of(ID, "minecraft:player", "Guard", appearance(List.of(), true, NpcPose.SITTING)).lookPose("minecraft:player"), "a seated player rides its seat standing");
    }

    @Test void armorStandFlagsMatchClientBits() {
        assertEquals(0x01 | 0x04 | 0x08, BodyLook.armorStandFlags(new ArmorStandLook(true, true, false, false, false, Map.of())));
        assertEquals(0x08 | 0x10, BodyLook.armorStandFlags(new ArmorStandLook(false, false, false, false, true, Map.of())));
        assertEquals(0, BodyLook.armorStandFlags(new ArmorStandLook(false, false, true, true, false, Map.of())));
        assertEquals(0x10 | 0x08, BodyLook.SEAT_FLAGS);
    }

    @Test void hologramLinesAcceptHexAndTagsAndTheNameStartsUnstyled() {
        BodyLook look = BodyLook.of(ID, "minecraft:horse", "&#ffaa00Old Bess", appearance(List.of("<green>Ride me", "plain"), true, NpcPose.STANDING));
        assertEquals(Optional.of("§aRide me\nplain\n§r§x§f§f§a§a§0§0Old Bess"), look.text());
        assertEquals(Optional.of("§l§cShop\n§rGuard"), BodyLook.of(ID, "minecraft:horse", "Guard", appearance(List.of("&l&cShop"), true, NpcPose.STANDING)).text(),
                "the name is its own field, never tinted by the lines above it");
        HologramStyle separate = new HologramStyle("center", false, false, OptionalDouble.empty(), OptionalDouble.of(0.3), 0, 0,
                List.of(HologramStyle.Margin.NONE, HologramStyle.Margin.NONE));
        NpcAppearance rows = new NpcAppearance(Map.of(), List.of("&cRide me", "plain"), true, NpcPose.STANDING, Optional.empty(), separate, BodyTraits.DEFAULT);
        assertEquals(List.of("§cRide me", "plain", "Old Bess"), BodyLook.of(ID, "minecraft:horse", "Old Bess", rows).rows().stream().map(BodyLook.TextRow::text).toList(),
                "each row of its own display starts unstyled without a reset");
        assertTrue(BodyLook.of(ID, "minecraft:player", "<red>Guard", NpcAppearance.PLAIN).hideProfileName());
    }

    @Test void textSitsAboveTheHeadOrTheNativeNameplate() {
        assertEquals(0.3, BodyLook.lift("minecraft:player", 1.8, 1.8, false, 1), 1e-9);
        assertEquals(0.55, BodyLook.lift("minecraft:player", 1.8, 1.8, true, 1), 1e-9);
        assertEquals(0.9, BodyLook.lift("minecraft:horse", 1.6, 1.0, false, 1), 1e-9);
        assertEquals(2 * 0.6 + 0.3, BodyLook.lift("minecraft:horse", 1.6, 1.0, false, 2), 1e-9, "a scaled body lifts its text with its own height above the passenger point");
        assertEquals(BodyLook.lift("minecraft:horse", 1.87, 1.87, false, 1) + 0.45, BodyLook.lift("minecraft:llama", 1.87, 1.87, false, 1), 1e-9, "a llama's raised head would cover the name from the front");
        assertEquals(2 * 0.45 + 0.3, BodyLook.lift("minecraft:trader_llama", 1.87, 1.87, false, 2), 1e-9);
    }

    @Test void defaultStyleKeepsOneDisplayAndStyledHologramsStackRowsTheCitizensWay() {
        BodyLook plain = BodyLook.of(ID, "minecraft:horse", "Old Bess", appearance(List.of("Top", "Bottom"), true, NpcPose.STANDING));
        assertEquals(List.of(new BodyLook.TextRow("Top\nBottom\nOld Bess", 0)), plain.rows());
        assertEquals(new BodyLook.TextStyle(BodyLook.BILLBOARD_CENTER, (byte) 0, 1f, 0, 0), plain.style());
        HologramStyle style = new HologramStyle("vertical", true, true, OptionalDouble.of(32), OptionalDouble.of(0.4), 1, 4,
                List.of(new HologramStyle.Margin(0, 0), new HologramStyle.Margin(0.1, 0.2)));
        NpcAppearance styled = new NpcAppearance(Map.of(), List.of("Top", "Bottom"), true, NpcPose.STANDING, Optional.empty(), style, BodyTraits.DEFAULT);
        BodyLook rows = BodyLook.of(ID, "minecraft:horse", "Old Bess", styled);
        assertEquals(3, rows.rows().size());
        assertEquals(new BodyLook.TextRow("Old Bess", 0), rows.rows().get(2));
        assertEquals("Bottom", rows.rows().get(1).text());
        assertEquals(0.2 + 0.4, rows.rows().get(1).offset(), 1e-9);
        assertEquals(0.2 + 0.4 + 0.1 + 0.4, rows.rows().get(0).offset(), 1e-9);
        assertEquals(3, rows.extraIds());
        assertEquals(new BodyLook.TextStyle((byte) 1, (byte) 0x03, 0.5f, 1, 4), rows.style());
        NpcAppearance noName = new NpcAppearance(Map.of(), List.of("Only"), false, NpcPose.STANDING, Optional.empty(),
                new HologramStyle("center", false, false, OptionalDouble.empty(), OptionalDouble.of(0.5), 0, 0, List.of(HologramStyle.Margin.NONE)), BodyTraits.DEFAULT);
        assertEquals(List.of(new BodyLook.TextRow("Only", 0)), BodyLook.of(ID, "minecraft:horse", "Old Bess", noName).rows());
    }

    @Test void bodyTraitsSetGlowColourBabyUseAndListing() {
        NpcAppearance traits = new NpcAppearance(Map.of(), List.of(), true, NpcPose.STANDING, Optional.empty(), HologramStyle.DEFAULT,
                new BodyTraits(true, Optional.of("dark_red"), true, true, true, false, NpcAttributes.NONE, BodyVariant.NONE));
        BodyLook horse = BodyLook.of(ID, "minecraft:horse", "Old Bess", traits);
        assertEquals(Optional.of("§4Old Bess"), horse.text());
        assertEquals(0x40, BodyLook.sharedFlags(NpcPose.STANDING, false, true));
        assertTrue(horse.traits().baby());
        assertTrue(BodyLook.of(ID, "minecraft:player", "Guard", traits).team());
        assertFalse(BodyLook.of(ID, "minecraft:player", "Guard", NpcAppearance.PLAIN).team());
    }

    /** The client hides the name tag of a body that carries passengers unless a team shows it, and text rows ride the body. */
    @Test void aPlayerBodyShowingItsOwnNameUnderTextRowsHasATeamThatShowsTheName() {
        BodyLook hologram = BodyLook.of(ID, "minecraft:player", "Bob", appearance(List.of("Welcome"), true, NpcPose.STANDING));
        assertTrue(hologram.aboveNativeNameplate());
        assertFalse(hologram.hideProfileName(), "the team shows the name, it does not hide it");
        assertTrue(hologram.team(), "a hologram line rides the body, so only a team keeps Bob's name tag");
        assertTrue(BodyLook.of(ID, "minecraft:player", "Bob", NpcAppearance.PLAIN.withBubble("")).team(), "a speech bubble row rides it too");
        assertFalse(BodyLook.of(ID, "minecraft:player", "Bob", NpcAppearance.PLAIN).team(), "nothing rides a plain body");
        assertFalse(BodyLook.of(ID, "minecraft:villager", "Baker", appearance(List.of("Bread"), true, NpcPose.STANDING)).team(),
                "a villager's name is a text row, not its name tag");
    }

    @Test void mobsRaiseTheirArmsInAFightAsVanillaMobsDo() {
        for (String type : List.of("minecraft:vindicator", "minecraft:pillager", "minecraft:piglin", "minecraft:piglin_brute", "minecraft:zombie", "minecraft:husk",
                "minecraft:drowned", "minecraft:zombie_villager", "minecraft:zombified_piglin", "minecraft:skeleton", "minecraft:stray", "minecraft:wither_skeleton",
                "minecraft:bogged", "minecraft:parched", "minecraft:frostbite")) {
            assertTrue(BodyRules.mobFlags(type), type);
            assertTrue(BodyRules.aggressive(type, true, false), type + " fights in melee with its arms up");
            assertFalse(BodyRules.aggressive(type, false, false), type + " is calm out of a fight");
        }
        for (String type : List.of("minecraft:skeleton", "minecraft:stray", "minecraft:wither_skeleton", "minecraft:bogged", "minecraft:parched", "minecraft:drowned",
                "minecraft:illusioner"))
            assertTrue(BodyRules.aggressive(type, false, true), type + " aims its bow or trident as an aggressive mob");
        assertFalse(BodyRules.aggressive("minecraft:illusioner", true, false), "an illusioner's fight pose is its bow, so it keeps its arms crossed in melee");
        assertFalse(BodyRules.aggressive("minecraft:vindicator", false, true), "a vindicator shows its weapon only in a melee fight");
        for (String type : List.of("minecraft:player", "minecraft:armor_stand", "minecraft:villager", "minecraft:evoker", "minecraft:giant"))
            assertFalse(BodyRules.mobFlags(type), type + " sends no mob flags");
        assertTrue(BodyRules.chargingFlag("minecraft:pillager"));
        assertFalse(BodyRules.chargingFlag("minecraft:piglin"));
        assertFalse(BodyRules.aggressive("minecraft:frostbite", false, true), "a frostbite throws with a plain arm swing, as a zombie model");
    }

    @Test void aFrostbiteIsAZombieWithABabyFormAndArmor() {
        assertTrue(BodyRules.LIVING.contains("minecraft:frostbite"));
        assertEquals(Optional.of(BodyRules.BabyFlag.ZOMBIE), BodyRules.babyFlag("minecraft:frostbite"));
        assertEquals(BodyRules.equipmentSlots("minecraft:husk"), BodyRules.equipmentSlots("minecraft:frostbite"));
        assertFalse(BodyRules.LIVING.contains("minecraft:ice_ball"), "an ice ball is a projectile, not a living body");
    }

    @Test void aFightingBodyKeepsItsSharedFlags() {
        BodyLook look = BodyLook.of(ID, "minecraft:vindicator", "Guard", NpcAppearance.PLAIN).moving(NpcPose.STANDING, BodyLook.FIGHTING);
        assertTrue(look.fighting());
        assertFalse(look.usingItem());
        assertEquals(0, look.sharedFlags(false));
    }
}

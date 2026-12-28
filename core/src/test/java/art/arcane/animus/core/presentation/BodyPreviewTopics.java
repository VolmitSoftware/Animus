package art.arcane.animus.core.presentation;

import art.arcane.animus.core.editor.PreviewCases;
import art.arcane.animus.core.npc.ArmorStandLook;
import art.arcane.animus.core.npc.NpcAppearance;
import art.arcane.animus.core.npc.NpcDefinition;
import art.arcane.animus.core.npc.NpcPose;
import art.arcane.animus.core.storage.JsonDocuments;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import static art.arcane.animus.core.editor.PreviewCases.map;

/** The cases of the topic {@code body-look}: the text over a body and how the client shows the body. */
public final class BodyPreviewTopics {
    private BodyPreviewTopics() {}

    private static final String LINES = "\"hologram\":{\"lines\":[\"&6Quest giver\",\"Right-click to talk\"]}",
            PLAIN_LINES = "\"hologram\":{\"lines\":[\"Quest giver\",\"Right-click to talk\"]}",
            APART = "\"hologram\":{\"lineHeight\":0.3,\"lines\":[\"&6Quest giver\",\"Right-click to talk\"]}",
            MARGINS = "\"hologram\":{\"lines\":[{\"text\":\"&lOne\",\"marginTop\":0.1},{\"text\":\"Two\",\"marginTop\":0.2,\"marginBottom\":0.15},{\"text\":\"Three\",\"marginBottom\":0.4}]}",
            STYLED = "\"hologram\":{\"lines\":[\"One\"],\"billboard\":\"%s\",\"shadowed\":true,\"seeThrough\":%s,\"viewRange\":%s,\"interpolationDelay\":3,\"interpolationDuration\":7}",
            HIDDEN = "\"nameplate\":{\"visible\":false}";

    public static PreviewCases look() {
        PreviewCases cases = new PreviewCases();
        for (String type : List.of("minecraft:player", "minecraft:villager")) for (String name : List.of("Guard", "&cGuard", "Captain of the Northern Watch", "<bold>Guard"))
            look(cases, name + ", a " + type, type, name, "", null);
        look(cases, "the lines over a name of the client", "minecraft:player", "Guard", LINES, null);
        look(cases, "the lines over a name of its own", "minecraft:villager", "Guard", LINES, null);
        look(cases, "plain lines over a name of its own", "minecraft:villager", "Guard", PLAIN_LINES, null);
        look(cases, "a styled name under plain lines", "minecraft:villager", "&bGuard", PLAIN_LINES, null);
        look(cases, "lines in rows of their own", "minecraft:villager", "Guard", APART, null);
        look(cases, "lines in rows of their own over a player", "minecraft:player", "Guard", APART, null);
        look(cases, "lines with margins", "minecraft:villager", "Guard", MARGINS, null);
        look(cases, "lines with margins without the name", "minecraft:villager", "Guard", MARGINS + "," + HIDDEN, null);
        look(cases, "margins of nothing", "minecraft:villager", "Guard", "\"hologram\":{\"lines\":[{\"text\":\"&lOne\",\"marginTop\":0},{\"text\":\"Two\",\"marginBottom\":0}]}", null);
        look(cases, "no name and no lines", "minecraft:villager", "Guard", HIDDEN, null);
        look(cases, "a hidden name of a player", "minecraft:player", "Guard", HIDDEN, null);
        look(cases, "lines over a hidden name", "minecraft:player", "Guard", LINES + "," + HIDDEN, null);
        look(cases, "a team colour", "minecraft:villager", "Guard", "\"teamColor\":\"red\"", null);
        look(cases, "a team colour under a styled line", "minecraft:villager", "Guard", "\"teamColor\":\"dark_aqua\",\"glowing\":true," + LINES, null);
        look(cases, "a team colour of a player", "minecraft:player", "Guard", "\"teamColor\":\"red\"", null);
        for (String billboard : List.of("fixed", "vertical", "horizontal", "center"))
            look(cases, "a hologram turning " + billboard, "minecraft:villager", "Guard", STYLED.formatted(billboard, billboard.equals("fixed"), billboard.equals("center") ? "16" : "64"), null);
        for (String said : List.of("", "Hello", "&aHello", "Hello\nthere")) {
            String words = said.isEmpty() ? "silence" : said.replace("\n", " / ");
            look(cases, words + " over a name of the client", "minecraft:player", "Guard", "", said);
            look(cases, words + " over a name of its own", "minecraft:villager", "Guard", "", said);
            look(cases, words + " over lines", "minecraft:villager", "Guard", LINES, said);
            look(cases, words + " over rows of their own", "minecraft:villager", "Guard", APART, said);
            look(cases, words + " over nothing", "minecraft:villager", "Guard", HIDDEN, said);
        }
        for (NpcPose pose : NpcPose.values()) for (int more = 0; more < 8; more++) {
            boolean invisible = (more & 1) != 0, glowing = (more & 2) != 0, burning = (more & 4) != 0;
            int motion = (burning ? BodyLook.ON_FIRE : 0) | (more == 7 ? BodyLook.GLIDING | BodyLook.SPRINTING : 0) | (more == 6 ? BodyLook.SNEAKING : 0);
            BodyLook look = BodyLook.named("x").moving(pose, motion);
            cases.add(pose + (invisible ? " invisible" : "") + (glowing ? " glowing" : "") + (burning ? " burning" : ""), map("do", "signs", "pose", pose, "invisible", invisible, "glowing", glowing, "burning", burning,
                    "sneaking", more == 6, "sprinting", more == 7, "gliding", more == 7), map("signs", signs((glowing ? look.glowing() : look).sharedFlags(invisible)), "pose", look.nativePose()));
        }
        for (String type : List.of("minecraft:villager", "minecraft:llama", "minecraft:trader_llama")) for (double scale : new double[]{1, .5, 3}) for (boolean above : new boolean[]{false, true})
            cases.add("the height over a " + type.substring(10) + " at " + scale + (above ? " with a name of the client" : ""), map("do", "lift", "type", type, "height", 1.95, "seat", 1.7, "above", above, "scale", scale),
                    map("lift", BodyLook.lift(type, 1.95, 1.7, above, scale)));
        for (String stand : List.of("{}", "{\"small\":true}", "{\"arms\":true,\"basePlate\":false}", "{\"marker\":true,\"invisible\":true,\"basePlate\":true}")) {
            NpcDefinition npc = npc("minecraft:armor_stand", "Stand", "\"armorStand\":" + stand);
            ArmorStandLook look = NpcAppearance.of(npc).armorStand().orElseThrow();
            int flags = BodyLook.armorStandFlags(look);
            cases.add("an armor stand " + stand, map("do", "stand", "stand", JsonParser.parseString(stand)), map("small", (flags & 1) != 0, "arms", (flags & 4) != 0, "base", (flags & 8) == 0, "invisible", look.invisible()));
        }
        return cases;
    }

    private static final Map<Integer, String> SIGNS = Map.of(BodyLook.ON_FIRE, "burning", BodyLook.SNEAKING, "sneaking", BodyLook.SPRINTING, "sprinting", BodyLook.GLIDING, "gliding", 0x10, "swimming", 0x20, "invisible", 0x40, "glowing");
    private static List<String> signs(byte flags) {
        List<String> signs = new ArrayList<>();
        SIGNS.forEach((Integer bit, String sign) -> { if ((flags & bit) != 0) signs.add(sign); });
        return signs.stream().sorted().toList();
    }

    private static NpcDefinition npc(String type, String name, String extra) {
        String base = "{\"schemaVersion\":2,\"revision\":1,\"uuid\":\"00000000-0000-0000-0000-000000000001\",\"id\":\"guard\",\"group\":\"town\",\"name\":\"" + name + "\",\"type\":\"" + type
                + "\",\"spawned\":false,\"position\":{\"world\":\"world\",\"x\":0,\"y\":64,\"z\":0,\"yaw\":0,\"pitch\":0}" + (extra.isEmpty() ? "" : "," + extra) + "}";
        try { return NpcDefinition.parse(JsonDocuments.write(JsonParser.parseString(base).getAsJsonObject())); }
        catch (IOException failure) { throw new UncheckedIOException(failure); }
    }

    private static void look(PreviewCases cases, String name, String type, String called, String extra, String bubble) {
        NpcDefinition npc = npc(type, called, extra);
        NpcAppearance appearance = NpcAppearance.of(npc);
        BodyLook look = BodyLook.of(npc.uuid(), type, npc.name(), bubble == null ? appearance : appearance.withBubble(bubble));
        JsonObject json = new JsonObject();
        for (String key : List.of("type", "name", "hologram", "nameplate", "teamColor", "glowing")) if (npc.json().has(key)) json.add(key, npc.json().get(key));
        BodyLook.TextStyle style = look.style();
        cases.add(name, map("do", "text", "npc", json, "bubble", bubble), map("rows", look.rows().stream().map((BodyLook.TextRow row) -> List.of(row.text(), row.offset())).toList(),
                "blank", look.rows().stream().map((BodyLook.TextRow row) -> BodyLook.background(row.text()) == 0).toList(), "hidesName", look.hideProfileName(), "aboveName", look.aboveNativeNameplate(),
                "style", List.of(DisplayEntity.Billboard.values()[style.billboard()], (style.flags() & 1) != 0, (style.flags() & 2) != 0, style.viewRange() * BodyLook.VIEW_RANGE_BLOCKS,
                        style.interpolationDelay(), style.interpolationDuration())));
    }
}

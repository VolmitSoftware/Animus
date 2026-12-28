package art.arcane.animus.core.behavior.builtin;

import art.arcane.animus.api.Capabilities;
import art.arcane.animus.api.Capabilities.Key;
import art.arcane.animus.api.NpcHandle;
import art.arcane.animus.api.Outcome;
import art.arcane.animus.api.Platform;
import art.arcane.animus.core.behavior.HostBehaviorInvoker;
import art.arcane.animus.core.behavior.PreviewMemory;
import art.arcane.animus.core.behavior.ServerNpc;
import art.arcane.animus.core.config.BuiltinActionSettings;
import art.arcane.animus.core.editor.ListedRandom;
import art.arcane.animus.core.editor.PreviewCases;
import art.arcane.animus.core.extension.CapabilityRefusal;
import art.arcane.animus.core.extension.ModuleHost;
import art.arcane.animus.core.quest.QuestControl;
import art.arcane.animus.core.virtual.Vec3;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import java.lang.reflect.Method;
import java.lang.reflect.Proxy;
import java.lang.reflect.RecordComponent;
import java.time.Duration;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Optional;
import java.util.OptionalDouble;
import java.util.OptionalInt;
import java.util.TreeMap;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CompletionStage;
import java.util.concurrent.TimeUnit;

import static art.arcane.animus.core.editor.PreviewCases.map;

/** Preview cases of the built-in actions and conditions: what they ask of the server, what they answer, what they keep. */
public final class BuiltinPreviewTopics {
    private BuiltinPreviewTopics() {}

    private static final String STEVE = "00000000-0000-4000-8000-000000000001", ALEX = "00000000-0000-4000-8000-000000000003",
            GUIDE = "00000000-0000-4000-9000-000000000001", GUARD = "00000000-0000-4000-9000-000000000002";
    private static final String FLAGS = "animus:flags/example/", QUESTS = "animus:quests/example/";

    /** The parameters of the platform's methods, in their order; a record's fields stand beside them under their own names. */
    private static final Map<String, List<String>> PARAMETERS = Map.ofEntries(
            Map.entry("hasPermission", List.of("player", "node")), Map.entry("npcStatus", List.of("npc")), Map.entry("playerInRange", List.of("npc", "player", "radius")),
            Map.entry("say", List.of("npc", "audience", "text")), Map.entry("presentChoices", List.of("npc", "player", "prompt", "", "options")), Map.entry("runCommand", List.of("run")),
            Map.entry("navigate", List.of("npc", "at", "mode", "speed")), Map.entry("followRoute", List.of("npc", "route")), Map.entry("routeFinished", List.of("npc")), Map.entry("stopNavigation", List.of("npc")),
            Map.entry("playRecording", List.of("npc", "recording", "playback")), Map.entry("resumePatrol", List.of("npc")), Map.entry("look", List.of("npc", "at")), Map.entry("lookAtPlayer", List.of("npc", "player")),
            Map.entry("pose", List.of("npc", "pose")), Map.entry("animate", List.of("npc", "animation")), Map.entry("setAppearance", List.of("npc", "change")), Map.entry("bubble", List.of("npc", "text", "ticks")),
            Map.entry("setEquipment", List.of("npc", "slot", "item")), Map.entry("setAttribute", List.of("npc", "attribute", "value")), Map.entry("playSound", List.of("npc", "audience", "sound")),
            Map.entry("spawnParticle", List.of("npc", "audience", "particle")), Map.entry("combat", List.of("npc", "operation", "target")), Map.entry("openScreen", List.of("npc", "player", "kind", "id")),
            Map.entry("message", List.of("npc", "player", "to", "text")), Map.entry("messageNearby", List.of("npc", "radius", "text")), Map.entry("title", List.of("player", "title")), Map.entry("bossBar", List.of("player", "bar")),
            Map.entry("sidebar", List.of("player", "sidebar")), Map.entry("actionbar", List.of("player", "text")), Map.entry("playSoundAtPlayer", List.of("at", "audience", "sound")),
            Map.entry("spawnParticleAtPlayer", List.of("at", "audience", "particle")), Map.entry("teleportPlayer", List.of("player", "npc", "to")), Map.entry("teleportNpc", List.of("npc", "to")),
            Map.entry("giveItem", List.of("player", "gift")), Map.entry("inventory", List.of("player")), Map.entry("rayTrace", List.of("player", "range")), Map.entry("blockAt", List.of("location")),
            Map.entry("explode", List.of("npc", "explosion")), Map.entry("lookClose", List.of("npc", "enabled", "range", "lineOfSight")), Map.entry("canFit", List.of("player", "gift")), Map.entry("takeItem", List.of("player", "item", "amount")),
            Map.entry("affordable", List.of("player", "cost")), Map.entry("charge", List.of("player", "cost")), Map.entry("giveBook", List.of("player", "book")), Map.entry("playAnimation", List.of("npc", "animation", "speed", "loop", "layer")),
            Map.entry("stopAnimation", List.of("npc", "layer", "fadeTicks")), Map.entry("build", List.of("npc", "operation", "schematic", "at", "options")), Map.entry("anchor", List.of("npc", "anchor")));

    /** Where sounds and particles come from. */
    public static PreviewCases places() {
        PreviewCases cases = new PreviewCases();
        Vec3 feet = new Vec3(12.5, 64.25, -3.75);
        for (double tall : new double[]{0, 0.5, 1.5, 1.8, 2.9, 8}) for (Double height : new Double[]{null, 0.0, 2.25, -1.5, 16.0, -16.0})
            cases.add(tall + " tall, " + (height == null ? "no height" : "height " + height), map("feet", feet, "tall", tall, "height", height),
                    EffectPlace.at(feet, feet.y(), feet.y() + tall, height == null ? OptionalDouble.empty() : OptionalDouble.of(height)));
        return cases;
    }

    /** How the plugin fills text into each capability, for a behavior that may not fill raw text into a command. */
    public static Map<String, String> holes() {
        try (Server server = new Server(Map.of())) {
            HostBehaviorInvoker invoker = new HostBehaviorInvoker(server.host);
            Map<String, String> holes = new TreeMap<>();
            for (Capabilities.Availability each : server.host.capabilities()) holes.put(each.descriptor().key().toString(), invoker.holes(each.descriptor().key(), "example:test").name().toLowerCase(Locale.ROOT));
            return holes;
        }
    }

    public static PreviewCases steps() {
        PreviewCases cases = new PreviewCases();
        speaking(cases);
        moving(cases);
        looks(cases);
        effects(cases);
        player(cases);
        items(cases);
        state(cases);
        conditions(cases);
        return cases;
    }

    private static void speaking(PreviewCases cases) {
        both(cases, "say", "{'text':'Hello {player_name}!'}");
        step(cases, "say near", "say", "{'text':'Hello','audience':'nearby'}", map());
        step(cases, "say near within a radius", "say", "{'text':'Hello','audience':'nearby','radius':5.5}", map());
        step(cases, "say near with the player's name, without a player", "say", "{'text':'Hello {player_name}','audience':'nearby'}", map());
        step(cases, "say to somebody else", "say", "{'text':'Hello {player_name}','player':'" + ALEX + "'}", map());
        step(cases, "say in a bubble", "say", "{'text':'Hello','bubbleTicks':60}", by());
        step(cases, "say in a bubble only", "say", "{'text':'Hello','bubbleTicks':1,'chat':false}", by());
        step(cases, "say in a bubble that is cut", "say", "{'text':'" + "abcdefgh ".repeat(40) + "','bubbleTicks':60}", by());
        step(cases, "say nothing at all", "say", "{'text':'Hello','chat':false}", by());
        step(cases, "say in a server behavior", "say", "{'text':'Hello'}", map("player", STEVE, "server", true));
        step(cases, "say to a player whose name is not known", "say", "{'text':'Hello {player_name}'}", map("player", STEVE, "world", map("unnamed", true)));
        both(cases, "choices", "{'id':'offer','prompt':'Well?','options':[{'id':'yes','text':'Yes','color':'green','hover':'Go on','style':'bold'},{'id':'no','text':'No'}]}");
        both(cases, "message", "{'text':'Hello {player_name}'}");
        for (String to : List.of("all", "world", "nearby", "console", "trigger")) both(cases, "message", "{'text':'Hello {player_name}','to':'" + to + "'}");
        for (String to : List.of("all", "world", "nearby", "trigger")) step(cases, "message to " + to + " in a server behavior", "message", "{'text':'Hello','to':'" + to + "'}", map("server", true));
        step(cases, "message to world in a player's server behavior", "message", "{'text':'Hello','to':'world'}", map("server", true, "player", STEVE));
        step(cases, "message near within a radius", "message", "{'text':'Hello','to':'nearby','radius':3}", map());
        step(cases, "message to somebody else", "message", "{'text':'Hello','player':'" + ALEX + "'}", by());
        both(cases, "actionbar", "{'text':'Hello {player_name}'}");
        both(cases, "title", "{'title':'Hello {player_name}'}");
        step(cases, "title with its times", "title", "{'title':'A','subtitle':'B {player_name}','fadeIn':0,'stay':5,'fadeOut':1}", by());
        step(cases, "title for somebody else", "title", "{'subtitle':'B','player':'" + ALEX + "'}", by());
        both(cases, "bossbar", "{'id':'king'}");
        step(cases, "bossbar with all", "bossbar", "{'id':'king','operation':'show','title':'The {player_name}','progress':0.25,'color':'red','style':'segmented_6'}", by());
        step(cases, "bossbar away", "bossbar", "{'id':'king','operation':'remove'}", by());
        both(cases, "sidebar", "{'title':'Town','lines':['a','b']}");
        step(cases, "sidebar without lines", "sidebar", "{'title':'Town'}", by());
        step(cases, "sidebar away", "sidebar", "{'operation':'remove'}", by());
        step(cases, "sidebar with lines added to nothing", "sidebar", "{'operation':'add','lines':['c']}", by());
        step(cases, "sidebar with lines added", "sidebar", "{'operation':'add','lines':['c','d']}", map("player", STEVE, "before", List.of("{'title':'Town','lines':['a','b']}")));
        step(cases, "sidebar with lines added past the end", "sidebar", "{'operation':'add','title':'City','lines':['c','d','e']}", map("player", STEVE, "before", List.of("{'title':'Town','lines':['1','2','3','4','5','6','7','8','9','10','11','12','13']}")));
        step(cases, "sidebar with a line set", "sidebar", "{'operation':'set_line','line':1,'lines':['new']}", map("player", STEVE, "before", List.of("{'title':'Town','lines':['a','b']}")));
        step(cases, "sidebar with a line set below the last", "sidebar", "{'operation':'set_line','line':5,'lines':['new']}", map("player", STEVE, "before", List.of("{'title':'Town','lines':['a','b']}")));
        step(cases, "sidebar added to after it went", "sidebar", "{'operation':'add','lines':['c']}", map("player", STEVE, "before", List.of("{'title':'Town','lines':['a','b']}", "{'operation':'remove'}")));
        step(cases, "sidebar of another player", "sidebar", "{'operation':'add','lines':['c'],'player':'" + ALEX + "'}", map("player", STEVE, "before", List.of("{'title':'Town','lines':['a','b']}")));
    }

    private static void moving(PreviewCases cases) {
        both(cases, "navigate", "{'x':1,'y':64,'z':-2.5}");
        step(cases, "navigate to a location", "navigate", "{'location':'1.5,64,-2','mode':'fly','speed':4.5}", map());
        step(cases, "navigate to a location in its world", "navigate", "{'location':' 1.5 ,64, -2 , world ','mode':'swim'}", map());
        step(cases, "navigate to a location in another world", "navigate", "{'location':'1,64,2,world_nether'}", map());
        for (String location : List.of("1,64", "1,64,2,", "1,64,2,world,0", "1,x,2", "1,NaN,2")) step(cases, "navigate to " + location, "navigate", "{'location':'" + location + "'}", map());
        step(cases, "navigate to an anchor", "navigate", "{'anchor':'door'}", map());
        step(cases, "navigate along a route", "navigate", "{'route':'loop'}", map());
        step(cases, "navigate and wait", "navigate", "{'x':1,'y':64,'z':2,'wait':true}", map());
        step(cases, "navigate along a route and wait", "navigate", "{'route':'loop','wait':true,'timeoutTicks':20}", map());
        step(cases, "navigate and wait for a way that is blocked", "navigate", "{'x':1,'y':64,'z':2,'wait':true}", map("world", map("route", "route-blocked")));
        step(cases, "navigate in a server behavior", "navigate", "{'x':1,'y':64,'z':2}", map("server", true));
        both(cases, "stop-navigation", "{}");
        both(cases, "play-recording", "{'recording':'dance'}");
        for (String playback : List.of("once", "loop", "pingpong")) step(cases, "play-recording " + playback, "play-recording", "{'recording':'dance','playback':'" + playback + "'}", map());
        step(cases, "play-recording and wait", "play-recording", "{'recording':'dance','playback':'once','wait':true}", map());
        both(cases, "resume-patrol", "{}");
        step(cases, "resume-patrol without one", "resume-patrol", "{}", map("world", map("patrol", false)));
        both(cases, "look", "{'target':'player'}");
        step(cases, "look at a point", "look", "{'x':1,'y':2,'z':3}", map());
        step(cases, "look at a location in another world", "look", "{'location':'1,2,3,world_nether'}", map());
        step(cases, "look by another NPC", "look", "{'target':'player','npc':'" + GUARD + "'}", by());
        step(cases, "look in a server behavior", "look", "{'target':'player'}", map("player", STEVE, "server", true));
        step(cases, "look-close on", "look-close", "{'enabled':true}", map());
        step(cases, "look-close with all", "look-close", "{'enabled':true,'range':4,'lineOfSight':true,'npc':'" + GUARD + "'}", map());
        step(cases, "look-close off", "look-close", "{'enabled':false}", map());
        both(cases, "teleport", "{'x':1,'y':64,'z':2}");
        step(cases, "teleport to a point in a world, turned", "teleport", "{'x':1,'y':64,'z':2,'world':'world_nether','yaw':90,'pitch':-10}", by());
        step(cases, "teleport to a location", "teleport", "{'location':'1,64,2,world_nether','player':'" + ALEX + "'}", by());
        step(cases, "teleport to the NPC", "teleport", "{'to':'npc'}", by());
        step(cases, "teleport to the NPC in a server behavior", "teleport", "{'to':'npc'}", map("player", STEVE, "server", true));
        step(cases, "teleport the NPC to the player", "teleport", "{'to':'player','target':'npc'}", by());
        step(cases, "teleport the NPC to a point", "teleport", "{'x':1,'y':64,'z':2,'target':'npc'}", map());
        step(cases, "teleport the NPC to its anchor", "teleport", "{'anchor':'door','target':'npc'}", map());
    }

    private static void looks(PreviewCases cases) {
        both(cases, "pose", "{'pose':'wave'}");
        for (String animation : List.of("swing", "swing_offhand", "hurt", "crit", "magic_crit", "wake", "sneak", "sleep", "sit", "stand", "use_item", "stop_using_item")) step(cases, "animate " + animation, "animate", "{'animation':'" + animation + "'}", map());
        step(cases, "animate another NPC", "animate", "{'animation':'swing','npc':'" + GUARD + "'}", map());
        both(cases, "set-appearance", "{'name':'Ann','skin':'" + "0a".repeat(32) + "'}");
        step(cases, "set-appearance back", "set-appearance", "{'reset':true}", map());
        both(cases, "set-equipment", "{'slot':'main_hand','item':'stick'}");
        step(cases, "set-equipment of nothing", "set-equipment", "{'slot':'head'}", map());
        both(cases, "set-attribute", "{'attribute':'scale','value':1.5}");
        step(cases, "set-attribute by its full name", "set-attribute", "{'attribute':'minecraft:scale','value':2}", map());
        step(cases, "set-attribute back", "set-attribute", "{'attribute':'scale','reset':true}", map());
        both(cases, "play-animation", "{'animation':'town:wave'}");
        step(cases, "play-animation with all", "play-animation", "{'animation':'town:wave','speed':0.5,'loop':'pingpong','layer':2}", map());
        both(cases, "stop-animation", "{}");
        step(cases, "stop-animation of a layer", "stop-animation", "{'layer':1,'fadeTicks':10}", map());
        both(cases, "combat-control", "{'operation':'enable'}");
        step(cases, "combat-control against the player", "combat-control", "{'operation':'target','target':'player'}", by());
        step(cases, "combat-control against the player, without one", "combat-control", "{'operation':'guard','target':'player'}", map());
        both(cases, "build", "{'operation':'pause'}");
        step(cases, "build something", "build", "{'operation':'start','schematic':'house.schem','x':1,'y':64,'z':2,'rotation':90,'ignoreAir':true}", map());
    }

    private static void effects(PreviewCases cases) {
        both(cases, "play-sound", "{'sound':'block.bell.use'}");
        step(cases, "play-sound near", "play-sound", "{'sound':'minecraft:block.bell.use','volume':2.5,'pitch':0.5,'audience':'nearby'}", map());
        step(cases, "play-sound at the player", "play-sound", "{'sound':'block.bell.use','at':'player'}", by());
        step(cases, "play-sound at another player for all near", "play-sound", "{'sound':'block.bell.use','at':'player','atPlayer':'" + ALEX + "','audience':'nearby','radius':8}", by());
        step(cases, "play-sound in a server behavior", "play-sound", "{'sound':'block.bell.use'}", map("player", STEVE, "server", true));
        step(cases, "play-sound at the NPC in a server behavior", "play-sound", "{'sound':'block.bell.use','at':'npc'}", map("player", STEVE, "server", true));
        step(cases, "play-sound at another NPC", "play-sound", "{'sound':'block.bell.use','npc':'" + GUARD + "'}", by());
        both(cases, "spawn-particle", "{'particle':'heart'}");
        step(cases, "spawn-particle with all", "spawn-particle", "{'particle':'minecraft:flame','count':20,'spread':0.5,'height':2.5,'audience':'nearby','radius':10}", map());
        step(cases, "spawn-particle at the player", "spawn-particle", "{'particle':'heart','at':'player','height':0}", by());
        step(cases, "spawn-particle in a server behavior", "spawn-particle", "{'particle':'heart'}", map("player", STEVE, "server", true));
        both(cases, "explode", "{}");
        step(cases, "explode at a point", "explode", "{'x':1,'y':64,'z':2,'power':4.5,'fire':true,'breakBlocks':true}", map());
        step(cases, "explode at a location of another world", "explode", "{'location':'1,64,2,world_nether'}", map());
        step(cases, "explode in a named world", "explode", "{'location':'1,64,2','world':'world_nether'}", map());
        step(cases, "explode in a server behavior", "explode", "{'x':1,'y':64,'z':2}", map("server", true));
    }

    private static void player(PreviewCases cases) {
        both(cases, "open-shop", "{'shop':'town:market'}");
        both(cases, "open-gui", "{'gui':'town:board'}");
        for (String kind : List.of("inventory", "menu", "shop")) step(cases, "open-gui as " + kind, "open-gui", "{'gui':'town:board','kind':'" + kind + "'}", by());
        step(cases, "open-gui as gloss", "open-gui", "{'gui':'board','kind':'gloss'}", by());
        step(cases, "open-gui for somebody else", "open-gui", "{'gui':'town:board','player':'" + ALEX + "'}", by());
        both(cases, "command", "{'command':'say {player} {player_name}'}");
        step(cases, "command of nobody", "command", "{'command':'time set day'}", map());
        step(cases, "command as the player", "command", "{'command':'spawn','as':'player','asOperator':true,'permissions':['essentials.spawn'],'permissionTicks':20}", by());
        step(cases, "command of a behavior that may not", "command", "{'command':'time set day'}", map("world", map("commands", false)));
        both(cases, "start-quest", "{'quest':'bread'}");
        step(cases, "start-quest of another pack, forced", "start-quest", "{'quest':'town:bread','force':true,'player':'" + ALEX + "'}", by());
        both(cases, "advance-quest", "{'quest':'bread'}");
        step(cases, "advance-quest to a stage", "advance-quest", "{'quest':'bread','stage':3}", by());
        both(cases, "complete-quest", "{'quest':'bread'}");
        step(cases, "complete-quest without rewards", "complete-quest", "{'quest':'bread','rewards':false}", by());
        both(cases, "quest-objective", "{'quest':'bread','objective':'loaves'}");
        step(cases, "quest-objective by some", "quest-objective", "{'quest':'bread','objective':'loaves','amount':4}", by());
        for (String status : List.of("none", "active", "ready", "finished")) step(cases, "quest-status " + status, "quest-status", "{'quest':'bread','status':'" + status + "'}", map("player", STEVE, "world", map("quest", "ready")));
        step(cases, "quest-status without a player", "quest-status", "{'quest':'bread','status':'none'}", map());
    }

    private static void items(PreviewCases cases) {
        both(cases, "give-item", "{'item':'bread'}");
        step(cases, "give-item with all", "give-item", "{'item':'minecraft:bread','amount':7,'name':'Loaf','lore':['fresh'],'enchantments':{'minecraft:unbreaking':2}}", by());
        step(cases, "give-item as a stack", "give-item", "{'stack':{'item':'bread','amount':3,'name':'Loaf','slot':4}}", by());
        step(cases, "give-item as a stack of another amount", "give-item", "{'stack':{'item':'bread','amount':3},'amount':9}", by());
        step(cases, "give-item that arrives in part", "give-item", "{'item':'bread','amount':7}", map("player", STEVE, "world", map("given", 2)));
        both(cases, "take-item", "{'item':'bread'}");
        step(cases, "take-item of more than there is", "take-item", "{'item':'bread','amount':7}", map("player", STEVE, "world", map("taken", 3)));
        both(cases, "give-book", "{'title':'Tale','author':'Ann','pages':['a','b']}");
        both(cases, "charge", "{'money':12.5,'levels':3,'items':[{'item':{'id':'bread'},'amount':2}]}");
        for (String cost : List.of("'money':5", "'levels':3", "'items':[{'item':{'id':'bread'},'amount':2}]", "'items':[{'item':{'id':'bread'},'amount':2},{'item':{'id':'minecraft:stick'},'amount':1}],'match':'material'"))
            for (String capability : List.of("charge", "can-afford")) step(cases, capability + " of " + cost, capability, "{" + cost + "}", by());
        step(cases, "charge a player who cannot pay", "charge", "{'levels':3}", map("player", STEVE, "world", map("afford", false)));
        both(cases, "read-inventory", "{}");
        step(cases, "read-inventory of something", "read-inventory", "{}", map("player", STEVE, "world", map("held", List.of(map("slot", 0, "item", "minecraft:bread", "amount", 3), map("slot", 8, "item", "minecraft:stick", "amount", 1, "name", "Wand")))));
        both(cases, "ray-trace", "{}");
        step(cases, "ray-trace that hits", "ray-trace", "{'range':5}", map("player", STEVE, "world", map("hit", map("location", "1,64,2,world", "block", "minecraft:stone"))));
        both(cases, "read-block", "{'location':'1,64,2,world'}");
        step(cases, "read-block of nothing", "read-block", "{'location':''}", map("world", map("block", "")));
        step(cases, "read-block in a server behavior without a player", "read-block", "{'location':'1,64,2,world'}", map("server", true));
    }

    private static void state(PreviewCases cases) {
        String mine = "player:" + STEVE, theirs = "player:" + ALEX, npc = "npc:" + GUIDE;
        both(cases, "set-flag", "{'name':'met'}");
        for (String scope : List.of("global", "npc", "relationship", "player")) step(cases, "set-flag for " + scope, "set-flag", "{'name':'met','scope':'" + scope + "','value':3}", by());
        for (String value : List.of("'word'", "2.5", "[1,'a']", "{'a':1}", "false", "null")) step(cases, "set-flag to " + value, "set-flag", "{'name':'met','scope':'global','value':" + value + "}", map());
        step(cases, "set-flag for a while", "set-flag", "{'name':'met','scope':'npc','expireSeconds':60}", map());
        step(cases, "set-flag again without an end", "set-flag", "{'name':'met','scope':'npc','value':2}", map("stored", map(FLAGS + npc + "/met", 1)));
        step(cases, "set-flag cleared", "set-flag", "{'name':'met','clear':true}", map("player", STEVE, "stored", map(FLAGS + mine + "/met", 1, FLAGS + theirs + "/met", 2)));
        step(cases, "set-flag of somebody else", "set-flag", "{'name':'met','player':'" + ALEX + "'}", by());
        step(cases, "set-flag of another NPC", "set-flag", "{'name':'met','scope':'npc','npc':'" + GUARD + "'}", map());
        step(cases, "set-flag of the NPC in a server behavior", "set-flag", "{'name':'met','scope':'npc'}", map("server", true));
        step(cases, "set-flag of a named NPC in a server behavior", "set-flag", "{'name':'met','scope':'npc','npc':'" + GUARD + "'}", map("server", true));
        both(cases, "flag-state", "{'name':'met'}");
        step(cases, "flag-state of a set flag", "flag-state", "{'name':'met'}", map("player", STEVE, "stored", map(FLAGS + mine + "/met", true)));
        for (Object stored : List.of(3, "3", false, List.of(1), 2.5)) for (String value : List.of("3", "'3'", "false", "[1]", "2.5"))
            step(cases, "flag-state " + value + " of " + PreviewCases.json(stored), "flag-state", "{'name':'met','scope':'global','value':" + value + "}", map("stored", map(FLAGS + "global/met", stored)));
        for (String value : List.of("false", "true", "0", "''")) step(cases, "flag-state " + value + " of nothing", "flag-state", "{'name':'met','scope':'global','value':" + value + "}", map());
        both(cases, "set-quest-state", "{'name':'bread','value':2}");
        step(cases, "set-quest-state by chance", "set-quest-state", "{'name':'bread','random':4}", map("player", STEVE, "draws", List.of(0.6)));
        both(cases, "advance-quest-state", "{'name':'bread'}");
        step(cases, "advance-quest-state from a stage", "advance-quest-state", "{'name':'bread','by':3}", map("player", STEVE, "stored", map(QUESTS + mine + "/bread", 2)));
        step(cases, "advance-quest-state up to its maximum", "advance-quest-state", "{'name':'bread','by':3,'maximum':4}", map("player", STEVE, "stored", map(QUESTS + mine + "/bread", 2)));
        step(cases, "advance-quest-state past its maximum already", "advance-quest-state", "{'name':'bread','by':3,'maximum':4}", map("player", STEVE, "stored", map(QUESTS + mine + "/bread", 9)));
        for (String test : List.of("'equals':2", "'equals':3", "'atLeast':2", "'atLeast':3", "'atMost':2", "'atMost':1", "'atLeast':1,'atMost':2", "'atLeast':3,'atMost':5"))
            step(cases, "quest-state " + test, "quest-state", "{'name':'bread'," + test + "}", map("player", STEVE, "stored", map(QUESTS + mine + "/bread", 2)));
        both(cases, "quest-state", "{'name':'bread','equals':0}");
    }

    private static void conditions(PreviewCases cases) {
        both(cases, "has-permission", "{'permission':'town.guard'}");
        step(cases, "has-permission of a player without", "has-permission", "{'permission':'town.guard'}", map("player", STEVE, "world", map("permission", false)));
        both(cases, "can-afford", "{'levels':3}");
        step(cases, "can-afford of a poor player", "can-afford", "{'levels':3}", map("player", STEVE, "world", map("afford", false)));
        step(cases, "can-afford of somebody else", "can-afford", "{'levels':3,'player':'" + ALEX + "'}", map());
        both(cases, "commands-allowed", "{}");
        step(cases, "commands-allowed for a behavior that may not", "commands-allowed", "{}", map("world", map("commands", false)));
        both(cases, "can-fit", "{'item':'bread'}");
        step(cases, "can-fit into a full inventory", "can-fit", "{'item':'bread'}", map("player", STEVE, "world", map("fits", false)));
        both(cases, "player-in-range", "{'radius':5}");
        step(cases, "player-in-range for anybody", "player-in-range", "{'radius':5,'anyPlayer':true}", map());
        step(cases, "player-in-range too far", "player-in-range", "{'radius':5}", map("player", STEVE, "world", map("range", false)));
        for (String test : List.of("'spawned':true", "'spawned':false", "'minimumHealth':10", "'minimumHealth':10.5", "'maximumHealth':10", "'maximumHealth':9", "'spawned':true,'minimumHealth':5,'maximumHealth':15"))
            step(cases, "npc-state " + test, "npc-state", "{" + test + "}", map("world", map("health", 10.0)));
        step(cases, "npc-state of an NPC that is away", "npc-state", "{'spawned':true}", map("world", map("spawned", false)));
        step(cases, "npc-state in a server behavior", "npc-state", "{'spawned':true}", map("server", true));
    }

    private static Map<String, Object> by() { return map("player", STEVE); }
    private static void both(PreviewCases cases, String capability, String arguments) {
        step(cases, capability + " " + arguments, capability, arguments, by());
        step(cases, capability + " " + arguments + " without a player", capability, arguments, map());
    }

    private static void step(PreviewCases cases, String name, String capability, String arguments, Map<String, Object> settings) {
        JsonObject given = JsonParser.parseString(arguments).getAsJsonObject();
        Map<String, Object> in = map("capability", "animus:" + capability, "arguments", given);
        settings.forEach((String key, Object value) -> in.put(key, key.equals("before") ? ((List<?>) value).stream().map((Object text) -> JsonParser.parseString((String) text)).toList() : value));
        try (Server server = new Server(settings)) { cases.add(name, in, (Object) server.play(capability, given)); }
    }

    /** The built-in capabilities on a server that writes down what they ask of it. */
    private static final class Server implements AutoCloseable {
        private final Map<String, Object> settings, world;
        private final PreviewMemory memory;
        private final ListedRandom random;
        private final ModuleHost host = new ModuleHost(Platform.PAPER, 64, Duration.ofSeconds(20));
        private final List<Object> calls = new ArrayList<>();
        private volatile Runnable tick = () -> {};

        @SuppressWarnings("unchecked")
        Server(Map<String, Object> settings) {
            this.settings = settings;
            world = (Map<String, Object>) settings.getOrDefault("world", Map.of());
            memory = new PreviewMemory((Map<String, Object>) settings.getOrDefault("stored", Map.of()));
            random = new ListedRandom(((List<Double>) settings.getOrDefault("draws", List.of())).toArray(Double[]::new));
            BuiltinActionSettings usual = BuiltinActionSettings.DEFAULT;
            BuiltinActionSettings granted = new BuiltinActionSettings(usual.actionsPerTick(), usual.actionsPerNpcPerTick(), usual.queuedActions(), usual.pendingChoices(), usual.choiceLifetimeSeconds(),
                    says("commands", true) ? List.of("example:test") : List.of(), List.of(), usual.navigationWaits(), List.of(), false);
            BehaviorPlatform platform = (BehaviorPlatform) Proxy.newProxyInstance(getClass().getClassLoader(), new Class<?>[] {BehaviorPlatform.class}, (Object proxy, Method method, Object[] given) -> asked(method.getName(), given == null ? new Object[0] : given));
            BuiltinCapabilities builtins = new BuiltinCapabilities(platform, memory, (DialogueChoice choice) -> {}, granted, (String line) -> {}, random::nextInt, () -> PreviewMemory.NOW);
            builtins.quests((QuestControl) Proxy.newProxyInstance(getClass().getClassLoader(), new Class<?>[] {QuestControl.class}, (Object proxy, Method method, Object[] given) -> quest(method.getName(), given)));
            Outcome<ModuleHost.ModuleStatus> installed = host.installBuiltin(builtins, builtins);
            if (installed.status() != Outcome.Status.OK) throw new IllegalStateException(installed.diagnostics().toString());
        }
        private boolean says(String key, boolean usual) { return world.get(key) instanceof Boolean flag ? flag : usual; }

        @SuppressWarnings("unchecked")
        Map<String, Object> play(String capability, JsonObject arguments) {
            for (String before : (List<String>) settings.getOrDefault("before", List.of())) run(capability, JsonParser.parseString(before).getAsJsonObject());
            calls.clear();
            Outcome<?> outcome = run(capability, arguments);
            Object result = outcome.value().orElse(null);
            return map("calls", List.copyOf(calls), "refused", outcome.status() == Outcome.Status.OK ? null : outcome.diagnostics().getFirst().code(), "status", outcome.status() == Outcome.Status.OK ? null : outcome.status(),
                    "result", result instanceof String json ? JsonParser.parseString(json) : result, "stored", memory.json(), "expiries", memory.expiries());
        }

        private Outcome<?> run(String capability, JsonObject arguments) {
            Key key = new Key("animus", capability);
            NpcHandle npc = settings.containsKey("server") ? ServerNpc.HANDLE : new NpcHandle(UUID.fromString(GUIDE));
            Optional<UUID> player = Optional.ofNullable((String) settings.get("player")).map(UUID::fromString);
            boolean condition = host.capabilities().stream().anyMatch(entry -> entry.descriptor().key().equals(key) && entry.descriptor().kind() == art.arcane.animus.api.Capabilities.Kind.CONDITION);
            CompletionStage<? extends Outcome<?>> stage = condition ? host.conditionHandle(key, npc, player, arguments.toString(), false, () -> true, Optional.of("example:test")).result()
                    : host.actionHandle(key, npc, player, arguments.toString(), false, true, () -> true, Optional.of("example:test")).result();
            CompletableFuture<? extends Outcome<?>> future = stage.toCompletableFuture();
            long until = System.nanoTime() + TimeUnit.SECONDS.toNanos(20);
            try {
                while (!future.isDone() && System.nanoTime() < until) { tick.run(); Thread.sleep(0, 100_000); }
                return future.get(1, TimeUnit.SECONDS);
            } catch (Exception failed) { throw new IllegalStateException(capability + " " + arguments, failed); }
        }

        @SuppressWarnings("unchecked")
        private Object asked(String method, Object[] given) {
            switch (method) {
                case "unavailable": return Optional.empty();
                case "ownerTicks": tick = (Runnable) given[0]; return (AutoCloseable) () -> tick = () -> {};
                case "onNpcOwner", "onPlayerOwner": ((Runnable) given[1]).run(); return true;
                case "onGlobalOwner": ((Runnable) given[0]).run(); return true;
                case "inWorld": return "world".equals(given[1]);
                case "playerName": return says("unnamed", false) ? Optional.empty() : Optional.of(given[0].toString().equals(STEVE) ? "Steve" : "Alex");
                default:
            }
            Map<String, Object> call = new LinkedHashMap<>();
            call.put("do", method);
            List<String> names = PARAMETERS.get(method);
            if (names == null) throw new IllegalStateException("No names for the parameters of " + method);
            for (int at = 0; at < given.length; at++) if (!names.get(at).isEmpty()) field(call, names.get(at), given[at]);
            calls.add(call);
            return switch (method) {
                case "hasPermission" -> says("permission", true);
                case "affordable", "charge" -> says("afford", true);
                case "canFit" -> says("fits", true);
                case "playerInRange" -> says("range", true);
                case "npcStatus" -> new BehaviorPlatform.NpcStatus(says("spawned", true), world.get("health") instanceof Double health ? health : 20);
                case "stopNavigation", "teleportPlayer", "openScreen" -> true;
                case "resumePatrol" -> says("patrol", true);
                case "navigate" -> "walk-1";
                case "anchor" -> new BehaviorPlatform.Point(Optional.empty(), new Vec3(5, 64, 5), OptionalDouble.of(90), OptionalDouble.empty());
                case "routeFinished" -> world.get("route") instanceof String code ? CompletableFuture.failedFuture(new CapabilityRefusal(Outcome.Status.FAILED, code, "blocked")) : CompletableFuture.completedFuture(null);
                case "giveItem" -> world.get("given") instanceof Integer some ? some : ((BehaviorPlatform.ItemGift) given[1]).amount();
                case "takeItem" -> world.get("taken") instanceof Integer some ? some : given[2];
                case "inventory" -> ((List<Map<String, Object>>) world.getOrDefault("held", List.of())).stream()
                        .map((Map<String, Object> held) -> new BehaviorPlatform.HeldItem((Integer) held.get("slot"), (String) held.get("item"), (Integer) held.get("amount"), Optional.ofNullable((String) held.get("name")))).toList();
                case "rayTrace" -> Optional.ofNullable((Map<String, Object>) world.get("hit")).map((Map<String, Object> hit) -> new BehaviorPlatform.BlockHit((String) hit.get("location"), (String) hit.get("block")));
                case "blockAt" -> Optional.of((String) world.getOrDefault("block", "minecraft:stone"));
                case "build" -> "{}";
                case "say", "presentChoices", "message", "messageNearby", "title", "bossBar", "sidebar", "actionbar", "playSound", "spawnParticle", "playSoundAtPlayer", "spawnParticleAtPlayer", "giveBook" -> 1;
                default -> null;
            };
        }

        private Object quest(String method, Object[] given) {
            if (method.equals("status")) return world.getOrDefault("quest", "none");
            calls.add(switch (method) {
                case "start" -> map("do", "startQuest", "player", given[0], "quest", given[1], "force", given[2]);
                case "advance" -> map("do", "advanceQuest", "player", given[0], "quest", given[1], "stage", ((OptionalInt) given[2]).isPresent() ? ((OptionalInt) given[2]).getAsInt() : null);
                case "complete" -> map("do", "completeQuest", "player", given[0], "quest", given[1], "rewards", given[2]);
                default -> map("do", "questObjective", "player", given[0], "quest", given[1], "objective", given[2], "amount", given[3]);
            });
            return method.equals("objective") ? given[3] : (Object) 1L;
        }

        /** Empty options are left out; the run's own NPC too. */
        private static void field(Map<String, Object> call, String name, Object value) {
            switch (value) {
                case Optional<?> optional when optional.isEmpty() -> {}
                case Optional<?> optional -> field(call, name, optional.get());
                case OptionalDouble optional when optional.isEmpty() -> {}
                case OptionalInt optional when optional.isEmpty() -> {}
                case NpcHandle npc -> { if (!npc.uuid().toString().equals(GUIDE)) call.put(name, ServerNpc.is(npc) ? "none" : npc.uuid().toString()); }
                case BehaviorPlatform.ToNpc ignored -> call.put(name, "npc");
                case BehaviorPlatform.ToPlayer to -> call.put(name, to.player());
                case Vec3 at -> call.put(name, at);
                case Record parts -> parts(parts).forEach((String part, Object each) -> field(call, part, each));
                case List<?> list -> call.put(name, list.stream().map((Object each) -> each instanceof Record parts ? tidy(parts) : each).toList());
                default -> call.put(name, value);
            }
        }
        private static Map<String, Object> tidy(Record parts) { Map<String, Object> tidy = new LinkedHashMap<>(); parts(parts).forEach((String part, Object each) -> field(tidy, part, each)); return tidy; }
        private static Map<String, Object> parts(Record value) {
            Map<String, Object> parts = new LinkedHashMap<>();
            try { for (RecordComponent part : value.getClass().getRecordComponents()) { Method read = part.getAccessor(); read.setAccessible(true); parts.put(part.getName(), read.invoke(value)); } }
            catch (ReflectiveOperationException failed) { throw new IllegalStateException(failed); }
            return parts;
        }
        @Override public void close() { host.close(); }
    }
}

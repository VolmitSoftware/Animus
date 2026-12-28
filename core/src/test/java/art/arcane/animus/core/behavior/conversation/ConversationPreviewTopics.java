package art.arcane.animus.core.behavior.conversation;

import static art.arcane.animus.core.editor.PreviewCases.map;

import art.arcane.animus.core.editor.PreviewCases;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;

/** Behaviors read as conversations and written back, with the names new blocks get. */
public final class ConversationPreviewTopics {
    private static final String SAY = "{'type':'action','capability':'animus:say','arguments':{'text':'Hi'}}", WAIT = "{'type':'wait','ticks':20}";
    private static final String SOUND = "{'type':'action','capability':'animus:play-sound','arguments':{'sound':'block.bell.use'}}";
    private static final String ANIMATION = "{'type':'action','capability':'animus:play-animation','arguments':{'animation':'town:wave'}}";
    private static final String ASK = "{'type':'action','capability':'animus:choices','arguments':{'id':'topic','prompt':'Well?','options':[{'id':'yes','text':'Yes'},{'id':'no','text':'No','color':'red','hover':'Go','style':'bold','extra':1}]}}";
    private static final String CLICK = "{'id':'start','event':'interaction','cooldownTicks':40}";

    private ConversationPreviewTopics() {}

    public static PreviewCases conversation() {
        PreviewCases cases = new PreviewCases();
        starts(cases);
        lines(cases);
        questions(cases);
        branches(cases);
        names(cases);
        return cases;
    }

    private static void starts(PreviewCases cases) {
        read(cases, "nothing", "{}");
        read(cases, "a bare routine", talk("", SAY));
        read(cases, "a server behavior", "{'server':true,'entry':'main','routines':{'main':" + SAY + "}}");
        read(cases, "a server flag that is off", "{'server':false,'entry':'main','routines':{'main':" + SAY + "}}");
        read(cases, "no entry named", "{'routines':{'first':" + SAY + ",'second':" + SAY + "}}");
        read(cases, "an entry that is missing", "{'entry':'gone','routines':{'main':" + SAY + "}}");
        read(cases, "other keys around", "{'schemaVersion':1,'triggers':[" + CLICK + "],'id':'a:b','routines':{'main':" + SAY + "},'variables':{'n':{'type':'integer','initial':0}},'entry':'main','note':null}");
        for (String action : List.of("interact", "sneak_interact", "attack", "sneak_attack", "drop", "sneak_drop", "swap_hands", "sneak_swap_hands", "any", "dance")) {
            read(cases, "started by " + action, talk("{'id':'a','event':'interaction','action':'" + action + "','playerCooldownTicks':5}", SAY));
            read(cases, "started by " + action + " that claims", talk("{'id':'a','event':'interaction','action':'" + action + "','consume':'true'}", SAY));
        }
        read(cases, "a claim that is off", talk("{'id':'a','event':'interaction','action':'sneak_interact','consume':'false'}", SAY));
        read(cases, "a start without an id", talk("{'event':'interaction'}", SAY));
        read(cases, "a start at a routine", "{'entry':'main','triggers':[{'id':'a','event':'interaction','routine':'other'}],'routines':{'main':" + SAY + ",'other':" + SAY + "}}");
        read(cases, "a start at a routine that is missing", talk("{'id':'a','event':'interaction','routine':'other'}", SAY));
        for (String phase : List.of(",'phase':'enter'", ",'phase':'leave'", ""))
            for (String radius : List.of(",'radius':8", ",'radius':2.5", ",'radius':3.0", ""))
                read(cases, "walking near" + phase + radius, talk("{'id':'a','event':'proximity'" + phase + radius + ",'cooldownTicks':20}", SAY));
        read(cases, "two starts", talk(CLICK + "," + CLICK, SAY));
        read(cases, "a timer", talk("{'id':'a','event':'timer','intervalTicks':20}", SAY));
        read(cases, "a trigger without an event", talk("{'id':'a'}", SAY));
        read(cases, "a trigger that is no object", talk("7", SAY));
        String gate = "{'type':'condition','expression':'context.sneaking','then':{'type':'call','routine':'main'}}";
        read(cases, "an older sneak start", gated(gate));
        read(cases, "a sneak start with an else", gated(gate.replace("'then'", "'else':" + SAY + ",'then'")));
        read(cases, "a sneak start with an empty else", gated(gate.replace("'then'", "'else':null,'then'")));
        read(cases, "a sneak start of other words", gated(gate.replace("context.sneaking", "player.sneaking")));
        read(cases, "a sneak start with arguments", gated(gate.replace("'routine'", "'result':'x','routine'")));
        read(cases, "a sneak start that says something", gated(gate.replace("{'type':'call','routine':'main'}", SAY)));
    }

    private static void lines(PreviewCases cases) {
        read(cases, "lines", talk(CLICK, steps(SAY, WAIT, SAY, SOUND, ANIMATION, SAY, ANIMATION, SAY, SOUND)));
        read(cases, "a sound after an animation", talk(CLICK, steps(SAY, ANIMATION, SOUND)));
        read(cases, "a sound with a volume", talk(CLICK, steps(SAY, SOUND.replace("'sound'", "'volume':2,'sound'"))));
        read(cases, "a sound with a result", talk(CLICK, steps(SAY, SOUND.replace("'arguments'", "'result':'x','arguments'"))));
        read(cases, "a wait at the end", talk(CLICK, steps(SAY, WAIT)));
        read(cases, "a wait before another step", talk(CLICK, steps(WAIT, SOUND)));
        read(cases, "a wait that is worked out", talk(CLICK, steps("{'type':'wait','ticks':{'expression':'n'}}", SAY)));
        read(cases, "a wait of a part of a tick", talk(CLICK, steps("{'type':'wait','ticks':2.5}", SAY)));
        read(cases, "a wait of no ticks", talk(CLICK, steps("{'type':'wait','ticks':0}", SAY)));
        read(cases, "a wait with a note", talk(CLICK, steps("{'type':'wait','ticks':2,'note':'x'}", SAY)));
        read(cases, "steps in steps", talk(CLICK, steps(SAY, steps(WAIT, steps(SAY, SOUND)), steps(), SAY)));
        read(cases, "steps with a note", talk(CLICK, "{'type':'sequence','note':'x','steps':[]}"));
        read(cases, "steps with a note in steps", talk(CLICK, steps("{'type':'sequence','note':'x','steps':[]}")));
        read(cases, "no steps", talk(CLICK, steps()));
        for (String text : List.of("Hello {player_name}", "I am {npc.name}", "{{ n }} times", "{npc.name} and {player_name} and {{ n }}")) {
            read(cases, "saying " + text, talk(CLICK, SAY.replace("'Hi'", "'" + text + "'")));
            read(cases, "asking " + text, talk(CLICK, ASK.replace("'Well?'", "'" + text + "'")));
        }
        String filled = "{'type':'action','capability':'animus:say','arguments':{'text':null,'audience':'nearby'},'templates':{'/text':'{{npc.name}} greets {{  player.name }}, {{ n }}'}}";
        read(cases, "a line that is filled", talk(CLICK, filled));
        read(cases, "a line that fills only the NPC's name", talk(CLICK, filled.replace(", {{ n }}", "").replace("{{npc.name}} greets ", "")));
        read(cases, "a line that fills another argument", talk(CLICK, filled.replace("'/text'", "'/player'")));
        read(cases, "a line with a binding", talk(CLICK, SAY.replace("'arguments'", "'bindings':{'/text':{'variable':'n'}},'arguments'")));
        read(cases, "a line without a text", talk(CLICK, "{'type':'action','capability':'animus:say','arguments':{}}"));
        read(cases, "a line without arguments", talk(CLICK, "{'type':'action','capability':'animus:say'}"));
        read(cases, "a line of a number", talk(CLICK, SAY.replace("'Hi'", "5")));
        read(cases, "a line with empty templates", talk(CLICK, SAY.replace("'arguments'", "'templates':{},'arguments'")));
        read(cases, "another action", talk(CLICK, steps("{'type':'action','capability':'animus:set-flag','arguments':{'name':'met','value':[1,{'a':null}]}}", "{'type':'action','capability':'animus:stop-navigation'}")));
        read(cases, "another action with a result", talk(CLICK, steps("{'type':'action','capability':'animus:ray-trace','result':'seen'}")));
        read(cases, "another action in a key that needs quotes", talk(CLICK, steps("{'type':'action','capability':'animus:ray-trace','a-b':1}")));
        read(cases, "an action without a capability", talk(CLICK, steps("{'type':'action'}")));
    }

    private static void questions(PreviewCases cases) {
        String yes = "{'id':'topic-yes','event':'dialogue_choice','dialogue':'topic','choice':'yes','routine':'after','cooldownTicks':3}";
        String two = "'routines':{'main':" + steps(SAY, ASK) + ",'after':" + SAY + "}}";
        read(cases, "a question", talk(CLICK, steps(SAY, ASK)));
        read(cases, "an answer", "{'entry':'main','triggers':[" + CLICK + "," + yes + "]," + two);
        read(cases, "an answer before the start", "{'entry':'main','triggers':[" + yes + "," + CLICK + "]," + two);
        read(cases, "an answer without an id", "{'entry':'main','triggers':[" + yes.replace("'id':'topic-yes',", "") + "]," + two);
        read(cases, "an answer that leads to the entry", "{'entry':'main','triggers':[" + yes.replace(",'routine':'after'", "") + "]," + two);
        read(cases, "an answer that leads nowhere", "{'entry':'main','triggers':[" + yes.replace("'after'", "'gone'") + "]," + two);
        read(cases, "an answer to any option", "{'entry':'main','triggers':[" + yes.replace("'choice':'yes',", "") + "]," + two);
        read(cases, "an answer nobody asks for", "{'entry':'main','triggers':[" + yes.replace("'choice':'yes'", "'choice':'maybe'") + "]," + two);
        read(cases, "an answer to a question nobody asks", "{'entry':'main','triggers':[" + yes.replace("'dialogue':'topic'", "'dialogue':'other'") + "]," + two);
        read(cases, "two answers to one option", "{'entry':'main','triggers':[" + yes + "," + yes + "]," + two);
        read(cases, "two answers to one option, the first without an id", "{'entry':'main','triggers':[" + yes.replace("'id':'topic-yes',", "") + "," + yes + "]," + two);
        read(cases, "two questions of one id", "{'entry':'main','routines':{'main':" + ASK + ",'a-b':" + ASK + "}}");
        read(cases, "a question without a prompt", talk(CLICK, "{'type':'action','capability':'animus:choices','arguments':{'id':'topic','options':[]}}"));
        read(cases, "a question without arguments", talk(CLICK, "{'type':'action','capability':'animus:choices'}"));
        read(cases, "a question with odd options", talk(CLICK, "{'type':'action','capability':'animus:choices','arguments':{'id':'topic','prompt':'?','options':[7,{'id':5,'text':'Five'},{'id':'x','text':'X','color':null}]}}"));
        read(cases, "a question that is filled", talk(CLICK, "{'type':'action','capability':'animus:choices','arguments':{'id':'topic','prompt':null,'options':[]},'templates':{'/prompt':'Well, {{ player.name }}?'}}"));
        read(cases, "a question that fills an option", talk(CLICK, "{'type':'action','capability':'animus:choices','arguments':{'id':'topic','prompt':null,'options':[]},'templates':{'/options/0/text':'x'}}"));
        read(cases, "a question with a result", talk(CLICK, ASK.replace("'arguments'", "'result':'x','arguments'")));
    }

    private static void branches(PreviewCases cases) {
        String check = "{'type':'condition','capability':'animus:flag-state','arguments':{'name':'met'},'then':" + SAY + ",'else':" + steps(ASK) + "}";
        read(cases, "a check", talk(CLICK, steps(check, SAY)));
        read(cases, "a check without else", talk(CLICK, "{'type':'condition','capability':'animus:commands-allowed','then':" + steps(SAY) + "}"));
        read(cases, "a check with an empty else", talk(CLICK, "{'type':'condition','expression':'n > 1','then':" + SAY + ",'else':null}"));
        read(cases, "a check with an else of no steps", talk(CLICK, "{'type':'condition','expression':'n > 1','then':" + SAY + ",'else':" + steps() + "}"));
        read(cases, "a check of nothing", talk(CLICK, "{'type':'condition','then':" + SAY + "}"));
        read(cases, "a check with a binding", talk(CLICK, check.replace("'arguments'", "'bindings':{},'arguments'")));
        read(cases, "a check without then", talk(CLICK, "{'type':'condition','expression':'n > 1'}"));
        read(cases, "a check that leads on", "{'entry':'main','routines':{'main':" + steps(check.replace("'then':" + SAY, "'then':{'type':'call','routine':'after'}"), SAY) + ",'after':" + SAY + "}}");
        read(cases, "a go-to", "{'entry':'main','routines':{'main':" + steps(SAY, "{'type':'call','routine':'after'}") + ",'after':" + SAY + "}}");
        read(cases, "a go-to before other steps", talk(CLICK, steps("{'type':'call','routine':'main'}", SAY)));
        read(cases, "a go-to with arguments", talk(CLICK, steps("{'type':'call','routine':'main','arguments':{'n':1}}")));
        read(cases, "a go-to nowhere", talk(CLICK, steps("{'type':'call'}")));
        read(cases, "an end", talk(CLICK, steps(SAY, "{'type':'return','note':'x'}")));
        read(cases, "an end before other steps", talk(CLICK, steps("{'type':'return'}", SAY)));
        read(cases, "an end with a value", talk(CLICK, steps("{'type':'return','value':1}")));
        for (String type : List.of("repeat", "parallel", "set")) read(cases, "a " + type, talk(CLICK, steps(SAY, "{'type':'" + type + "'}")));
        read(cases, "a step without a type", talk(CLICK, steps("{}")));
        read(cases, "a step that is no object", talk(CLICK, steps("3")));
        read(cases, "a routine that is no object", talk(CLICK, "3"));
        read(cases, "a routine whose name needs quotes", "{'entry':'a-b','routines':{'a-b':" + steps("{'type':'set'}") + "}}");
    }

    private static void names(PreviewCases cases) {
        for (String text : List.of("Just looking", "Goodbye!", "  A  &  B  ", "--x--", "_a_", "Ünïcode ß", "???", "", "a_b-c--d", "A very long answer that has more than thirty-two characters", "abcdefghijklmnopqrstuvwxyz01234-6789"))
            cases.add("the id of " + text, map("do", "identifier", "text", text, "otherwise", "option", "length", 32), ConversationDocument.identifier(text, "option", 32));
        String longest = "abcdefghijklmnopqrstuvwxyz012345";
        for (List<String> taken : List.of(List.<String>of(), List.of("a"), List.of("a", "a-2"), List.of("a", "a-3"), List.of(longest)))
            for (String base : List.of("a", longest))
                cases.add("a free id for " + base + " beside " + taken, map("do", "freeId", "base", base, "taken", taken, "length", 32), ConversationDocument.freeId(base, new LinkedHashSet<>(taken), 32));
    }

    private static String talk(String triggers, String main) { return "{'entry':'main'" + (triggers.isEmpty() ? "" : ",'triggers':[" + triggers + "]") + ",'routines':{'main':" + main + "}}"; }
    private static String gated(String gate) { return "{'entry':'gate','triggers':[{'id':'a','event':'interaction','routine':'gate'}],'routines':{'gate':" + gate + ",'main':" + SAY + "}}"; }
    private static String steps(String... steps) { return "{'type':'sequence','steps':[" + String.join(",", steps) + "]}"; }

    /** The document it writes back as text, for the order of the keys; left out when nothing changed. */
    private static void read(PreviewCases cases, String name, String json) {
        JsonObject behavior = JsonParser.parseString(json).getAsJsonObject();
        Map<String, Object> out = switch (ConversationDocument.read(behavior)) {
            case ConversationDocument.Misfit misfit -> map("misfit", misfit.path());
            case ConversationDocument.Fits(ConversationDocument talk) -> {
                String written = talk.write(behavior).toString();
                yield map("entry", talk.entry, "start", talk.start.kind.name().toLowerCase(java.util.Locale.ROOT), "radius", talk.start.kind == ConversationDocument.StartKind.PROXIMITY ? talk.start.radius : null,
                        "blocks", List.copyOf(talk.blocks.keySet()), "dialogues", List.copyOf(talk.dialogues()), "triggers", List.copyOf(talk.triggerIds()), "routines", List.copyOf(talk.routineNames()),
                        "unreached", talk.unreached(), "written", written.equals(behavior.toString()) ? null : written);
            }
        };
        cases.add(name, map("do", "read", "behavior", behavior), (Object) out);
    }
}

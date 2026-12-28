package art.arcane.animus.core.behavior;

import art.arcane.animus.api.Capabilities;
import art.arcane.animus.api.NpcHandle;
import art.arcane.animus.api.Outcome;
import art.arcane.animus.core.behavior.BehaviorEngine.Context;
import art.arcane.animus.core.behavior.BehaviorEngine.Limits;
import art.arcane.animus.core.behavior.BehaviorEngine.Report;
import art.arcane.animus.core.behavior.BehaviorEngine.State;
import art.arcane.animus.core.behavior.BehaviorProgram.Value;
import art.arcane.animus.core.editor.ListedRandom;
import art.arcane.animus.core.editor.PreviewCases;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Deque;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.TreeMap;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;

import static art.arcane.animus.core.editor.PreviewCases.map;

/** Preview cases of a behavior's run: which step runs at which tick, and how the run ends. */
public final class BehaviorRunPreviewTopics {
    private BehaviorRunPreviewTopics() {}

    private static final String STEVE = "00000000-0000-4000-8000-000000000001", ALEX = "00000000-0000-4000-8000-000000000003",
            GUIDE = "00000000-0000-4000-9000-000000000001", GUARD = "00000000-0000-4000-9000-000000000002";
    private static final int LAST = 80000, TRACED = 48;

    private static final String GREET = act("greet"), NOD = act("nod"), NOTHING = "{'type':'sequence','steps':[]}";
    private static final String COUNT = "'count':{'type':'integer','initial':0}", WORD = "'word':{'type':'string','initial':'Hello'}",
            NAMES = "'names':{'type':'list','initial':['Ann','Bo','Cy']}", SEEN = "'seen':{'type':'map','initial':{}}", ANY = "'thing':{'type':'any','initial':0}";

    public static PreviewCases runs() {
        PreviewCases cases = new PreviewCases();
        steps(cases);
        loops(cases);
        calls(cases);
        parallel(cases);
        answers(cases);
        state(cases);
        budgets(cases);
        return cases;
    }

    private static void steps(PreviewCases cases) {
        run(cases, "one action", "", GREET);
        run(cases, "an empty sequence", "", NOTHING);
        run(cases, "a sequence costs a tick for each step and one to end", "", sequence(GREET, NOTHING, NOD));
        run(cases, "a sequence in a sequence", "", sequence(sequence(GREET, sequence(NOD)), GREET));
        run(cases, "a wait", "", sequence(GREET, "{'type':'wait','ticks':5}", NOD));
        run(cases, "a wait as the last step", "", "{'type':'wait','ticks':3}");
        run(cases, "a wait of one tick", "", sequence("{'type':'wait','ticks':1}", GREET));
        run(cases, "a computed wait", COUNT, sequence("{'type':'wait','ticks':{'expression':'count * 20 + 4'}}", GREET));
        run(cases, "a computed wait of nothing", COUNT, sequence("{'type':'wait','ticks':{'variable':'count'}}", GREET));
        run(cases, "a computed wait below nothing", COUNT, sequence("{'type':'wait','ticks':{'expression':'count - 5'}}", GREET));
        run(cases, "a computed wait above the most", COUNT, sequence("{'type':'wait','ticks':{'expression':'100000'}}", GREET), map("limits", map("lifetimeTicks", 72000)));
        run(cases, "a computed wait that is no whole number", COUNT, sequence("{'type':'wait','ticks':{'expression':'2.5'}}", GREET));
        run(cases, "set a value", COUNT + "," + WORD, sequence(set("count", "7"), set("word", "'Bye'")));
        run(cases, "set from a variable, an expression and a template", COUNT + "," + WORD + "," + ANY,
                sequence(set("count", "{'expression':'count + 2'}"), set("word", "{'template':'{{ word }} {{ count * 1.5 }}'}"), set("thing", "{'variable':'word'}")));
        run(cases, "set a value of another type", COUNT + "," + WORD, sequence(set("word", "{'expression':'5 / 2'}"), set("count", "{'expression':'word'}")));
        run(cases, "set a map that names an operand word beside other keys", SEEN, set("seen", "{'variable':'count','other':1}"));
        run(cases, "set from a failing expression", COUNT + "," + WORD, sequence(GREET, set("count", "{'expression':'word + 1 - 2'}"), NOD));
        run(cases, "condition by expression, true", COUNT, when("count == 0", GREET, NOD));
        run(cases, "condition by expression, false", COUNT, when("count > 0", GREET, NOD));
        run(cases, "condition by expression, false without else", COUNT, sequence("{'type':'condition','expression':'count > 0','then':" + GREET + "}", NOD));
        run(cases, "condition by expression that is no boolean", COUNT, when("count + 1", GREET, NOD));
        run(cases, "condition by expression that fails", COUNT, when("context.message == 'x'", GREET, NOD));
        run(cases, "condition on the event", COUNT, when("context.message == 'hi'", GREET, NOD), map("context", map("message", "hi")));
        run(cases, "a return ends the entry routine", COUNT, sequence(GREET, "{'type':'return','value':{'expression':'count'}}", NOD));
        run(cases, "a return inside a loop of the entry routine", COUNT, sequence("{'type':'repeat','count':3,'body':" + sequence(GREET, "{'type':'return'}") + "}", NOD));
        run(cases, "a return whose value fails", COUNT, "{'type':'return','value':{'expression':'count / 0'}}");
        run(cases, "drawn numbers in their order", COUNT + "," + NAMES + "," + WORD,
                sequence(set("count", "{'expression':'random(1, 6)'}"), set("word", "{'expression':'pick(names)'}"), when("chance(30)", GREET, NOD)), map("draws", List.of(0.5, 0.9, 0.29)));
    }

    private static void loops(PreviewCases cases) {
        run(cases, "repeat", "", "{'type':'repeat','count':3,'body':" + GREET + "}");
        run(cases, "repeat nothing", "", sequence("{'type':'repeat','count':0,'body':" + GREET + "}", NOD));
        run(cases, "repeat with its pass", COUNT, sequence("{'type':'repeat','count':3,'index':'count','body':" + saying("count") + "}", NOD));
        run(cases, "repeat with its pass in any variable", ANY, "{'type':'repeat','count':2,'index':'thing','body':" + saying("thing") + "}");
        run(cases, "repeat a computed count, read once", COUNT, sequence(set("count", "2"), "{'type':'repeat','count':{'variable':'count'},'body':" + set("count", "{'expression':'count + 5'}") + "}"));
        run(cases, "repeat a count below nothing", COUNT, sequence("{'type':'repeat','count':{'expression':'0 - 4'},'body':" + GREET + "}", NOD));
        run(cases, "repeat a count above its maximum", COUNT, sequence("{'type':'repeat','count':{'expression':'4'},'maximum':3,'body':" + GREET + "}", NOD));
        run(cases, "repeat a count at its maximum", COUNT, "{'type':'repeat','count':{'expression':'3'},'maximum':3,'body':" + GREET + "}");
        run(cases, "repeat a count above the usual maximum", COUNT, "{'type':'repeat','count':{'expression':'129'},'body':" + GREET + "}");
        run(cases, "foreach over a list", NAMES + "," + WORD + "," + COUNT, "{'type':'foreach','list':{'variable':'names'},'as':'word','index':'count','body':" + saying("word") + "}");
        run(cases, "foreach over a literal list of mixed values", ANY, "{'type':'foreach','list':[1,'two',[3]],'as':'thing','body':" + saying("thing") + "}");
        run(cases, "foreach over a map", ANY + "," + WORD, "{'type':'foreach','list':{'b':1,'a':[2]},'as':'thing','key':'word','body':" + saying("word") + "}");
        run(cases, "foreach over a list does not touch its key", ANY + "," + WORD, "{'type':'foreach','list':[1],'as':'thing','key':'word','body':" + saying("word") + "}");
        run(cases, "foreach over nothing", ANY, sequence("{'type':'foreach','list':[],'as':'thing','body':" + GREET + "}", NOD));
        run(cases, "foreach over text", WORD + "," + ANY, "{'type':'foreach','list':{'variable':'word'},'as':'thing','body':" + GREET + "}");
        run(cases, "foreach over as many as its maximum", ANY, "{'type':'foreach','list':[1,2],'as':'thing','maximum':2,'body':" + saying("thing") + "}");
        run(cases, "foreach over more than its maximum", NAMES + "," + WORD, "{'type':'foreach','list':{'variable':'names'},'as':'word','maximum':2,'body':" + GREET + "}");
        run(cases, "foreach into a variable of another type", NAMES + "," + COUNT, "{'type':'foreach','list':{'variable':'names'},'as':'count','body':" + GREET + "}");
        run(cases, "foreach keeps its list while the variable changes", NAMES + "," + WORD, "{'type':'foreach','list':{'variable':'names'},'as':'word','body':" + set("names", "[]") + "}");
        run(cases, "while", COUNT, "{'type':'while','expression':'count < 3','body':" + set("count", "{'expression':'count + 1'}") + "}");
        run(cases, "while never", COUNT, sequence("{'type':'while','expression':'count > 3','body':" + GREET + "}", NOD));
        run(cases, "while past its maximum", COUNT, "{'type':'while','expression':'true','maximum':2,'body':" + GREET + "}");
        run(cases, "while up to its maximum", COUNT, "{'type':'while','expression':'count < 2','maximum':2,'body':" + set("count", "{'expression':'count + 1'}") + "}");
        run(cases, "while without a boolean", COUNT, "{'type':'while','expression':'count','body':" + GREET + "}");
        run(cases, "break leaves the innermost loop", COUNT, "{'type':'repeat','count':2,'body':" + sequence("{'type':'repeat','count':3,'body':" + sequence(GREET, "{'type':'break'}", NOD) + "}", NOD) + "}");
        run(cases, "continue goes to the next pass", COUNT, "{'type':'repeat','count':3,'index':'count','body':" + sequence(when("count == 1", "{'type':'continue'}", NOTHING), saying("count")) + "}");
        run(cases, "continue in the last pass of a while", COUNT, "{'type':'while','expression':'count < 2','body':" + sequence(set("count", "{'expression':'count + 1'}"), "{'type':'continue'}", GREET) + "}");
        run(cases, "break in a foreach", NAMES + "," + WORD, sequence("{'type':'foreach','list':{'variable':'names'},'as':'word','body':" + when("word == 'Bo'", "{'type':'break'}", saying("word")) + "}", NOD));
    }

    private static void calls(PreviewCases cases) {
        run(cases, "call a routine", "", sequence("{'type':'call','routine':'other'}", NOD), routine("other", GREET));
        run(cases, "call with arguments, in their order", COUNT + "," + WORD, sequence("{'type':'call','routine':'other','arguments':{'count':4,'word':{'template':'{{ count }} times'}}}", NOD), routine("other", saying("word")));
        run(cases, "call and keep the result", COUNT, sequence("{'type':'call','routine':'other','result':'count'}", saying("count")), routine("other", "{'type':'return','value':{'expression':'count + 9'}}"));
        run(cases, "call and keep no result when the routine returns none", COUNT, sequence("{'type':'call','routine':'other','result':'count'}", saying("count")), routine("other", sequence(set("count", "3"), "{'type':'return'}", GREET)));
        run(cases, "call without a result ignores the value", COUNT, sequence("{'type':'call','routine':'other'}", NOD), routine("other", "{'type':'return','value':'x'}"));
        run(cases, "call with a result the variable cannot hold", COUNT, sequence("{'type':'call','routine':'other','result':'count'}", NOD), routine("other", "{'type':'return','value':'x'}"));
        run(cases, "a routine that ends by itself gives no result", COUNT, sequence("{'type':'call','routine':'other','result':'count'}", saying("count")), routine("other", GREET));
        run(cases, "return out of a loop in a called routine", COUNT, sequence("{'type':'call','routine':'other','result':'count'}", saying("count")),
                routine("other", "{'type':'repeat','count':5,'index':'count','body':" + when("count == 2", "{'type':'return','value':{'expression':'count * 10'}}", NOTHING) + "}"));
        run(cases, "a loop goes on after a call returns inside it", COUNT, "{'type':'repeat','count':2,'body':" + sequence("{'type':'call','routine':'other'}", NOD) + "}", routine("other", sequence(GREET, "{'type':'return'}", GREET)));
        run(cases, "a routine that calls itself without end", "", "{'type':'call','routine':'main'}");
        run(cases, "a routine that calls itself eight deep", COUNT, "{'type':'call','routine':'down'}",
                routine("down", sequence(set("count", "{'expression':'count + 1'}"), when("count < 8", "{'type':'call','routine':'down'}", GREET))));
        run(cases, "a routine that calls itself nine deep", COUNT, "{'type':'call','routine':'down'}",
                routine("down", sequence(set("count", "{'expression':'count + 1'}"), when("count < 9", "{'type':'call','routine':'down'}", GREET))));
        run(cases, "a call for another player and NPC", "", sequence("{'type':'call','routine':'other','player':'" + ALEX + "','npc':'n@" + GUARD + "'}", NOD), routine("other", GREET), map("player", STEVE));
        run(cases, "a call for a player in a run without one", "", sequence("{'type':'call','routine':'other','player':' p@" + ALEX.toUpperCase(java.util.Locale.ROOT) + " '}", NOD), routine("other", GREET));
        run(cases, "a call for another player that returns", "", sequence("{'type':'call','routine':'other','player':'" + ALEX + "'}", NOD), routine("other", sequence(GREET, "{'type':'return'}")), map("player", STEVE));
        run(cases, "a call for a player by name", "", sequence("{'type':'call','routine':'other','player':'Alex'}", NOD), routine("other", GREET), map("player", STEVE));
        run(cases, "a call for an NPC with a player's prefix", "", sequence("{'type':'call','routine':'other','npc':'p@" + GUARD + "'}", NOD), routine("other", GREET), map("player", STEVE));
        run(cases, "a call for a short UUID", "", "{'type':'call','routine':'other','npc':'1-2-3-4-5'}", routine("other", GREET));
    }

    private static void parallel(PreviewCases cases) {
        String a = "'a':{'type':'integer','initial':0},'b':{'type':'integer','initial':0}";
        run(cases, "branches run side by side", "", sequence(branches(sequence(GREET, "{'type':'wait','ticks':4}", GREET), NOD), act("bow")));
        run(cases, "one branch", "", branches(GREET));
        run(cases, "branches that write different variables", a, sequence(branches(set("a", "1"), sequence(set("b", "2"), set("b", "{'expression':'a + b'}"))), saying("b")));
        run(cases, "branches that write the same variable", a, sequence(branches(set("a", "1"), set("a", "1")), NOD));
        run(cases, "a branch does not see what the other writes", a, branches(set("a", "5"), sequence("{'type':'wait','ticks':3}", set("b", "{'expression':'a'}"))));
        run(cases, "branches in branches", a, sequence(branches(branches(set("a", "1"), GREET), sequence(set("b", "1"), NOD)), act("bow")));
        run(cases, "a failing branch ends the run", a, sequence(branches(sequence("{'type':'wait','ticks':2}", set("a", "{'expression':'a / 0'}")), sequence(GREET, "{'type':'wait','ticks':9}", GREET)), NOD));
        run(cases, "more branches than fibers", a, branches(GREET, NOD), map("limits", map("fibers", 2)));
        run(cases, "as many branches as fibers", a, branches(GREET, NOD), map("limits", map("fibers", 3)));
        run(cases, "a call in a branch keeps the depth", COUNT, "{'type':'call','routine':'other'}", routine("other", branches("{'type':'call','routine':'other'}")), map("limits", map("callDepth", 3)));
        run(cases, "a call for another player in a branch", "", sequence(branches("{'type':'call','routine':'other','player':'" + ALEX + "'}", NOD), GREET), routine("other", GREET), map("player", STEVE));
        run(cases, "branches of a call for another player", "", sequence("{'type':'call','routine':'other','player':'" + ALEX + "'}", GREET), routine("other", branches(GREET, NOD)), map("player", STEVE));
        run(cases, "a scoped variable written in a branch", "'visits':{'type':'integer','initial':0,'scope':'player','lifetime':'persistent'}", sequence(branches(sequence(set("visits", "4"), "{'type':'wait','ticks':5}"), saying("visits")), saying("visits")), map("player", STEVE));
        run(cases, "a loop in a branch with break", COUNT, branches("{'type':'repeat','count':3,'body':" + sequence(GREET, "{'type':'break'}") + "}", NOD));
    }

    private static void answers(PreviewCases cases) {
        run(cases, "an answer that takes its time", "", sequence(GREET, NOD), map("answers", map("sample:greet", List.of(map("ticks", 5)))));
        run(cases, "an answer for the variable", SEEN, sequence("{'type':'action','capability':'sample:greet','result':'seen'}", saying("seen.block")), map("answers", map("sample:greet", List.of(map("ticks", 0, "result", map("block", "stone", "at", List.of(1, 2.5)))))));
        run(cases, "an answer the variable cannot hold", COUNT, sequence("{'type':'action','capability':'sample:greet','result':'count'}", NOD), map("answers", map("sample:greet", List.of(map("ticks", 1)))));
        run(cases, "an answer in any variable", ANY, sequence("{'type':'action','capability':'sample:greet','result':'thing'}", saying("thing.ok")), map("answers", map("sample:greet", List.of(map("result", map("ok", true))))));
        for (String refusal : List.of("invalid", "not_found", "conflict", "unavailable", "busy", "cancelled", "failed", "timed_out"))
            run(cases, "an action refused as " + refusal, "", sequence(GREET, NOD), map("answers", map("sample:greet", List.of(map("ticks", 1, "refused", refusal, "code", "cannot-afford")))));
        run(cases, "a condition answered yes", "", asks("open", GREET, NOD));
        run(cases, "a condition answered no", "", asks("open", GREET, NOD), map("answers", map("sample:open", List.of(map("result", false)))));
        run(cases, "a condition answered late", "", sequence(asks("open", GREET, NOTHING), NOD), map("answers", map("sample:open", List.of(map("ticks", 3, "result", true)))));
        run(cases, "a condition refused", "", asks("open", GREET, NOD), map("answers", map("sample:open", List.of(map("refused", "invalid", "code", "no-triggering-player")))));
        run(cases, "an unknown action", "", sequence(GREET, act("gone"), NOD), map("missing", List.of("sample:gone")));
        run(cases, "an unknown condition", "", sequence(GREET, asks("gone", NOD, NOD)), map("missing", List.of("sample:gone")));
        run(cases, "a condition asked again in a loop", "", "{'type':'repeat','count':3,'body':" + asks("open", GREET, NOD) + "}", map("answers", map("sample:open", List.of(map("result", true), map("result", false), map("ticks", 2, "result", true)))));
        run(cases, "arguments from bindings, expressions and templates", COUNT + "," + WORD, "{'type':'action','capability':'sample:greet','arguments':{'text':null,'many':null,'deep':{'list':[1,null]},'half':null},"
                + "'templates':{'/text':'{{ word }}!'},'bindings':{'/many':{'variable':'count'}},'expressions':{'/deep/list/1':'count + 0.5','/half':'[count, word]'}}");
        run(cases, "arguments whose keys hold a slash and a tilde", COUNT, "{'type':'action','capability':'sample:greet','arguments':{'a/b':null,'c~d':null},'expressions':{'/a~1b':'1','/c~0d':'2'}}");
        run(cases, "an argument that fails", COUNT, "{'type':'action','capability':'sample:greet','arguments':{'text':null},'expressions':{'/text':'count / 0'}}");
        run(cases, "a player's percent sign in shown text", WORD, "{'type':'action','capability':'animus:say','arguments':{'text':null,'also':null,'list':null,'fixed':'5%'},'templates':{'/text':'100% {{ word }}'},'bindings':{'/also':{'variable':'word'}},'expressions':{'/list':'[word]'}}", map("set", map("word", "50% off"), "holes", map("animus:say", "plain")));
        run(cases, "a safe word in a command", WORD, "{'type':'action','capability':'animus:command','arguments':{'command':null},'templates':{'/command':'give {{ word }} bread 1'}}", map("holes", map("animus:command", "safe")));
        run(cases, "words in a command", WORD, "{'type':'action','capability':'animus:command','arguments':{'command':null},'templates':{'/command':'say {{ word }}'}}", map("set", map("word", "hi there"), "holes", map("animus:command", "safe")));
        run(cases, "words bound into a command", WORD, "{'type':'action','capability':'animus:command','arguments':{'command':null},'bindings':{'/command':{'variable':'word'}}}", map("set", map("word", "op Steve"), "holes", map("animus:command", "safe")));
        run(cases, "words bound into a command that takes them", WORD, "{'type':'action','capability':'animus:command','arguments':{'command':null},'bindings':{'/command':{'variable':'word'}}}", map("set", map("word", "op Steve"), "holes", map("animus:command", "raw")));
    }

    private static void state(PreviewCases cases) {
        String visits = "'visits':{'type':'integer','initial':1,'scope':'player','lifetime':'persistent'}", mood = "'mood':{'type':'string','initial':'calm','scope':'npc','lifetime':'persistent'}", town = "'town':{'type':'any','initial':[],'scope':'global','lifetime':'persistent'}", met = "'met':{'type':'boolean','initial':false,'scope':'relationship','lifetime':'persistent'}";
        String add = set("visits", "{'expression':'visits + 1'}");
        run(cases, "a player's variable without a player", visits, add);
        run(cases, "a player's variable the first time", visits, add, map("player", STEVE));
        run(cases, "a player's variable again", visits, add, map("player", STEVE, "stored", map("example:test/player:" + STEVE + "/visits", 41)));
        run(cases, "a stored value of another type", visits, add, map("player", STEVE, "stored", map("example:test/player:" + STEVE + "/visits", "many")));
        run(cases, "every scope keeps its own", visits + "," + mood + "," + town + "," + met, sequence(add, set("mood", "'glad'"), set("town", "[1]"), set("met", "true")), map("player", STEVE));
        run(cases, "two runs share a player's variable", visits, sequence("{'type':'wait','ticks':2}", add, "{'type':'wait','ticks':4}", saying("visits")), map("player", STEVE, "starts", List.of(0, 3)));
        run(cases, "a call for another player keeps the run's own variables", visits, "{'type':'call','routine':'other','player':'" + ALEX + "'}", routine("other", add), map("player", STEVE));
        run(cases, "flags read in expressions", COUNT + "," + WORD, sequence(set("count", "{'expression':\"flag('player', 'coins', 0) + flag('global', 'bonus', 1)\"}"), set("word", "{'expression':\"has_flag('npc', 'mood')\"}")),
                map("player", STEVE, "stored", map("animus:flags/example/player:" + STEVE + "/coins", 5, "animus:flags/example/global/bonus", 7)));
        run(cases, "a quest read in an expression", COUNT, set("count", "{'expression':\"quest('player', 'bread') + 1\"}"), map("player", STEVE, "stored", map("animus:quests/example/player:" + STEVE + "/bread", 2)));
        run(cases, "a quest that nobody began", COUNT, set("count", "{'expression':\"quest('player', 'bread') + 1\"}"), map("player", STEVE));
        run(cases, "a player's flag without a player", COUNT, set("count", "{'expression':\"flag('player', 'coins', 0)\"}"));
        run(cases, "flags follow the player of a call", COUNT, "{'type':'call','routine':'other','player':'" + ALEX + "'}", routine("other", set("count", "{'expression':\"flag('player', 'coins', 0)\"}")),
                map("player", STEVE, "stored", map("animus:flags/example/player:" + STEVE + "/coins", 5, "animus:flags/example/player:" + ALEX + "/coins", 9)));
        run(cases, "another pack's flag", COUNT, set("count", "{'expression':\"flag('global', 'coins', 3)\"}"), map("stored", map("animus:flags/other/global/coins", 5)));
    }

    private static void budgets(PreviewCases cases) {
        run(cases, "more steps than a run may take", "", "{'type':'repeat','count':128,'body':" + NOTHING + "}", map("limits", map("totalSteps", 9)));
        run(cases, "as many steps as a run may take", "", sequence(GREET, NOD), map("limits", map("totalSteps", 5)));
        run(cases, "one step too many", "", sequence(GREET, NOD), map("limits", map("totalSteps", 4)));
        run(cases, "a run past its time", "", "{'type':'wait','ticks':100}", map("limits", map("lifetimeTicks", 6)));
        run(cases, "a run past its time while it waits for an answer", "", GREET, map("limits", map("lifetimeTicks", 6), "answers", map("sample:greet", List.of(map("ticks", 50)))));
        run(cases, "a run that ends at its last tick", "", "{'type':'wait','ticks':4}", map("limits", map("lifetimeTicks", 6)));
        run(cases, "the usual step budget", "", "{'type':'repeat','count':128,'body':{'type':'repeat','count':128,'body':" + NOTHING + "}}");
        run(cases, "the usual time", "", "{'type':'wait','ticks':30000}");
        run(cases, "one answer at a time", "", branches(GREET, NOD, act("bow")), map("limits", map("inFlight", 1), "answers", map("sample:greet", List.of(map("ticks", 2)))));
        run(cases, "two steps a tick for three runs", "", sequence(GREET, NOD), map("limits", map("workPerTick", 2), "starts", List.of(0, 0, 0)));
        run(cases, "more runs than the server takes", "", sequence(GREET, "{'type':'wait','ticks':3}"), map("limits", map("executions", 2), "starts", List.of(0, 1, 2, 9)));
        run(cases, "a run that is stopped", "", sequence(GREET, "{'type':'wait','ticks':30}", NOD), map("stop", map("run", 0, "tick", 7, "reason", "despawn")));
        for (int stopped = 0; stopped < 2; stopped++)
            run(cases, "run " + stopped + " of two is stopped while both wait", "", sequence(GREET, NOD), map("starts", List.of(0, 1), "stop", map("run", stopped, "tick", 4, "reason", "despawn"), "answers", map("sample:greet", List.of(map("ticks", 9)))));
        run(cases, "a failing branch ends what the other asked for", "", branches(sequence("{'type':'wait','ticks':2}", NOD), GREET),
                map("answers", map("sample:greet", List.of(map("ticks", 9)), "sample:nod", List.of(map("refused", "failed", "code", "no-head")))));
        run(cases, "a stopped run's answer keeps its place until it comes", "", sequence(GREET, NOD), map("limits", map("inFlight", 1), "starts", List.of(0, 3), "stop", map("run", 0, "tick", 2, "reason", "despawn"), "answers", map("sample:greet", List.of(map("ticks", 8), map("ticks", 0)))));
    }

    private static String act(String name) { return "{'type':'action','capability':'sample:" + name + "'}"; }
    private static String saying(String expression) { return "{'type':'action','capability':'sample:tell','arguments':{'is':null},'expressions':{'/is':'" + expression + "'}}"; }
    private static String sequence(String... steps) { return "{'type':'sequence','steps':[" + String.join(",", steps) + "]}"; }
    private static String branches(String... steps) { return "{'type':'parallel','branches':[" + String.join(",", steps) + "]}"; }
    private static String set(String variable, String value) { return "{'type':'set','variable':'" + variable + "','value':" + value + "}"; }
    private static String when(String expression, String then, String otherwise) { return "{'type':'condition','expression':\"" + expression + "\",'then':" + then + ",'else':" + otherwise + "}"; }
    private static String asks(String name, String then, String otherwise) { return "{'type':'condition','capability':'sample:" + name + "','then':" + then + ",'else':" + otherwise + "}"; }

    /** The routines beside main. */
    private record Routines(Map<String, String> nodes) {}
    private static Routines routine(String name, String node) { return new Routines(Map.of(name, node)); }

    private static void run(PreviewCases cases, String name, String variables, String main) { run(cases, name, variables, main, new Routines(Map.of()), Map.of()); }
    private static void run(PreviewCases cases, String name, String variables, String main, Map<String, Object> settings) { run(cases, name, variables, main, new Routines(Map.of()), settings); }
    private static void run(PreviewCases cases, String name, String variables, String main, Routines routines) { run(cases, name, variables, main, routines, Map.of()); }

    @SuppressWarnings("unchecked")
    private static void run(PreviewCases cases, String name, String variables, String main, Routines routines, Map<String, Object> settings) {
        JsonObject declared = json("{" + variables + "}");
        ((Map<String, Object>) settings.getOrDefault("set", Map.of())).forEach((String variable, Object value) -> declared.getAsJsonObject(variable).add("initial", PreviewCases.json(value)));
        JsonObject all = new JsonObject();
        all.add("main", json(main));
        routines.nodes().forEach((String routine, String node) -> all.add(routine, json(node)));
        JsonObject behavior = new JsonObject();
        behavior.addProperty("schemaVersion", 1);
        behavior.addProperty("id", "example:test");
        behavior.addProperty("entry", "main");
        behavior.add("variables", declared);
        behavior.add("routines", all);
        Map<String, Object> in = map("behavior", behavior);
        settings.forEach((String key, Object value) -> { if (!key.equals("set")) in.put(key, value); });
        cases.add(name, in, (Object) new Stage(behavior, settings).play());
    }

    private static JsonObject json(String text) { return JsonParser.parseString(text).getAsJsonObject(); }

    /** One engine with the case's answers, played until every run has ended. */
    private static final class Stage implements BehaviorInvoker {
        private final BehaviorProgram program;
        private final Map<String, Object> settings;
        private final PreviewMemory memory;
        private final BehaviorEngine engine;
        private final Map<String, Deque<Map<String, Object>>> answers = new HashMap<>();
        private final List<Late> late = new ArrayList<>();
        private final List<Object> calls = new ArrayList<>();
        private final Map<UUID, Long> ended = new HashMap<>();
        private record Late(long tick, Runnable tell) {}

        @SuppressWarnings("unchecked")
        Stage(JsonObject behavior, Map<String, Object> settings) {
            this.settings = settings;
            BehaviorCompiler.Result compiled = BehaviorCompiler.compile(behavior.toString());
            program = compiled.program().orElseThrow(() -> new IllegalStateException(compiled.diagnostics() + " in " + behavior));
            Map<String, Object> given = part("limits");
            Limits usual = Limits.defaults();
            Limits limits = new Limits(of(given, "executions", usual.executions()), of(given, "fibers", usual.fibers()), of(given, "inFlight", usual.inFlight()), of(given, "workPerTick", usual.workPerTick()),
                    of(given, "totalSteps", usual.totalSteps()), of(given, "lifetimeTicks", usual.lifetimeTicks()), of(given, "callDepth", usual.callDepth()), 256, 256);
            memory = new PreviewMemory(part("stored"));
            part("answers").forEach((String capability, Object list) -> answers.put(capability, new ArrayDeque<>((List<Map<String, Object>>) list)));
            List<Double> draws = (List<Double>) settings.getOrDefault("draws", List.of());
            engine = new BehaviorEngine(limits, this, (Report report) -> ended.put(report.id(), now()), memory, BehaviorFacts.NONE, new ListedRandom(draws.toArray(Double[]::new)));
        }

        private long now() { return engine.status().tick(); }
        private static int of(Map<String, Object> given, String key, int usual) { return given.get(key) instanceof Integer number ? number : usual; }
        @SuppressWarnings("unchecked")
        private Map<String, Object> part(String key) { return (Map<String, Object>) settings.getOrDefault(key, Map.of()); }

        @SuppressWarnings("unchecked")
        Map<String, Object> play() {
            Optional<UUID> player = Optional.ofNullable((String) settings.get("player")).map(UUID::fromString);
            Context context = new Context(new NpcHandle(UUID.fromString(GUIDE)), player, false, () -> true, (Map<String, Object>) settings.getOrDefault("context", Map.of()));
            List<Integer> starts = (List<Integer>) settings.getOrDefault("starts", List.of(0));
            Map<String, Object> stop = part("stop");
            List<Outcome<UUID>> runs = new ArrayList<>();
            while (now() <= LAST && (runs.size() < starts.size() || engine.status().activeExecutions() > 0)) {
                while (runs.size() < starts.size() && starts.get(runs.size()) <= now()) runs.add(engine.start(program, context));
                if (stop.get("tick") instanceof Integer at && at == now()) engine.cancel(runs.get((Integer) stop.get("run")).value().orElseThrow(), (String) stop.get("reason"));
                late.removeIf((Late answer) -> { if (answer.tick > now() + 1) return false; answer.tell.run(); return true; });
                engine.tick();
            }
            List<Object> ends = new ArrayList<>();
            for (Outcome<UUID> run : runs) ends.add(end(run));
            return map("calls", calls, "ends", ends, "stored", memory.json());
        }

        private Object end(Outcome<UUID> run) {
            if (run.value().isEmpty()) return map("refused", run.diagnostics().getFirst().code());
            Report report = engine.inspect(run.value().orElseThrow()).orElseThrow();
            if (report.state() == State.RUNNING) throw new IllegalStateException("The run does not end");
            Map<String, Object> variables = new TreeMap<>();
            report.variables().forEach((String name, Value value) -> variables.put(name, BehaviorValues.json(value)));
            List<String> trace = new ArrayList<>();
            for (BehaviorEngine.Trace line : report.trace()) if (!line.path().equals("$")) trace.add(line.tick() + " " + line.path().replace("$.routines.", "") + " " + line.event());
            return map("tick", ended.get(report.id()), "state", report.state(), "reason", cut(report.reason()), "steps", report.steps(), "variables", variables.isEmpty() ? null : variables,
                    "trace", trace.subList(Math.max(0, trace.size() - TRACED), trace.size()));
        }
        /** The words of an evaluation error are the plugin's own. */
        private static String cut(String reason) { return reason.replaceAll("^(expression-failed|arguments-invalid):([^:]*):.*", "$1:$2"); }

        @SuppressWarnings("unchecked")
        @Override public boolean available(Capabilities.Key capability, Capabilities.Kind kind) { return !((List<String>) settings.getOrDefault("missing", List.of())).contains(capability.toString()); }
        @Override public ArgumentTemplate.Holes holes(Capabilities.Key capability, String behavior) {
            return part("holes").get(capability.toString()) instanceof String word ? ArgumentTemplate.Holes.valueOf(word.toUpperCase(java.util.Locale.ROOT)) : ArgumentTemplate.Holes.RAW;
        }
        @Override public Call<String> action(Invocation invocation) {
            return answer(invocation, (Map<String, Object> answer) -> Outcome.ok(PreviewCases.json(answer.getOrDefault("result", Map.of())).toString()));
        }
        @Override public Call<Boolean> condition(Invocation invocation) { return answer(invocation, (Map<String, Object> answer) -> Outcome.ok((Boolean) answer.getOrDefault("result", true))); }

        private <T> Call<T> answer(Invocation invocation, java.util.function.Function<Map<String, Object>, Outcome<T>> read) {
            String capability = invocation.capability().toString();
            calls.add(map("tick", now(), "capability", capability, "arguments", invocation.argumentsJson().equals("{}") ? null : JsonParser.parseString(invocation.argumentsJson()),
                    "player", invocation.player().map(UUID::toString).orElse(null), "npc", invocation.npc().uuid().toString().equals(GUIDE) ? null : invocation.npc().uuid()));
            Deque<Map<String, Object>> list = answers.get(capability);
            Map<String, Object> answer = list == null ? Map.of() : list.size() > 1 ? list.removeFirst() : list.getFirst();
            Outcome<T> told = answer.get("refused") instanceof String status ? Outcome.rejected(Outcome.Status.valueOf(status.toUpperCase(java.util.Locale.ROOT)), (String) answer.get("code"), "refused") : read.apply(answer);
            CompletableFuture<Outcome<T>> result = new CompletableFuture<>();
            late.add(new Late(now() + 1 + of(answer, "ticks", 0), () -> result.complete(told)));
            return new Call<>(result, () -> calls.add(map("tick", now(), "capability", capability, "dropped", true)), result::isDone);
        }
    }
}

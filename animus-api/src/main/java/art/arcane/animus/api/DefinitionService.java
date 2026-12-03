package art.arcane.animus.api;

import java.util.*;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CompletionStage;

/**
 * Reads and full-document replacement of saved and temporary NPC definitions. Every method may be called from any thread
 * and returns at once; work runs on Animus's file queue and each stage completes on an Animus worker thread, which owns no
 * player, entity or block. Refusals come back as an {@link Outcome} with the statuses {@link NpcService} describes.
 */
public interface DefinitionService {
    /** Most NPCs one {@link #list} page holds. @since 1.2 */
    int PAGE_SIZE = 100;

    /**
     * One NPC as a list shows it. {@code group} is its folder below {@code npcs/}, such as {@code world/town}, and is
     * empty for a file directly in {@code npcs/}.
     *
     * @param npc NPC identity
     * @param id NPC id
     * @param group folder of the NPC's file
     * @param spawned whether the definition asks for the NPC to be active
     * @since 1.2
     */
    record Summary(NpcHandle npc, String id, String group, boolean spawned) {
        /** Refuses a null handle and a malformed id or folder. */
        public Summary { Objects.requireNonNull(npc); ApiText.id(id); ApiText.group(group); }
    }
    /**
     * One page of NPCs in id order.
     *
     * @param npcs NPCs on this page, at most {@link #PAGE_SIZE}
     * @param page page number, from 1
     * @param pages number of pages, at least 1
     * @param total NPCs across all pages
     * @since 1.2
     */
    record Page(List<Summary> npcs, int page, int pages, int total) {
        /** Refuses more than {@link #PAGE_SIZE} NPCs and impossible page numbers. */
        public Page {
            npcs = List.copyOf(npcs);
            if (npcs.size() > PAGE_SIZE || page < 1 || pages < 1 || total < npcs.size()) throw new IllegalArgumentException("Invalid page");
        }
    }

    /**
     * The NPC's definition as saved, or as held in memory for a temporary NPC, with the revision token an edit must carry.
     * NOT_FOUND when no NPC has this handle.
     *
     * @param npc the NPC
     * @return its definition
     */
    CompletionStage<Outcome<DefinitionSnapshot>> find(NpcHandle npc);

    /**
     * Checks a replacement without saving it: the token must still be current (CONFLICT otherwise), the JSON must be a
     * valid definition with the same UUID, id and folder (INVALID otherwise, with one diagnostic per problem), and a spawned
     * NPC whose body would change must be able to go live where it stands.
     *
     * @param edit the replacement and the token it was based on
     * @return OK with an empty list when {@link #apply} would accept it
     */
    CompletionStage<Outcome<List<Diagnostic>>> validate(DefinitionEdit edit);

    /**
     * Checks the replacement as {@link #validate} does and saves it in one step on the file queue, so an edit made since the
     * token was read answers CONFLICT instead of being overwritten. Registered {@link NpcModules.Module#validate} checks run
     * before the save. A live NPC shows the new definition at once; a change to plugin module data alone leaves the body as
     * it is.
     *
     * @param edit the replacement and the token it was based on
     * @return the saved definition with its new token
     */
    CompletionStage<Outcome<DefinitionSnapshot>> apply(DefinitionEdit edit);

    /**
     * The NPC with this id, such as {@code guard}. NOT_FOUND when none has it and INVALID for a malformed id.
     *
     * @param id NPC id
     * @return the NPC's handle
     * @since 1.2
     */
    default CompletionStage<Outcome<NpcHandle>> resolve(String id) { return CompletableFuture.completedFuture(unsupported()); }

    /**
     * One page of NPCs in id order, of every folder or only of {@code group} (not its subfolders). A page past the last
     * is empty; INVALID for a page below 1 or a malformed group.
     *
     * @param group folder to list, or empty for every NPC
     * @param page page number, from 1
     * @return the page
     * @since 1.2
     */
    default CompletionStage<Outcome<Page>> list(Optional<String> group, int page) { return CompletableFuture.completedFuture(unsupported()); }

    /**
     * NPCs whose display name equals {@code name}, ignoring case and colour codes, in id order: at most {@link #PAGE_SIZE},
     * and an empty list when none match. INVALID for a null or blank name. An engine older than 1.4 answers UNAVAILABLE.
     *
     * @param name display name, such as {@code &6Guard} or {@code guard}
     * @return the matching NPCs
     * @since 1.4
     */
    default CompletionStage<Outcome<List<Summary>>> byName(String name) { return CompletableFuture.completedFuture(unsupported()); }

    private static <T> Outcome<T> unsupported() { return Outcome.rejected(Outcome.Status.UNAVAILABLE, "unsupported", "This engine does not offer this lookup"); }
}

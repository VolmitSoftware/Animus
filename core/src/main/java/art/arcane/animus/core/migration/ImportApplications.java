package art.arcane.animus.core.migration;

import art.arcane.animus.core.npc.NpcDefinition;
import art.arcane.animus.core.npc.DefinitionBatch;
import art.arcane.animus.core.storage.*;
import com.google.gson.*;
import java.io.IOException;
import java.nio.file.Path;
import java.util.*;

/**
 * Explicit content-addressed application previews with optimistic apply and ordinary rollback.
 * Call from the shared serial mutation lane; applying and reloading the live repository are one lane job.
 */
public final class ImportApplications {
    public record Preview(String importId,String applicationId,Path report,int records,int replacements,String mode) {}
    private record Existing(NpcDefinition definition,String hash) {}
    /**
     * {@code extras} are the skins, generated behaviors and factored groups: written when missing, refused when present with other content.
     * {@code skipped} are the ids of staged NPCs that do not validate, which are left out.
     */
    private record Bundle(String reportHash,List<NpcDefinition> definitions,Map<String,String> extras,Set<String> skipped) {}
    /** Commits one part of an install: lists a transaction id, then runs the part under it, as {@link ImportJournal#commit} does. */
    @FunctionalInterface interface Parts { String commit(ImportJournal.Step part) throws IOException; }
    private static final String OBJECTS="import-applications";
    /** The most documents one import may stage; an apply splits them into transactions under the store's 10000 entries. */
    private static final int MAX_DOCUMENTS=100_000, TRANSACTION_ENTRIES=10_000;
    private static final class LoadBudget {
        private long bytes;
        void charge(String text) throws IOException { charge(text==null?0:text.getBytes(java.nio.charset.StandardCharsets.UTF_8).length); }
        void charge(long additional) throws IOException {
            bytes+=additional;
            if(bytes>64L*1024*1024)throw new IOException("Application input/projection exceeds 64 MiB; use a smaller reviewed batch");
        }
    }

    public static Preview stage(DocumentStore store,String importId,String mode,String label) throws IOException {
        ImportProjection.Mode selected;
        try { selected=ImportProjection.Mode.valueOf(Objects.requireNonNull(mode).toUpperCase(Locale.ROOT)); }
        catch(IllegalArgumentException | NullPointerException invalid) { throw new IOException("Expected import mode reject, replace or duplicate",invalid); }
        return stage(store,importId,selected,label);
    }

    static Preview stage(DocumentStore store,String importId,ImportProjection.Mode mode,String label) throws IOException {
        LoadBudget budget=new LoadBudget();
        Bundle bundle=bundle(store,importId,budget);
        Map<String,Existing> existing=active(store,budget);
        var projection=ImportProjection.project(importId,bundle.definitions(),existing.values().stream().map(Existing::definition).toList(),mode,label,bundle.skipped());
        JsonObject documents=new JsonObject();
        long candidateReadBytes=0;
        // Immutable objects are harmless before publication; failed staging never changes active definitions.
        for(NpcDefinition npc:projection.definitions()) {
            Existing prior=existing.get(npc.path());
            String content=npc.serialize();budget.charge(content);
            SavedCandidate saved=saveCandidate(store,content);candidateReadBytes+=saved.readBytes();
            add(documents,npc.path(),prior==null?"missing":prior.hash(),saved.hash());
        }
        for(var skin:bundle.extras().entrySet()) {
            String before=store.read(skin.getKey());budget.charge(before);
            if(before!=null && !before.equals(skin.getValue()))throw new IOException((skin.getKey().startsWith("skins/")?"Skin":skin.getKey().startsWith("groups/")?"Group":skin.getKey().startsWith("shops/")?"Shop":"Behavior")+" collision: "+skin.getKey()+" exists with other content");
            SavedCandidate saved=saveCandidate(store,skin.getValue());candidateReadBytes+=saved.readBytes();
            add(documents,skin.getKey(),JsonDocuments.hash(before),saved.hash());
        }
        JsonObject plan=new JsonObject();plan.addProperty("schemaVersion",1);plan.addProperty("importId",importId);
        plan.addProperty("sourceReportSha256",bundle.reportHash());plan.addProperty("mode",mode.name());
        if(label!=null)plan.addProperty("copyLabel",label);
        plan.addProperty("records",projection.definitions().size());plan.addProperty("replacements",projection.replacedPaths().size());
        plan.addProperty("notice","Explicit application installs the NPCs as converted. Replacement overwrites reviewed target definitions; rollback refuses subsequent edits. Unknown preserved references still require integration review.");
        plan.add("documents",documents);
        JsonObject mapping=new JsonObject();projection.identities().entrySet().stream().sorted(Map.Entry.comparingByKey()).forEach(e->mapping.addProperty(e.getKey().toString(),e.getValue().toString()));plan.add("uuidMap",mapping);
        String content=JsonDocuments.write(plan), id=JsonDocuments.hash(content), path=planPath(importId,id);
        // Reserve the candidate-object and plan reads that apply performs in addition to this projection.
        // Existing-skin preflight bytes make this conservative, never less strict than unchanged apply.
        budget.charge(candidateReadBytes);budget.charge(content);
        String prior=store.read(path);
        if(prior!=null && !prior.equals(content))throw new IOException("Application preview hash mismatch");
        if(prior==null)store.commit(List.of(new DocumentStore.Change(path,"missing",content)));
        return new Preview(importId,id,store.resolve(path),projection.definitions().size(),projection.replacedPaths().size(),mode.name().toLowerCase(Locale.ROOT));
    }

    /** Installs the application in one transaction; {@code already-applied} when its receipt says it is installed. */
    public static String apply(DocumentStore store,String importId,String applicationId) throws IOException {
        Installed installed=install(store,importId,applicationId,(ImportJournal.Step part)->part.commit(UUID.randomUUID().toString()),true);
        return installed.repeated()?"already-applied":installed.transactions().getFirst();
    }

    /**
     * Installs the application in as many transactions as its entries need, each listed by {@code parts} before it commits,
     * and returns the ones it committed, oldest first. An install cut off between parts is finished by applying again. When
     * the receipt says it is installed, returns the transaction that wrote the receipt, so a retried apply records the real id.
     */
    static List<String> apply(DocumentStore store,String importId,String applicationId,Parts parts) throws IOException {
        Installed installed=install(store,importId,applicationId,parts,false);
        if(!installed.repeated())return installed.transactions();
        String recorded=installed.transactions().getFirst();
        if(recorded==null)throw new IOException("Application "+applicationId.substring(0,12)+" was installed by an older Animus that did not record its transaction; stage a new preview");
        return List.of(parts.commit((String ignored)->recorded));
    }

    /** What installing the application writes, by path, read from its staged objects; nothing is installed. */
    public static Map<String,String> documents(DocumentStore store,String importId,String applicationId) throws IOException {
        LoadBudget budget=new LoadBudget();
        return candidates(store,plan(store,importId,applicationId,budget),budget);
    }

    /** {@code transactions} holds the receipt's recorded transaction, possibly null, when {@code repeated}. */
    private record Installed(List<String> transactions,boolean repeated) {}
    /** One transaction of an install: definitions with their expected hashes, then the other documents it writes. */
    private record Part(List<NpcDefinition> definitions,Map<String,String> expected,List<DocumentStore.Change> changes) {}

    private static Installed install(DocumentStore store,String importId,String applicationId,Parts parts,boolean single) throws IOException {
        LoadBudget budget=new LoadBudget();
        JsonObject plan=plan(store,importId,applicationId,budget);
        String receiptPath=receiptPath(importId,applicationId), receipt=store.read(receiptPath);
        JsonObject manifest=object(plan,"documents");
        if(receipt==null && single && entries(manifest)>TRANSACTION_ENTRIES)throw new IOException("Application exceeds 10000 transaction entries including checkpoints and receipt");
        Map<String,String> candidates=candidates(store,plan,budget);
        if(receipt!=null) {
            JsonObject data=JsonDocuments.object(receipt);
            if(!string(data,"importId").equals(importId) || !string(data,"applicationId").equals(applicationId)
                    || !string(data,"state").equals("installed"))throw new IOException("Invalid application receipt");
            for(var candidate:candidates.entrySet())if(!Objects.equals(store.read(candidate.getKey()),candidate.getValue()))
                throw new IOException("Already-applied application has changed or missing output: "+candidate.getKey());
            JsonElement recorded=data.get("transaction");
            List<String> transactions=new ArrayList<>();
            transactions.add(recorded!=null && recorded.isJsonPrimitive()?recorded.getAsString():null);
            return new Installed(transactions,true);
        }
        // A document an earlier run already wrote holds its candidate; every other one must still be as staged.
        Map<String,String> expectedHashes=new HashMap<>();Set<String> written=new HashSet<>();
        for(var candidate:candidates.entrySet()) {
            String beforeHash=string(object(manifest,candidate.getKey()),"expectedHash"), current=store.hash(candidate.getKey());
            if(beforeHash.equals(current))expectedHashes.put(candidate.getKey(),beforeHash);
            else if(current.equals(JsonDocuments.hash(candidate.getValue())))written.add(candidate.getKey());
            else throw new IOException("Conflict: "+candidate.getKey()+"; stage a new application preview");
        }
        Bundle source=bundle(store,importId,budget);
        if(!source.reportHash().equals(string(plan,"sourceReportSha256")))throw new IOException("Source import report changed; stage a new application preview");
        Map<String,Existing> current=active(store,budget);
        ImportProjection.Mode mode;
        try {mode=ImportProjection.Mode.valueOf(string(plan,"mode"));}
        catch(IllegalArgumentException invalid){throw new IOException("Invalid application mode",invalid);}
        Map<String,NpcDefinition> definitions=new TreeMap<>();
        int records;
        if(written.isEmpty()) {
            String label=plan.has("copyLabel")?string(plan,"copyLabel"):null;
            // Recompute against current identities. A new UUID/ID collision outside the edited paths must also reject apply.
            var projected=ImportProjection.project(importId,source.definitions(),current.values().stream().map(Existing::definition).toList(),mode,label,source.skipped());
            Map<String,String> expected=new TreeMap<>(source.extras());
            for(NpcDefinition definition:projected.definitions()){String content=definition.serialize();budget.charge(content);expected.put(definition.path(),content);definitions.put(definition.path(),definition);}
            if(!expected.equals(candidates))throw new IOException("Application no longer matches current definitions; stage a new preview");
            if(integer(plan,"records")!=projected.definitions().size() || integer(plan,"replacements")!=projected.replacedPaths().size())
                throw new IOException("Application counts changed");
            records=projected.definitions().size();
        } else {
            // The projection cannot run again over its own output, so the rest is checked for identities taken since.
            Map<String,String> owners=new HashMap<>();
            for(Existing existing:current.values()){owners.put(existing.definition().id(),existing.definition().path());owners.put(existing.definition().uuid().toString(),existing.definition().path());}
            records=0;
            for(var candidate:candidates.entrySet()) {
                if(!candidate.getKey().startsWith("npcs/"))continue;
                records++;
                if(written.contains(candidate.getKey()))continue;
                NpcDefinition definition=NpcDefinition.parse(candidate.getValue());
                for(String identity:List.of(definition.id(),definition.uuid().toString()))
                    if(owners.containsKey(identity) && !owners.get(identity).equals(definition.path()))throw new IOException("NPC identity collides at another path: "+definition.id());
                definitions.put(definition.path(),definition);
            }
        }
        List<Part> split=new ArrayList<>();
        Part part=new Part(new ArrayList<>(),new HashMap<>(),new ArrayList<>());int used=1;
        for(var candidate:candidates.entrySet()) {
            String path=candidate.getKey();
            // Existing content-addressed skin files are validated above, as in the default importer.
            // Avoid duplicating unchanged payloads in the bounded rollback journal.
            if(path.startsWith("npcs/") || written.contains(path) || !"missing".equals(expectedHashes.get(path)))continue;
            if(used+1>TRANSACTION_ENTRIES){split.add(part);part=new Part(new ArrayList<>(),new HashMap<>(),new ArrayList<>());used=1;}
            part.changes().add(new DocumentStore.Change(path,"missing",candidate.getValue()));used++;
        }
        for(NpcDefinition definition:definitions.values()) {
            if(used+2>TRANSACTION_ENTRIES){split.add(part);part=new Part(new ArrayList<>(),new HashMap<>(),new ArrayList<>());used=1;}
            part.definitions().add(definition);part.expected().put(definition.path(),expectedHashes.get(definition.path()));used+=2;
        }
        split.add(part);
        List<String> transactions=new ArrayList<>();
        for(int index=0;index<split.size();index++) {
            Part next=split.get(index);boolean last=index==split.size()-1;int installed=records;
            transactions.add(parts.commit((String transaction)->{
                List<DocumentStore.Change> changes=new ArrayList<>(next.changes());
                if(last) {
                    JsonObject done=new JsonObject();done.addProperty("schemaVersion",1);done.addProperty("importId",importId);
                    done.addProperty("applicationId",applicationId);done.addProperty("state","installed");
                    done.addProperty("records",installed);done.addProperty("mode",mode.name());
                    done.addProperty("transaction",transaction);
                    changes.add(new DocumentStore.Change(receiptPath,"missing",JsonDocuments.write(done)));
                }
                return DefinitionBatch.commit(store,transaction,next.definitions(),next.expected(),changes);
            }));
        }
        return new Installed(transactions,false);
    }

    /** The transaction entries the manifest needs in one transaction: two per NPC, one per missing extra, one receipt. */
    private static long entries(JsonObject manifest) throws IOException {
        long entries=1;
        for(var entry:manifest.entrySet())entries+=entry.getKey().startsWith("npcs/")?2:string(object(manifest,entry.getKey()),"expectedHash").equals("missing")?1:0;
        return entries;
    }

    private static JsonObject plan(DocumentStore store,String importId,String applicationId,LoadBudget budget) throws IOException {
        String raw=store.read(planPath(importId,applicationId));budget.charge(raw);
        if(raw==null || !JsonDocuments.hash(raw).equals(applicationId))throw new IOException("Application preview missing or changed");
        JsonObject plan=JsonDocuments.object(raw);
        if(integer(plan,"schemaVersion")!=1 || !string(plan,"importId").equals(importId))throw new IOException("Invalid application preview identity/schema");
        return plan;
    }
    private static Map<String,String> candidates(DocumentStore store,JsonObject plan,LoadBudget budget) throws IOException {
        JsonObject documents=object(plan,"documents");
        if(documents.isEmpty() || documents.size()>MAX_DOCUMENTS)throw new IOException("Application requires 1.."+MAX_DOCUMENTS+" documents");
        Map<String,String> result=new TreeMap<>();
        for(var entry:documents.entrySet()) {
            String path=entry.getKey();
            if(!NpcPaths.file(path) && !path.matches("skins/[a-f0-9]{64}\\.json") && !path.matches(CitizensImporter.BEHAVIOR_PATH) && !path.matches(CitizensShops.PATH) && !path.matches(GroupFactoring.GROUP_PATH))throw new IOException("Invalid application target: "+path);
            JsonObject descriptor=object(documents,path);String hash=string(descriptor,"objectHash"), before=string(descriptor,"expectedHash");
            if(!before.equals("missing") && !before.matches("[a-f0-9]{64}"))throw new IOException("Invalid expected hash: "+path);
            String encoded=store.immutableJson(OBJECTS,hash);budget.charge(encoded);
            JsonObject saved=JsonDocuments.object(encoded);
            if(integer(saved,"schemaVersion")!=1)throw new IOException("Unsupported candidate object schema");
            String value=string(saved,"document");budget.charge(value);
            if(path.startsWith("npcs/")) {
                NpcDefinition npc=NpcDefinition.parse(value);if(!npc.path().equals(path))throw new IOException("Application NPC path mismatch");
            } else if(path.startsWith("skins/") && !path.equals("skins/"+JsonDocuments.hash(value)+".json"))throw new IOException("Application skin hash mismatch");
            result.put(path,value);
        }
        return result;
    }
    private static Map<String,Existing> active(DocumentStore store,LoadBudget budget) throws IOException {
        Map<String,Existing> definitions=new LinkedHashMap<>();Set<String> ids=new HashSet<>();Set<UUID> uuids=new HashSet<>();
        Path directory=store.resolve("npcs");
        for(Path path:JsonDocumentTree.strictFiles(directory,NpcPaths.TREE_DEPTH)) {
            String raw=JsonDocuments.read(path);budget.charge(raw);
            NpcDefinition npc=NpcDefinition.read("npcs/"+directory.relativize(path).toString().replace('\\','/'),raw);
            if(!ids.add(npc.id()) || !uuids.add(npc.uuid()))throw new IOException("Existing NPC identity collision: "+path);
            definitions.put(npc.path(),new Existing(npc,JsonDocuments.hash(raw)));
        }
        return definitions;
    }
    private static Bundle bundle(DocumentStore store,String importId,LoadBudget budget) throws IOException {
        requireId(importId);String prefix="imports/"+importId+"/";
        var preview=new CitizensImporter().readPreview(store.resolve("imports/"+importId),importId);
        String report=store.read(prefix+"report.json");budget.charge(report);JsonObject summary=preview.summary();
        if(integer(summary,"schemaVersion")!=1 || preview.valid()==0)throw new IOException("No record of the import converts; see imports/"+importId+"/report.json");
        JsonObject documents=object(summary,"documents"), ids=object(summary,"idMap");
        if(documents.size()!=preview.records()+preview.skins()+preview.behaviors()+preview.groups()+preview.shops() || documents.size()>MAX_DOCUMENTS)throw new IOException("Invalid or oversized import manifest");
        Set<String> skipped=CitizensImporter.skippedIds(summary);
        List<NpcDefinition> definitions=new ArrayList<>();Map<String,String> skins=new TreeMap<>(), behaviors=new TreeMap<>(), groups=new TreeMap<>(), shops=new TreeMap<>();Set<String> required=new HashSet<>();
        for(var entry:documents.entrySet()) {
            String path=entry.getKey();
            if(!path.matches(CitizensImporter.BUNDLE_PATH))throw new IOException("Invalid bundle path: "+path);
            if(CitizensImporter.skipped(path,skipped))continue;
            String value=store.read(prefix+path);budget.charge(value);
            if(value==null || !JsonDocuments.hash(value).equals(string(documents,path)))throw new IOException("Preview changed: "+path);
            CitizensImporter.requireCurrent(importId,path,value);
            if(path.startsWith("npcs/")) {
                NpcDefinition npc=NpcDefinition.parse(value);JsonObject data=npc.json();
                if(!npc.path().equals(path))throw new IOException("Bundle NPC path mismatch");
                int oldId=ModuleImports.sourceNumber(object(data,"migration"));
                if(!npc.uuid().toString().equals(string(ids,Integer.toString(oldId))))throw new IOException("Import identity map mismatch");
                if(data.has("skin"))required.add("skins/"+string(data,"skin")+".json");definitions.add(npc);
            } else if(path.startsWith("behaviors/")) behaviors.put(path,value);
            else if(path.startsWith("shops/")) shops.put(path,value);
            else if(path.startsWith("groups/")) {
                if(art.arcane.animus.core.npc.GroupDocument.parse(path.substring(7,path.length()-5),value).group().isEmpty())throw new IOException("Invalid factored group: "+path);
                groups.put(path,value);
            }
            else {
                if(!path.equals("skins/"+JsonDocuments.hash(value)+".json"))throw new IOException("Skin hash mismatch");
                skins.put(path,value);
            }
        }
        if(definitions.size()!=preview.valid() || skins.size()!=preview.skins() || behaviors.size()!=preview.behaviors() || groups.size()!=preview.groups() || shops.size()!=preview.shops() || !skins.keySet().containsAll(required))throw new IOException("Incomplete import bundle");
        Map<String,String> extras=new TreeMap<>(skins);extras.putAll(behaviors);extras.putAll(groups);extras.putAll(shops);
        return new Bundle(JsonDocuments.hash(report),List.copyOf(definitions),Map.copyOf(extras),Set.copyOf(skipped));
    }
    private record SavedCandidate(String hash,long readBytes) {}
    private static SavedCandidate saveCandidate(DocumentStore store,String content) throws IOException {
        JsonObject saved=new JsonObject();saved.addProperty("schemaVersion",1);saved.addProperty("document",content);
        String encoded=JsonDocuments.write(saved);
        return new SavedCandidate(store.putImmutableJson(OBJECTS,encoded),
                (long)encoded.getBytes(java.nio.charset.StandardCharsets.UTF_8).length+content.getBytes(java.nio.charset.StandardCharsets.UTF_8).length);
    }
    private static void add(JsonObject manifest,String path,String before,String hash){JsonObject entry=new JsonObject();entry.addProperty("expectedHash",before);entry.addProperty("objectHash",hash);manifest.add(path,entry);}
    private static String planPath(String importId,String applicationId) throws IOException {requireId(importId);requireId(applicationId);return "imports/"+importId+"/applications/"+applicationId+"/plan.json";}
    private static String receiptPath(String importId,String applicationId) throws IOException {return planPath(importId,applicationId).replace("/plan.json","/receipt.json");}
    private static void requireId(String id) throws IOException {if(id==null || !id.matches("[a-f0-9]{64}"))throw new IOException("Invalid import/application ID");}
    private static JsonObject object(JsonObject parent,String key) throws IOException {JsonElement value=parent.get(key);if(value==null || !value.isJsonObject())throw new IOException("Expected object: "+key);return value.getAsJsonObject();}
    private static String string(JsonObject parent,String key) throws IOException {JsonElement value=parent.get(key);if(value==null || !value.isJsonPrimitive() || !value.getAsJsonPrimitive().isString())throw new IOException("Expected string: "+key);return value.getAsString();}
    private static int integer(JsonObject parent,String key) throws IOException {
        JsonElement value=parent.get(key);try {if(value==null || !value.isJsonPrimitive() || !value.getAsJsonPrimitive().isNumber())throw new ArithmeticException();return value.getAsBigDecimal().intValueExact();}
        catch(ArithmeticException | NumberFormatException error){throw new IOException("Expected exact integer: "+key,error);}
    }
}

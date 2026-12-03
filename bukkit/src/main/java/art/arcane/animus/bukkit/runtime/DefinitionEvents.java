package art.arcane.animus.bukkit.runtime;

import art.arcane.animus.bukkit.event.VirtualNpcChangeEvent;
import art.arcane.animus.bukkit.event.VirtualNpcCreateEvent;
import art.arcane.animus.bukkit.event.VirtualNpcRemoveEvent;
import art.arcane.animus.core.api.NpcApi;
import art.arcane.animus.core.npc.NpcDefinition;
import java.util.Objects;
import org.bukkit.plugin.PluginManager;

/** Raises the public definition events, on the global owner where the NPC service announces them. */
public final class DefinitionEvents implements NpcApi.DefinitionObserver {
    private final PluginManager plugins;

    public DefinitionEvents(PluginManager plugins) { this.plugins = Objects.requireNonNull(plugins); }

    @Override public void created(NpcDefinition definition) { plugins.callEvent(new VirtualNpcCreateEvent(definition.uuid(), definition.id())); }
    @Override public void removed(NpcDefinition definition) { plugins.callEvent(new VirtualNpcRemoveEvent(definition.uuid(), definition.id())); }
    @Override public void changed(NpcDefinition before, NpcDefinition after) { plugins.callEvent(new VirtualNpcChangeEvent(after.uuid(), after.id())); }
}

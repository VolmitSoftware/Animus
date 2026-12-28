import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/editor_scope.dart';
import '../../logic/inspect/behavior_words.dart' show soundGroup, soundName;
import '../../logic/inspect/named_ids.dart' show idName, particleName;
import '../../logic/minecraft_ids.dart';
import '../../logic/npc/npc_appearance.dart' show bodyLabel;
import '../../logic/suggest/completion_sources.dart';
import '../../logic/suggest/field_profile.dart';
import '../../model/document_kind.dart';
import '../../model/document_summary.dart';
import '../../state/editor_store.dart' show StoreLibrary;
import '../../state/library.dart';
import '../items/item_picker.dart';
import 'file_picker.dart';
import 'pick_field.dart';

final RegExp _gameId = RegExp(r'^[a-z0-9_.-]+(:[a-z0-9_./-]+)?$');

/// Something of the game by its name: a creature, an effect, a particle. It
/// writes the id with its namespace. Advanced takes an id that no list has.
class NamePicker extends StatelessWidget {
  const NamePicker({required this.registry, required this.value, required this.onChanged, required this.label, this.id, this.required = false, this.disabled = false, this.placeholder = 'None', this.adds = false, super.key});

  final RegistryKind registry;
  final String? value;
  final ValueChanged<String?> onChanged;
  final String label;
  final String? id;
  final bool required, disabled;
  final String placeholder;
  final bool adds;

  /// What the list calls the id [id].
  static String nameOf(RegistryKind registry, String id) => switch (registry) {
        RegistryKind.entity => bodyLabel(id),
        RegistryKind.particle => particleName(id),
        RegistryKind.sound => soundName(id),
        _ => idName(id),
      };

  @override
  Widget build(BuildContext context) {
    final String? current = value == null || value!.isEmpty ? null : withNamespace(value!);
    final bool sounds = registry == RegistryKind.sound;
    return Watch<(List<String>, bool, bool, bool)>(
      read: (Editor editor) => (editor.names.sources.registry(registry), editor.names.loading, editor.names.failed, editor.advanced),
      also: (current, disabled, label),
      builder: (BuildContext context, Editor editor, (List<String>, bool, bool, bool) now) => PickField<String>(
        id: id,
        label: label,
        value: current,
        shown: current == null ? null : nameOf(registry, current),
        placeholder: placeholder,
        disabled: disabled,
        adds: adds,
        loading: now.$2,
        failed: now.$3 ? 'Names did not load' : null,
        onRetry: editor.names.retry,
        picks: () => _picks(now.$1, advanced: now.$4, grouped: sounds),
        typed: now.$4 ? (String text) => _gameId.hasMatch(text) ? withNamespace(text) : null : null,
        onPicked: onChanged,
        onCleared: required || adds ? null : () => onChanged(null),
      ),
    );
  }

  List<Pick<String>> _picks(List<String> ids, {required bool advanced, required bool grouped}) {
    final List<Pick<String>> picks = <Pick<String>>[
      for (final String each in ids) Pick<String>(withNamespace(each), nameOf(registry, withNamespace(each)), words: <String>[each], group: grouped ? soundGroup(each) : null, detail: advanced ? each : null),
    ];
    return grouped ? (picks..sort((Pick<String> a, Pick<String> b) => a.group == b.group ? a.name.compareTo(b.name) : a.group!.compareTo(b.group!))) : picks;
  }
}

/// A sound by what makes it and what it is: "Note block chime".
class SoundPicker extends StatelessWidget {
  const SoundPicker({required this.value, required this.onChanged, required this.label, this.id, this.required = false, this.disabled = false, super.key});

  final String? value;
  final ValueChanged<String?> onChanged;
  final String label;
  final String? id;
  final bool required, disabled;

  @override
  Widget build(BuildContext context) => NamePicker(registry: RegistryKind.sound, value: value, onChanged: onChanged, label: label, id: id, required: required, disabled: disabled);
}

/// A world by its name on the server. The list has the worlds of the paired
/// server and those that files name; any other can be typed.
class WorldPicker extends StatelessWidget {
  const WorldPicker({required this.value, required this.onChanged, required this.label, this.id, this.required = true, this.disabled = false, this.placeholder = 'None', super.key});

  final String? value;
  final ValueChanged<String?> onChanged;
  final String label;
  final String? id;
  final bool required, disabled;
  final String placeholder;

  /// Every world that the server or a file names, the most used first.
  static List<String> worldsOf(Editor editor) {
    final Map<String, int> counts = <String, int>{for (final String world in editor.names.sources.registry(RegistryKind.world)) world: 0};
    for (final DocumentKind kind in const <DocumentKind>[DocumentKind.npc, DocumentKind.hologram, DocumentKind.recording]) {
      for (final LibraryEntry entry in editor.store.library(kind)) {
        final DocumentSummary summary = entry.summary;
        if (summary.world case final String world when world.isNotEmpty) counts[world] = (counts[world] ?? 0) + 1;
      }
    }
    if (counts.isEmpty) return const <String>['world', 'world_nether', 'world_the_end'];
    return counts.keys.toList()..sort((String a, String b) => counts[a] == counts[b] ? a.compareTo(b) : counts[b]!.compareTo(counts[a]!));
  }

  @override
  Widget build(BuildContext context) {
    final Editor editor = EditorScope.of(context);
    return PickField<String>(
      id: id,
      label: label,
      value: value,
      shown: value == null || value!.isEmpty ? null : value,
      placeholder: placeholder,
      disabled: disabled,
      nothing: 'No world here',
      picks: () => <Pick<String>>[for (final String world in worldsOf(editor)) Pick<String>(world, world)],
      free: true,
      typed: (String text) => text,
      onPicked: onChanged,
      onCleared: required ? null : () => onChanged(null),
    );
  }
}

/// A text that names one thing of the game or one file, picked by its name.
class ValuePicker extends StatelessWidget {
  const ValuePicker({required this.refs, required this.value, required this.onChanged, required this.label, this.id, this.required = false, this.disabled = false, super.key});

  /// What the value names: one list of the game, or one or more kinds of file.
  final List<ValueRef> refs;
  final String? value;
  final ValueChanged<String?> onChanged;
  final String label;
  final String? id;
  final bool required, disabled;

  /// What a text with [profile] names when it can be picked, or null for one
  /// that is written: flags, commands, free text.
  static List<ValueRef>? refsOf(FieldProfile profile) {
    final List<ValueRef> refs = profile.values;
    if (refs.isEmpty || profile.expression != ExpressionSyntax.none || profile.holes != ExpressionSyntax.none) return null;
    if (refs.length == 1 && refs.single.source == ValueSource.registry) return refs;
    return refs.every((ValueRef ref) => ref.source == ValueSource.document) ? refs : null;
  }

  @override
  Widget build(BuildContext context) {
    final ValueRef first = refs.first;
    if (first.source == ValueSource.document) {
      return FilePicker(id: id, kind: first.document!, kinds: <DocumentKind>[for (final ValueRef ref in refs.skip(1)) ref.document!], value: value == null || value!.isEmpty ? null : value, onChanged: onChanged, label: label, required: required, disabled: disabled);
    }
    return switch (first.registry!) {
      RegistryKind.item || RegistryKind.block => ItemPicker(id: id, value: value, blocks: first.registry == RegistryKind.block, onChanged: (String next) => onChanged(next.isEmpty ? null : next), label: label, required: required, disabled: disabled),
      RegistryKind.world => WorldPicker(id: id, value: value, onChanged: onChanged, label: label, required: required, disabled: disabled),
      final RegistryKind registry => NamePicker(id: id, registry: registry, value: value, onChanged: onChanged, label: label, required: required, disabled: disabled),
    };
  }
}

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../logic/inspect/named_ids.dart' show idName;
import '../../logic/minecraft_ids.dart';
import '../../logic/suggest/completion_sources.dart';
import '../form/json_field.dart' show FaultLine;
import '../pick/pick_field.dart';
import 'item_icon.dart';

final RegExp _itemId = RegExp(r'^[a-z0-9_.-]+(:[a-z0-9_./-]+)?$');

/// An item or a block by its picture and name. It writes the id.
class ItemPicker extends StatelessWidget {
  const ItemPicker({required this.value, required this.onChanged, required this.label, this.id, this.blocks = false, this.first = const <String>[], this.required = false, this.disabled = false, this.checked = true, this.adds = false, super.key});

  /// The id, with or without `minecraft:`. Empty or null is none.
  final String? value;

  /// An empty text takes the item out.
  final ValueChanged<String> onChanged;
  final String label;
  final String? id;

  /// Lists blocks in place of items.
  final bool blocks;

  /// Ids that fit here best, listed before the others.
  final List<String> first;
  final bool required, disabled;

  /// Says under the field that no item has the id. Off where the file already
  /// has that as a problem.
  final bool checked;

  /// A button that adds the item to something, and keeps no value.
  final bool adds;

  @override
  Widget build(BuildContext context) {
    final Editor editor = EditorScope.of(context);
    final String current = value ?? '';
    final String full = current.isEmpty ? current : withNamespace(current);
    return Watch<(List<String>, bool, bool, bool, String?)>(
      read: (Editor editor) => (_ids(editor), editor.names.loading, editor.names.failed, editor.advanced, _unknown(editor, full)),
      also: (current, disabled, label),
      builder: (BuildContext context, Editor _, (List<String>, bool, bool, bool, String?) now) {
        final Widget field = _field(editor, current, full, now);
        return now.$5 == null ? field : StyledBox(styles: const <BoxStyle>[_under], children: <Widget>[field, FaultLine(now.$5!, tone: WorkTone.warning)]);
      },
    );
  }

  static const BoxStyle _under = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(3), minWidth: Length.zero);

  Widget _field(Editor editor, String current, String full, (List<String>, bool, bool, bool, String?) now) => PickField<String>(
        id: id,
        label: label,
        value: full,
        shown: current.isEmpty ? null : idName(full),
        leading: current.isEmpty ? null : ItemIcon(full),
        disabled: disabled,
        adds: adds,
        loading: now.$2,
        failed: now.$3 ? 'Names did not load' : null,
        onRetry: editor.names.retry,
        nothing: blocks ? 'No block is called that' : 'No item is called that',
        picks: () => <Pick<String>>[
          for (final String each in <String>{...first, ...now.$1}) Pick<String>(each, idName(each), leading: ItemIcon(each), words: <String>[each], detail: now.$4 ? each.replaceFirst('minecraft:', '') : null),
        ],
        // Simple writes what is in the list, or an id with a namespace.
        typed: (String text) => _itemId.hasMatch(text) && (now.$4 || text.contains(':')) ? withNamespace(text) : null,
        onPicked: onChanged,
        onCleared: required || adds ? null : () => onChanged(''),
      );

  /// That no item has the id, once the list is here. An id with another
  /// namespace is only known to a server that lists its items.
  String? _unknown(Editor editor, String full) =>
      blocks || !checked || full.isEmpty || !_itemId.hasMatch(full) || editor.names.items?.has(full) != false ? null : editor.names.items!.unknown(full);

  List<String> _ids(Editor editor) => blocks ? _named(editor.names.sources.registry(RegistryKind.block)) : editor.names.itemIds;

  static final Expando<List<String>> _kept = Expando<List<String>>('ids');

  static List<String> _named(List<String> ids) => _kept[ids] ??= <String>[for (final String id in ids) withNamespace(id)];
}

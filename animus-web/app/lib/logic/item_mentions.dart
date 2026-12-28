/// The items a file uses, so that Search finds the bakery for "bread".
library;

import 'item_ids.dart' show itemName;
import 'minecraft_ids.dart';

/// Keys whose value is an item: an id string or `{"id": ...}`.
const Set<String> _itemKeys = <String>{'item', 'icon'};

/// The item ids [json] uses, namespaced, once each, in the order met: item
/// and icon values and equipment slots. Other ids (entity types, sounds)
/// are not items and are left out.
List<String> itemMentions(Object? json) {
  final Set<String> found = <String>{};
  void take(Object? value) {
    final Object? id = value is Map<String, Object?> ? value['id'] : value;
    if (id is String && id.isNotEmpty && validMinecraftId(id)) found.add(normalizeMinecraftId(id));
  }

  void walk(Object? value, String? parentKey) {
    if (value is Map<String, Object?>) {
      for (final MapEntry<String, Object?> entry in value.entries) {
        if (_itemKeys.contains(entry.key) || parentKey == 'equipment') take(entry.value);
        walk(entry.value, entry.key);
      }
    } else if (value is List<Object?>) {
      for (final Object? each in value) {
        walk(each, parentKey);
      }
    }
  }

  walk(json, null);
  return found.toList();
}

/// The words Search matches [ids] by: each item's name ("Golden apple").
List<String> itemSearchTerms(List<String> ids) => <String>[for (final String id in ids) itemName(id)];

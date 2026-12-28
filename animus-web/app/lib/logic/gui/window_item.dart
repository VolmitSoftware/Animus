import '../minecraft_ids.dart';
import 'gui_json.dart';
import 'gui_text.dart';
import 'gui_values.dart';

/// An item as a window, a menu or a hologram shows it to one viewer. Name and
/// lore are coloured already.
final class WindowItem {
  const WindowItem(this.id, {this.count = 1, this.model, this.components, this.name, this.lore = const <String>[], this.head});

  /// The `item` or `playerHead` [icon] filled for a viewer. An item nobody
  /// knows is a barrier.
  factory WindowItem.of(JsonMap icon, GuiValues values) {
    final String? name = asString(icon['name']);
    final String? shown = name == null ? null : guiColorize(values.text(name));
    final List<String> lore = <String>[for (final String line in jsonStrings(icon['lore'])) guiColorize(values.text(line))];
    if (icon['type'] == 'playerHead') {
      return WindowItem('minecraft:player_head', name: shown, lore: lore, head: values.text(asString(icon['player']) ?? '{{ viewer.name }}'));
    }
    final String id = normalizeMinecraftId(values.text(asString(icon['item']) ?? 'minecraft:barrier'));
    return WindowItem(
      validMinecraftId(id) ? id : 'minecraft:barrier',
      count: (asInt(icon['count']) ?? 1).clamp(1, 99),
      model: asInt(icon['customModelValue']),
      name: shown,
      lore: lore,
    );
  }

  final String id;
  final int count;

  /// The custom model value of a resource pack.
  final int? model;

  /// `[component=value]` after the id, as a give command takes it.
  final String? components;
  final String? name;
  final List<String> lore;

  /// The player a player head shows.
  final String? head;

  /// As many as [count] of the same.
  WindowItem times(int count) => WindowItem(id, count: count, model: model, components: components, name: name, lore: lore, head: head);
}

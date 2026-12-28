/// Options for the NPC inspector's document pickers.
library;

/// Ids to pick from, with a label for some of them.
class PickerOptions {
  const PickerOptions(this.ids, {this.labels = const <String, String>{}});

  final List<String> ids;
  final Map<String, String> labels;
}

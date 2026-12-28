/// The settings of a file by the place they stand in: what Find a setting and
/// Search look through, and how a problem finds its row.
library;

import '../../config/docs_links.dart' show DocLink;
import '../gui/gui_json.dart';
import '../offline/document_fixes.dart' show parseJsonPath;

/// What one form row stands for.
final class SettingEntry {
  const SettingEntry(
    this.path,
    this.label, {
    required this.tab,
    required this.group,
    this.words = const <String>[],
    this.module,
    this.advanced = false,
    this.tip,
    this.docs,
    this.counts,
  });

  /// In the notation of `Diagnostic.path`: `$.modules["animus:combat"].leashRange`.
  /// `[*]` stands for any place in a list, `.*` for any key.
  final String path;
  final String label;

  /// The slug of the tab, and the group that the row stands in.
  final String tab;
  final String group;

  /// Everyday words that find it.
  final List<String> words;

  /// The module that has to be on for it.
  final String? module;
  final bool advanced;
  final String? tip;
  final DocLink? docs;

  /// Whether a value that stands there was set by somebody: for one that
  /// every file has, or a place that several rows share. Without it any does.
  final bool Function(Object? value)? counts;

  @override
  String toString() => '$tab, $group: $label ($path)';
}

/// The steps of a path whose list places and keys may be `*`.
List<JsonStep>? patternSteps(String path) => _patterns[path] ??= _read(path);

final Map<String, List<JsonStep>?> _patterns = <String, List<JsonStep>?>{};

const String _anyIndex = '[*]';
const int _anyPlace = -1;

/// Parses with a number in place of `[*]`, which no real path has.
List<JsonStep>? _read(String path) {
  const int mark = 987654321;
  final List<JsonStep>? steps = parseJsonPath(path.replaceAll(_anyIndex, '[$mark]').replaceAll('.*', '["*"]'));
  return steps == null ? null : <JsonStep>[for (final JsonStep step in steps) step == mark ? _anyPlace : step];
}

bool _fits(JsonStep pattern, JsonStep step) => switch (pattern) {
      _anyPlace => step is int,
      '*' => step is String,
      _ => pattern == step,
    };

/// Whether [path] is the place of [pattern] or lies inside of it.
bool pathWithin(String path, String pattern) {
  final List<JsonStep>? wanted = patternSteps(pattern);
  final List<JsonStep>? steps = patternSteps(path);
  if (wanted == null || steps == null || steps.length < wanted.length) return false;
  for (int at = 0; at < wanted.length; at++) {
    if (!_fits(wanted[at], steps[at])) return false;
  }
  return true;
}

/// The entry whose row holds [path]: the one that names most of it. A path
/// that ends above every row, such as a missing module, finds the first row
/// inside of it.
SettingEntry? entryAt(List<SettingEntry> entries, String path) {
  SettingEntry? best;
  int length = 0;
  for (final SettingEntry entry in entries) {
    final int size = patternSteps(entry.path)?.length ?? 0;
    if (size > length && pathWithin(path, entry.path)) {
      best = entry;
      length = size;
    }
  }
  if (best != null) return best;
  final List<JsonStep>? steps = patternSteps(path);
  if (steps == null || steps.isEmpty) return null;
  return entries.where((SettingEntry entry) => pathWithin(entry.path, path)).firstOrNull;
}

/// The values of [json] that stand at [path], each with its own path. A
/// pattern can have several.
List<(String, Object?)> valuesAt(Object? json, String path) {
  final List<JsonStep>? steps = patternSteps(path);
  if (steps == null) return const <(String, Object?)>[];
  List<(String, Object?)> found = <(String, Object?)>[(r'$', json)];
  for (final JsonStep step in steps) {
    found = <(String, Object?)>[
      for (final (String at, Object? value) in found)
        ...switch (step) {
          _anyPlace => <(String, Object?)>[for (final (int index, Object? each) in asList(value).indexed) (indexPath(at, index), each)],
          '*' => <(String, Object?)>[for (final MapEntry<String, Object?> each in asMap(value).entries) (childPath(at, each.key), each.value)],
          final int index => <(String, Object?)>[if (index >= 0 && index < asList(value).length) (indexPath(at, index), asList(value)[index])],
          _ => <(String, Object?)>[if (asMap(value).containsKey(step)) (childPath(at, step as String), asMap(value)[step])],
        },
    ];
  }
  return found;
}

/// A real place for [entry] in [json]: the first value it has, or the list or
/// map that it would stand in.
String placeOf(SettingEntry entry, Object? json) => valuesAt(json, entry.path).firstOrNull?.$1 ?? entry.path.split(RegExp(r'\[\*\]|\.\*')).first;

/// Whether [json] holds a value of [entry]'s own.
bool isSet(SettingEntry entry, Object? json) => valuesAt(json, entry.path).any(((String, Object?) each) => each.$2 != null && (entry.counts?.call(each.$2) ?? true));

/// The advanced settings that [json] sets, for Simple's "3 advanced settings
/// are set".
List<SettingEntry> advancedSet(List<SettingEntry> entries, Object? json) => <SettingEntry>[
      for (final SettingEntry entry in entries)
        if (entry.advanced && isSet(entry, json)) entry,
    ];

/// The entries that every word of [query] fits: in the label, the group, an
/// everyday word, the tip, the module or the key. The best come first.
List<SettingEntry> findSettings(List<SettingEntry> entries, String query) {
  final String whole = query.trim().toLowerCase();
  final List<String> words = <String>[for (final String word in whole.split(RegExp(r'\s+'))) if (word.isNotEmpty) word];
  if (words.isEmpty) return const <SettingEntry>[];
  final List<(int, int, SettingEntry)> found = <(int, int, SettingEntry)>[];
  for (final (int at, SettingEntry entry) in entries.indexed) {
    final String label = entry.label.toLowerCase();
    final String near = <String>[label, entry.group, ...entry.words, entry.path, entry.module ?? ''].join(' ').toLowerCase();
    final String far = (entry.tip ?? '').toLowerCase();
    if (!words.every((String word) => near.contains(word) || far.contains(word))) continue;
    final int rank = switch (null) {
      _ when label == whole => 0,
      _ when label.startsWith(whole) => 1,
      _ when label.contains(whole) => 2,
      _ when entry.words.any((String word) => word.toLowerCase().startsWith(whole)) => 3,
      _ when words.every(near.contains) => 4,
      _ => 5,
    };
    found.add((rank, at, entry));
  }
  found.sort(((int, int, SettingEntry) a, (int, int, SettingEntry) b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  return <SettingEntry>[for (final (int, int, SettingEntry) each in found) each.$3];
}

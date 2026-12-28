import 'package:animus_editor/logic/motion/place.dart';
import 'package:test/test.dart';

import '../fixtures.dart';
import 'draws.dart';

/// One case of `schema/fixtures/preview`: what went into a calculation of the
/// plugin and what came out.
final class PreviewCase {
  PreviewCase(Map<String, Object?> json) : name = json['name']! as String, input = _values(json['in']), output = _values(json['out']);

  final String name;
  final Map<String, Object?> input, output;

  static Map<String, Object?> _values(Object? json) => json is Map<String, Object?> ? json : <String, Object?>{'value': json};

  bool get fails => output.containsKey('fails');
  double number(String key) => (input[key]! as num).toDouble();
  double? numberOrNull(String key) => (input[key] as num?)?.toDouble();
  int integer(String key) => (input[key]! as num).toInt();
  bool flag(String key) => input[key] == true;
  Place place(String key) => placeOf(input[key])!;

  /// The drawn numbers of the case, in order.
  late final Draws draws = Draws.of(input['draws']);
}

/// `[x, y, z]` as the files write a place, and back.
Place? placeOf(Object? json) => json is List<Object?> ? Place((json[0]! as num).toDouble(), (json[1]! as num).toDouble(), (json[2]! as num).toDouble()) : null;
List<double>? placeJson(Place? place) => place == null ? null : <double>[place.x, place.y, place.z];

/// `terrainUnavailable` as the files write a constant of the plugin.
String javaConstant(String name) => name.replaceAllMapped(RegExp('[A-Z]'), (Match match) => '_${match[0]!.toLowerCase()}');

List<PreviewCase> previewCases(String topic) => <PreviewCase>[
  for (final Object? entry in (readFixture('preview/$topic.json')! as Map<String, Object?>)['cases']! as List<Object?>)
    PreviewCase(entry! as Map<String, Object?>),
];

/// Why [actual] is not [expected], or null: numbers may differ by 1e-4.
String? previewDifference(Object? actual, Object? expected, [String at = '']) {
  switch (expected) {
    case final num number:
      if (actual is num && (actual - number).abs() <= 1e-4 + number.abs() * 1e-12) return null;
    case final List<Object?> list:
      if (actual is! List<Object?>) return '$at: $actual instead of $expected';
      if (actual.length != list.length) return '$at: ${actual.length} entries instead of ${list.length}: $actual';
      for (int index = 0; index < list.length; index++) {
        final String? difference = previewDifference(actual[index], list[index], '$at[$index]');
        if (difference != null) return difference;
      }
      return null;
    case final Map<String, Object?> map:
      if (actual is! Map<String, Object?>) return '$at: $actual instead of $expected';
      for (final String key in <String>{...map.keys, ...actual.keys}) {
        final String? difference = previewDifference(actual[key], map[key], '$at.$key');
        if (difference != null) return difference;
      }
      return null;
    default:
      if (actual == expected || actual is double && !actual.isFinite && '$actual' == expected) return null;
  }
  return '$at: $actual instead of $expected';
}

/// Runs every case of [topic] and fails with all that differ. [answer] throws
/// or returns null where the plugin refuses.
void comparePreview(String topic, Object? Function(PreviewCase entry) answer) {
  final List<PreviewCase> cases = previewCases(topic);
  final List<String> wrong = <String>[];
  for (final PreviewCase entry in cases) {
    Object? result;
    Object? failure;
    try {
      result = answer(entry);
    } on Object catch (thrown) {
      failure = thrown;
    }
    if (entry.fails) {
      if (failure == null && result != null) wrong.add('${entry.name}: $result, but the plugin refuses it');
    } else if (failure != null) {
      wrong.add('${entry.name}: failed with $failure');
    } else {
      final Object? expected = entry.output.length == 1 && entry.output.containsKey('value') ? entry.output['value'] : entry.output;
      final String? difference = previewDifference(result, expected);
      if (difference != null) wrong.add('${entry.name}$difference');
    }
  }
  if (wrong.isNotEmpty) fail('${wrong.length} of ${cases.length} cases of $topic differ:\n${wrong.join('\n')}');
}

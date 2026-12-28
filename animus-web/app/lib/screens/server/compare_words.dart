import '../../logic/json_merge.dart';
import '../../logic/page/compare_rows.dart';
import '../../model/display_name.dart';
import '../../model/server_binding.dart' show jsonEquals;

/// One field of a file on both sides.
class CompareField {
  const CompareField({required this.label, required this.path, required this.yours, required this.server, this.taken, this.clashes = false});

  /// A field that differs, as people read it in Simple and as the file holds
  /// it in Advanced.
  factory CompareField.of(List<String> segments, Object? yours, Object? server, {required bool advanced, required Map<String, String> people, MergeSide? taken, bool clashes = false}) {
    final (String mine, String theirs) = advanced ? (shortJson(yours), shortJson(server)) : valueWords(segments, yours, server, people);
    final String path = jsonPathOf(segments);
    return CompareField(label: advanced ? path : fieldLabel(segments), path: path, yours: mine, server: theirs, taken: taken, clashes: clashes);
  }

  final String label, path, yours, server;

  /// The side that stays, for a file that both sides changed.
  final MergeSide? taken;

  /// Both sides changed it, so the person decides.
  final bool clashes;
}

final RegExp _uuid = RegExp(r'^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$');
final RegExp _game = RegExp(r'^minecraft:[a-z0-9_./-]+$');

/// Both values of a field in words. Where the plain words are the same, they
/// say more: how many entries of a list differ, or the text with its colors.
(String, String) valueWords(List<String> segments, Object? yours, Object? server, Map<String, String> people) {
  final String mine = _words(segments, yours, people), theirs = _words(segments, server, people);
  if (mine != theirs) return (mine, theirs);
  if (yours is List<Object?> && server is List<Object?>) {
    int differ = (yours.length - server.length).abs();
    for (int at = 0; at < yours.length && at < server.length; at++) {
      if (!jsonEquals(yours[at], server[at])) differ++;
    }
    return ('$mine, $differ changed', theirs);
  }
  return (shortJson(yours), shortJson(server));
}

String _words(List<String> segments, Object? value, Map<String, String> people) {
  if (value is String && _uuid.hasMatch(value)) return people[value.toLowerCase()] ?? 'Unknown, ${value.substring(0, 8)}';
  // "Villager", as the pickers call it.
  if (value is String && _game.hasMatch(value)) return idWords(value);
  if (value is List<Object?> && value.length > 1 && segments.isNotEmpty) {
    final String words = plainValue(value), noun = fieldWord(segments.last);
    if (words == '${value.length} items' && noun.endsWith('s')) return '${value.length} $noun';
    return words;
  }
  return plainValue(value);
}

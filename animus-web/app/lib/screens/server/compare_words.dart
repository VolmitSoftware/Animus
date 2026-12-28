import '../../logic/json_merge.dart';
import '../../logic/page/compare_rows.dart';

/// One field of a file on both sides.
class CompareField {
  const CompareField({required this.path, required this.yours, required this.server, String? label, this.taken, this.clashes = false}) : label = label ?? path;

  /// A field that differs, as the file holds it.
  factory CompareField.of(List<String> segments, Object? yours, Object? server, {MergeSide? taken, bool clashes = false}) =>
      CompareField(path: jsonPathOf(segments), yours: shortJson(yours), server: shortJson(server), taken: taken, clashes: clashes);

  final String label, path, yours, server;

  /// The side that stays, for a file that both sides changed.
  final MergeSide? taken;

  /// Both sides changed it, so the person decides.
  final bool clashes;
}

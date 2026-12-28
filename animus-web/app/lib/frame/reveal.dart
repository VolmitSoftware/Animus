import '../logic/gui/gui_json.dart';
import '../logic/offline/document_fixes.dart' show parseJsonPath;
import '../logic/page/setting_index.dart';
import '../model/document_kind.dart';
import '../model/server_binding.dart' show documentKey, jsonEquals;
import '../state/live_session.dart' show UpdatedFile;

/// Which field of which file somebody asked to see. The file screen turns to
/// its tab, groups and rows that lie above it open themselves, and the row
/// takes the focus and is lit once, as is a row whose value somebody else has
/// just changed.
final class Reveal {
  Reveal(this._changed);

  final void Function() _changed;
  String? _file, _path;
  int _asked = 0;
  bool _expected = false;

  /// Asks for the field at [path], in the notation of `Diagnostic.path`.
  /// One that is [expected] comes with the next edit, and is not in the file
  /// yet.
  void ask(DocumentKind kind, String id, String path, {bool expected = false}) {
    _file = documentKey(kind, id);
    _path = path;
    _expected = expected;
    _asked++;
    _changed();
  }

  /// The path that is asked for in a file, until it was shown.
  String? wanted(DocumentKind kind, String id) => _file == documentKey(kind, id) ? _path : null;

  /// Whether the field that is asked for comes with the next edit.
  bool get expected => _expected;

  /// A new number for every request.
  int get asked => _asked;

  /// How often something was lit, and the number of the last time for each
  /// file and each place in one. A number only goes up: a row that takes it
  /// as `lit` shines when it changes.
  int _count = 0;
  final Map<String, int> _files = <String, int>{};
  final Map<(String, String), int> _places = <(String, String), int>{};
  (String, String)? _last;

  /// What somebody else changed last in the file that is open.
  UpdatedFile? _update;
  int _updated = 0;

  /// What the row at [path] takes as `lit`.
  int? lit(DocumentKind kind, String id, String path) {
    final (String, String) place = (documentKey(kind, id), path);
    if (_update case final UpdatedFile update when update.key == place.$1 && (_places[place] ?? 0) < _updated && _differs(update, path)) {
      _places[place] = _updated;
    }
    return _places[place];
  }

  /// What the row of a file takes as `lit`, by its `kind:id`.
  int? litFile(String key) => _files[key];

  /// The number of the last row that was shown on request, when it stands
  /// inside of [path].
  int? lights(DocumentKind kind, String id, String path) => switch (_last) {
        final (String, String) last when last.$1 == documentKey(kind, id) && pathWithin(last.$2, path) => _places[last],
        _ => null,
      };

  static bool _differs(UpdatedFile update, String path) {
    final List<JsonStep>? steps = parseJsonPath(path);
    return steps != null && !jsonEquals(readIn(update.before, steps), readIn(update.after, steps));
  }

  /// Somebody else wrote [files], which the workspace is about to take over.
  /// Only [open], the `kind:id` of the file in the middle, shows its values.
  void updated(List<UpdatedFile> files, {String? open}) {
    _count++;
    for (final UpdatedFile each in files) {
      _files[each.key] = _count;
      if (each.key != open) continue;
      _update = each;
      _updated = _count;
    }
  }

  /// Another workspace is open, whose files may have the same ids.
  void forget() {
    _files.clear();
    _places.clear();
    _last = null;
    _update = null;
  }

  /// The row at [path] is on screen for the request.
  void shown(String? path) {
    if ((_file, path) case (final String file, final String path)) {
      _last = (file, path);
      _places[_last!] = ++_count;
    }
    _file = null;
    _path = null;
    _changed();
  }
}

/// The id of the row for the field at [path], as the whole file has it.
String fieldId(String path) => 'at-$path';

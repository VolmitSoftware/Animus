import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/offline/document_fixes.dart' show parseJsonPath;

/// [json] where every action of [type] that names [from] in its [field] names
/// [to] instead, wherever the action lies.
JsonMap withActionTarget(JsonMap json, String type, String field, String from, String to) {
  Object? walk(Object? value) {
    if (value is List<Object?>) return <Object?>[for (final Object? each in value) walk(each)];
    if (value is! JsonMap) return value;
    final bool names = value['type'] == type && value[field] == from;
    return <String, Object?>{for (final MapEntry<String, Object?> each in value.entries) each.key: names && each.key == field ? to : walk(each.value)};
  }

  return walk(json)! as JsonMap;
}

/// Writes [value] at [path], and the name [to] in every action that found it
/// by [from]: those of [type], in their [field].
void renameTarget(FileContext file, String path, Object? value, {required String type, required String field, required String? from, required String to, required String step}) {
  final FileContext now = file.latest;
  final Object? json = now.document.json;
  final JsonMap next = asMap(writeAt(json, parseJsonPath(now.full(path))!, value)(json));
  now.whole.edit(r'$', from == null ? next : withActionTarget(next, type, field, from, to), step: step);
}

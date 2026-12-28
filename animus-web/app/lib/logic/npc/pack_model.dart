/// Edits a behavior pack manifest's `modules` map (`packs/<pack>/pack.json`):
/// Java modules the pack uses, each with `required` and its own
/// `configuration`, as `PackManifest` reads them.
library;

import '../gui/gui_json.dart';
import '../inspect/schema_fields.dart';

/// Module names as the pack schema accepts them.
final RegExp packModuleName = RegExp(r'^[a-z0-9][a-z0-9_-]{0,63}$');

/// The problem with naming a module [name] next to [taken], or null.
String? packModuleNameProblem(String name, List<String> taken) {
  if (name.isEmpty) return 'Name the module.';
  if (name == 'animus') return 'animus is built in; name a Java module the pack needs.';
  if (!packModuleName.hasMatch(name)) return 'Use 1-64 lowercase letters, digits, _ or -, starting with a letter or digit.';
  if (taken.contains(name)) return 'The pack already lists $name.';
  return null;
}

/// The `configuration` field of module [name]: the module's own schema when
/// the pack schema has one (a live server's can), else a plain object.
FieldSpec packModuleConfiguration(SchemaView schema, JsonMap pack, String name) =>
    schema.field('configuration', schema.at(<JsonStep>['modules', name, 'configuration'], pack) ?? const <String, Object?>{'type': 'object'});

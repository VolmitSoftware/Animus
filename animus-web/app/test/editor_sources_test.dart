import 'package:animus_editor/logic/shared_schemas.dart';
import 'package:animus_editor/logic/data_folder.dart';
import 'package:animus_editor/logic/suggest/completion_sources.dart';
import 'package:animus_editor/logic/suggest/editor_sources.dart';
import 'package:animus_editor/model/animus_document.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

void main() {
  const CompletionSources bundled = CompletionSources(registries: <RegistryKind, List<String>>{
    RegistryKind.item: <String>['stick'],
  }, complete: <RegistryKind>{RegistryKind.item});
  final List<AnimusDocument> documents = openDataFolder(fixtureFiles('export'), SharedSchemas.embedded).documents;

  test('should keep the same lists while nothing they are made of changed', () {
    final EditorSources sources = EditorSources();
    final CompletionSources first = sources.sources(documents, bundled: bundled);
    expect(sources.sources(documents, bundled: bundled), same(first));
    expect(first.registries[RegistryKind.item], <String>['stick']);
    expect(first.paired, isFalse);
  });

  test('should lay the lists of the server over the bundled ones', () {
    final EditorSources sources = EditorSources();
    sources.sources(documents, bundled: bundled);
    const ServerLookups lookups = ServerLookups(
      registries: <RegistryKind, List<String>>{
        RegistryKind.item: <String>['stick', 'town:wand'],
      },
      commands: <String>['home'],
      papi: <String>[],
    );
    final CompletionSources paired = sources.sources(documents, bundled: bundled, lookups: lookups);
    expect(paired.registries[RegistryKind.item], contains('town:wand'));
    expect(paired.commands, <String>['home']);
    expect(paired.paired, isTrue);
    expect(sources.sources(documents, bundled: bundled, lookups: lookups), same(paired));
  });
}

import '../host/app_files.dart';
import '../logic/suggest/completion_sources.dart';
import '../mc/assets/mc_pack_manifest.dart';

/// Registries the bundled lists hold in full; the others (sounds named by
/// subtitles, lists from the language file) are offered but not checked.
const Set<RegistryKind> _complete = <RegistryKind>{RegistryKind.item, RegistryKind.block};

/// The names of items, blocks, sounds and the like that ship with the editor,
/// for workspaces without a server. Empty when the site has none; an
/// [AppFileFailure] when they did not arrive.
Future<CompletionSources> bundledLists(AppFiles files) async {
  try {
    final Map<RegistryKind, List<String>> lists = parseRegistries(await files.json('${mcPackBaseUrl(mcPackVersion)}/registries.json'));
    return CompletionSources(registries: lists, complete: _complete.intersection(lists.keys.toSet()));
  } on AppFileFailure catch (failure) {
    if (failure.missing) return CompletionSources.empty;
    rethrow;
  }
}

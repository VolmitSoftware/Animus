import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_presets.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../state/editor_store.dart';
import '../form/setting_row.dart';
import 'gui_rows.dart';

/// A file that takes values from a preset, which the server does not read.
/// Its values can be copied into the file, or the preset taken out when they
/// cannot be read. Nothing for a file without one.
class PresetNotice extends StatelessWidget implements SettingPlace {
  const PresetNotice(this.file, {super.key});

  final FileContext file;

  static const String place = r'$.preset';

  @override
  Iterable<String> get places => const <String>[place];

  @override
  Widget build(BuildContext context) {
    final Object? preset = file.at(place);
    if (preset == null) return const StyledBox();
    return Watch<int>(
      read: (Editor editor) => editor.store.libraryRevisionOf(DocumentKind.presets),
      also: file.document.json == null ? null : JsonPart(file.document.json),
      builder: (BuildContext context, Editor editor, int _) {
        final (JsonMap? copied, String? problem) = _copied(file);
        return StyledBox(
          id: fieldIdOf(file, place),
          children: <Widget>[
            GuiNotice(
              problem == null ? 'Uses the preset $preset, which the server does not read' : 'Uses the preset $preset: $problem',
              acts: <Widget>[
                if (copied != null)
                  GuiAct('Copy fields in', () {
                    final (JsonMap? now, String? _) = _copied(file.latest);
                    if (now != null) file.latest.edit(r'$', now, step: 'copy the preset in');
                  })
                else
                  GuiAct('Remove preset', () => file.latest.edit(place, null, step: 'remove preset')),
              ],
            ),
          ],
        );
      },
    );
  }

  static (JsonMap?, String?) _copied(FileContext file) => inlinePreset(asMap(file.document.json), file.kind, workspacePresets(file.store.workspace?.documents ?? const <AnimusDocument>[]));
}

import 'package:arcane_ui/arcane_ui.dart';

import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/plural.dart';
import '../../../model/document_kind.dart';
import '../../../parts/face.dart';
import '../../../parts/form/ordered_rows.dart';
import '../../../parts/form/setting_group.dart';
import '../../../parts/form/setting_row.dart';
import '../../../state/editor_store.dart';
import '../../../state/library.dart';
import '../../skin/skin_chooser.dart';

const String _path = r'$.skins';

/// How many skins the format lets a trait group have.
const int skinPoolLimit = 64;

/// The skins that a trait group hands out: each member without one wears the
/// one that its UUID falls on.
SettingGroup skinPoolGroup(FileContext file) => SettingGroup(
      file,
      label: 'Skins to pick from',
      startsOpen: asList(file.at(_path)).isNotEmpty,
      paths: const <String>[_path],
      also: file.store.libraryRevisionOf(DocumentKind.skin),
      summary: () => switch (asList(file.at(_path)).length) {
        0 => 'None',
        final int count => countOf(count, 'skin'),
      },
      rows: () => <Widget>[_SkinPool(file)],
    );

class _SkinPool extends StatefulWidget implements SettingPlace {
  const _SkinPool(this.file);

  final FileContext file;

  @override
  Iterable<String> get places => const <String>[_path];

  @override
  State<_SkinPool> createState() => _SkinPoolState();
}

class _SkinPoolState extends State<_SkinPool> {
  bool _choosing = false;

  void _add(String id) {
    setState(() => _choosing = false);
    final FileContext file = widget.file;
    final List<Object?> now = asList(file.latest.at(_path));
    if (now.contains(id) || now.length >= skinPoolLimit) return;
    file.edit(_path, <Object?>[...now, id], step: 'add skin');
  }

  @override
  Widget build(BuildContext context) {
    final FileContext file = widget.file;
    final Set<String> have = jsonStrings(file.at(_path)).toSet();
    return StyledBox(children: <Widget>[
      OrderedRows(
        file,
        _path,
        label: 'Skins to pick from',
        noun: 'skin',
        max: skinPoolLimit,
        duplicates: false,
        nothing: 'No skins',
        item: (int index, Object? value) {
          final String id = value is String ? value : '';
          final LibraryEntry? entry = file.store.libraryEntry(DocumentKind.skin, id);
          return OrderedItem(
            entry?.name ?? (file.advanced ? '${id.length > 12 ? id.substring(0, 12) : id}, not in this workspace' : 'A skin that is not in this workspace'),
            leading: Face.skin(id, texture: entry?.summary.texture),
            tools: <Widget>[
              if (entry != null) IconButton(icon: ArcaneIcon.arrowUpRight(size: IconSize.sm), tooltip: 'Open ${entry.name}', size: ButtonSize.iconSm, onPressed: () => file.open(DocumentKind.skin, id)),
            ],
          );
        },
        adds: (void Function(Object? value) _, {String? disabledBecause}) => Button.outline(
          label: 'Add skin',
          icon: ArcaneIcon.plus(size: IconSize.sm),
          size: ButtonSize.sm,
          disabled: disabledBecause != null,
          tooltip: disabledBecause,
          onPressed: () => setState(() => _choosing = true),
        ),
      ),
      if (_choosing) SkinDialog(title: 'Add a skin', act: 'Add', without: have, onPicked: _add, onClose: () => setState(() => _choosing = false)),
    ]);
  }
}

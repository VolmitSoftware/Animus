import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/data_folder_export.dart';
import '../../logic/plural.dart';
import '../../model/animus_document.dart' show AnimusDocument;
import '../../model/document_kind.dart';
import '../../state/workspace_repository.dart' show WorkspaceSnapshot;
import 'rig_edits.dart';
import 'rig_open.dart';
import 'rig_work.dart';

/// Which animation of the rig is open, or its rest pose.
class AnimationChoice extends StatelessWidget {
  const AnimationChoice(this.file, {super.key});

  final FileContext file;

  static const String _rest = '';

  @override
  Widget build(BuildContext context) => RigWatch(
        file,
        builder: (BuildContext context, RigOpen open, RigPicks picks) {
          if (open.rig == null) return const StyledBox();
          final String shown = open.animation == null ? 'Rest pose' : nameOfAnimation(open.editor, open.animation!.id);
          return ArcaneDropdownMenu(
            id: 'rig-animation',
            menuLabel: 'Animation',
            trigger: Button.outline(label: shown, semanticLabel: 'Animation, $shown', icon: ArcaneIcon.chevronDown(size: IconSize.sm), iconPosition: ButtonIconPosition.trailing, truncate: true, size: ButtonSize.sm),
            items: <ArcaneMenuItem>[
              MenuItemRadio(label: 'Rest pose', group: 'animation', value: _rest, selected: open.animation == null, onChanged: (String _) => _open(open, _rest)),
              for (final AnimusDocument each in open.animations)
                MenuItemRadio(label: nameOfAnimation(open.editor, each.id), group: 'animation', value: each.id, selected: each.id == open.animation?.id, onChanged: (String id) => _open(open, id)),
              const MenuItemSeparator(),
              MenuItemAction(label: 'New animation', icon: ArcaneIcon.plus(size: IconSize.sm), onSelect: RigEdits(open).newOne),
            ],
          );
        },
      );

  static void _open(RigOpen open, String id) => id == _rest ? open.editor.actions.open(DocumentKind.rig, open.rigId) : open.editor.actions.open(DocumentKind.animation, id);
}

/// What "..." of a rig and an animation has besides the entries of any file.
List<ArcaneMenuItem> rigFileItems(Editor editor, String rigId) => <ArcaneMenuItem>[
      MenuItemAction(label: 'Import .bbmodel', icon: ArcaneIcon.fileInput(size: IconSize.sm), onSelect: () => unawaited(editor.actions.importModel())),
      MenuItemAction(label: 'Download server files', description: 'For $serverFolder', icon: ArcaneIcon.download(size: IconSize.sm), disabled: editor.store.shown(DocumentKind.rig, rigId) == null, onSelect: () => unawaited(downloadRig(editor, rigId))),
    ];

/// Saves what the server needs for one rig, by its places in the data folder.
Future<void> downloadRig(Editor editor, String rigId) async {
  final WorkspaceSnapshot? workspace = editor.store.workspace;
  if (workspace == null) return;
  final RigBundle bundle = rigBundle(workspace, rigId);
  final String name = '${rigId.replaceAll(RegExp('[:/]'), '-')}-server-files.zip';
  await editor.computer.save(name, zipFiles(bundle.files), type: 'application/zip');
  const String command = '/animus pack build';
  final String left = bundle.missing.isEmpty ? '' : '. Not here: ${bundle.missing.join(', ')}';
  editor.toasts.say(
    'Saved ${countOf(bundle.files.length, 'file')} in $name$left. Unzip into $serverFolder',
    tone: bundle.missing.isEmpty ? WorkTone.success : WorkTone.warning,
    act: 'Copy command',
    onAct: () => unawaited(editor.actions.copyText(command, 'Copied $command')),
  );
}

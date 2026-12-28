import 'dart:typed_data';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../frame/editor_scope.dart';
import '../host/pixels.dart';
import '../host/slots.dart';
import '../logic/npc/default_skins.dart';
import '../logic/npc/npc_faces.dart';
import '../logic/offline/new_documents.dart' show skinImagePath;
import '../model/document_kind.dart';
import '../services/skin_images.dart';
import '../state/editor_store.dart' show StoreLibrary;
import '../state/library.dart';
import 'file_icon.dart';
import 'items/item_icon.dart';

/// The face of a character: the head of the skin it wears, or the spawn egg
/// or item of another body. Lists read it from their rows, so no file has to
/// be loaded for it.
class Face extends StatefulWidget {
  /// The NPC of a list row.
  Face.npc(LibraryEntry npc, {this.size = 20, this.label = '', super.key})
      : skin = npc.summary.skin,
        body = npc.summary.type,
        uuid = npc.summary.uuid,
        texture = null;

  /// A skin by its id. [texture] is where the game keeps a signed one.
  const Face.skin(String this.skin, {this.texture, this.size = 20, this.label = '', super.key})
      : body = null,
        uuid = null;

  /// A character by its values, such as in the header of an open NPC.
  const Face({this.skin, this.body, this.uuid, this.texture, this.size = 20, this.label = '', super.key});

  final String? skin, body, uuid, texture;

  /// 16, 20, 32 or 96 pixels.
  final double size;

  /// Names the picture. Empty beside a name.
  final String label;

  @override
  State<Face> createState() => _FaceState();
}

class _FaceState extends State<Face> {
  Editor? _editor;
  Pixels? _head;

  /// There is no picture to wait for: the skin lies on the texture server of
  /// the game, which may be slow or out of reach, or its file cannot be read.
  bool _away = false;

  @override
  void didChangeDependencies() {
    final Editor editor = EditorScope.of(context);
    if (identical(editor, _editor)) return;
    _editor?.skins.removeListener(_look);
    _editor = editor..skins.addListener(_look);
    _head = _read();
  }

  @override
  void didUpdateWidget(Face oldWidget) => _head = _read();

  @override
  void dispose() => _editor?.skins.removeListener(_look);

  NpcFaceSource get _source => npcFaceSource('', type: widget.body, skin: widget.skin, uuid: widget.uuid);

  void _look() {
    final bool away = _away;
    final Pixels? head = _read();
    if (mounted && (!identical(head, _head) || away != _away)) setState(() => _head = head);
  }

  Pixels? _read() {
    final Editor editor = _editor!;
    _away = false;
    if (_source is! SkinFaceSource) return null;
    final String? id = widget.skin;
    if (id != null) {
      final Uint8List? png = editor.store.workspace?.resources[skinImagePath(id)];
      final String? address = widget.texture ?? editor.store.libraryEntry(DocumentKind.skin, id)?.summary.texture;
      if (editor.skins.face(id, png: png, address: address) case final LoadedSkin skin) return headOf(skin.pixels);
      if (png != null || address != null) {
        _away = png == null || editor.skins.missed(id);
        return null;
      }
    }
    final DefaultSkin skin = vanillaDefaultSkin(widget.body == 'minecraft:mannequin' ? null : widget.uuid);
    final LoadedSkin? standard = editor.skins.standard(skin);
    _away = editor.skins.missed(skin.texture);
    return standard == null ? null : headOf(standard.pixels);
  }

  @override
  Widget build(BuildContext context) {
    final double size = widget.size;
    final BoxStyle box = _boxes[size] ??= BoxStyle(width: Length.px(size), height: Length.px(size), shrink: 0, corners: BoxCorners.all(Length.px(size > 32 ? 6 : 3)), overflowX: BoxOverflow.hidden, overflowY: BoxOverflow.hidden, display: BoxDisplay.flex, align: BoxAlign.center, justify: BoxAlign.center);
    final NpcFaceSource source = _source;
    if (source is BodyFaceSource) {
      final List<String> items = <String>[for (final String key in source.items) 'minecraft:$key'];
      return StyledBox(tag: BoxTag.span, styles: <BoxStyle>[box], children: <Widget>[
        if (items.isEmpty) const FileIcon(DocumentKind.npc) else ItemIcon(items.first, or: items.sublist(1), size: size, label: widget.label),
      ]);
    }
    final Pixels? head = _head;
    return StyledBox(
      tag: BoxTag.span,
      semantics: head == null && widget.label.isNotEmpty ? BoxSemantics(role: BoxRole.img, label: widget.label) : const BoxSemantics(),
      styles: <BoxStyle>[box, BoxStyle(background: WorkColors.of(context).inset)],
      children: <Widget>[
        if (head != null) PlatformSlot<PixelPicture>(pictureSlot, PixelPicture(head, widget.label, width: size, height: size), fallback: const FileIcon(DocumentKind.npc))
        else if (_away) const FileIcon(DocumentKind.npc),
      ],
    );
  }

  static final Map<double, BoxStyle> _boxes = <double, BoxStyle>{};
}

final Expando<Pixels> _heads = Expando<Pixels>('head');

/// The front of the head in the 64 by 64 [skin], with the hat over it.
Pixels headOf(Pixels skin) => _heads[skin] ??= _cut(skin);

Pixels _cut(Pixels skin) {
  final Uint8List head = Uint8List(8 * 8 * 4);
  for (int y = 0; y < 8; y++) {
    for (int x = 0; x < 8; x++) {
      final int base = ((y + 8) * skin.width + x + 8) * 4, hat = ((y + 8) * skin.width + x + 40) * 4, to = (y * 8 + x) * 4;
      final int over = skin.rgba[hat + 3];
      for (int channel = 0; channel < 3; channel++) {
        head[to + channel] = (skin.rgba[hat + channel] * over + skin.rgba[base + channel] * (255 - over)) ~/ 255;
      }
      head[to + 3] = 255;
    }
  }
  return Pixels(8, 8, head);
}

/// The face of an NPC or a skin, or the picture of any other kind of file.
class FileFace extends StatelessWidget {
  const FileFace(this.entry, {this.size = 20, super.key});

  final LibraryEntry entry;
  final double size;

  @override
  Widget build(BuildContext context) => switch (entry.kind) {
        DocumentKind.npc => Face.npc(entry, size: size),
        DocumentKind.skin => Face.skin(entry.id, texture: entry.summary.texture, size: size),
        _ => FileIcon(entry.kind),
      };
}

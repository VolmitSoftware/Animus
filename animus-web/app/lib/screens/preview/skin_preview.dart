import 'dart:async';
import 'dart:typed_data';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';
import 'package:block_stage/block_stage.dart' show StageThing, Vector3;

import '../../frame/editor_scope.dart';
import '../../host/pixels.dart';
import '../../host/slots.dart';
import '../../logic/npc/default_skins.dart';
import '../../logic/offline/new_documents.dart' show skinImagePath;
import '../../mc/npc/npc_look.dart';
import '../../mc/npc/npc_picture.dart';
import '../../mc/npc/npc_skin.dart';
import '../../mc/npc/walk_in_place.dart';
import '../../mc/rigs/mc_player_rig.dart' show mcPlayerLayers;
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../model/document_summary.dart';
import '../../parts/face.dart';
import '../../parts/stage/playback.dart';
import '../../parts/stage/stage.dart' show restsMotion;
import '../../parts/stage/stage_controller.dart';
import '../../parts/stage/stage_frame.dart';
import '../../parts/stage/stage_pictures.dart';
import '../../services/skin_images.dart';
import '../../services/skin_textures.dart';
import '../../state/editor_store.dart' show StoreLibrary;

/// A figure that wears a skin. A press on it walks for a moment.
class SkinPreview extends StatefulWidget {
  const SkinPreview({required this.skinId, this.slim, super.key});

  /// The id of a skin file, or what `Editor.skins` keeps a picture under.
  final String skinId;

  /// With thin arms. Null takes them from the file.
  final bool? slim;

  @override
  State<SkinPreview> createState() => _SkinPreviewState();
}

int _previews = 0;

class _SkinPreviewState extends State<SkinPreview> {
  static final NpcLook _dressed = NpcLook.fromDefinition(const <String, Object?>{'type': NpcLook.player});
  static final NpcLook _plain = NpcLook.fromDefinition(<String, Object?>{
    'type': NpcLook.player,
    'player': <String, Object?>{for (final String layer in mcPlayerLayers.keys) layer: 'hidden'},
  });

  /// The picture of the figure until the skin is there.
  static const String _blank = 'blank';

  /// Ticks that a press walks.
  static const double _walks = 40;

  final String _id = 'skin-stage-${_previews++}';
  Editor? _editor;
  StageController? _stage;
  ({String? texture, bool slim, String? cape})? _shown;
  bool _failed = false, _layers = true;
  Pixels? _tone;

  final Playback _walk = Playback();

  /// When a walk that a press began ends.
  double? _until;

  @override
  void initState() => _walk.addListener(_passed);

  @override
  void didChangeDependencies() {
    final int tone = WorkColors.of(context).panel.value;
    _tone = Pixels(1, 1, Uint8List.fromList(<int>[tone >> 16 & 255, tone >> 8 & 255, tone & 255, 255]));
    final Editor editor = EditorScope.of(context);
    if (identical(editor, _editor)) return;
    _leave();
    _editor = editor;
    final StagePictures pictures = StagePictures(editor, () => _stage?.touch());
    _stage = StageController(models: editor.models, pictures: (String id) => id == _blank ? _tone : pictures.of(id))..moment = _moment;
    editor.skins.addListener(_look);
    editor.store.addListener(_look);
    _show();
  }

  void _leave() {
    _editor?.skins.removeListener(_look);
    _editor?.store.removeListener(_look);
  }

  @override
  void didUpdateWidget(SkinPreview oldWidget) => _show();

  @override
  void dispose() {
    _leave();
    _walk.dispose();
  }

  void _passed() {
    if (_until case final double until when _walk.tick >= until + walkFades) {
      _until = null;
      _walk.seek(0);
    }
    _stage?.touch();
  }

  bool _isAt(StagePoint? point) => point != null && _stage!.pick(point.x, point.y)?.key == _key;

  void _press(StagePoint point) {
    if (!_isAt(point)) return;
    _until = _walks;
    _walk.again(_editor!.window);
  }

  static const String _key = 'skin';

  void _look() {
    final bool failed = _failed;
    if (mounted && (_show() || failed != _failed)) setState(() {});
  }

  /// Where the game keeps the picture, and the arms, as the file has them.
  NpcSkinInfo? get _info {
    final Editor editor = _editor!;
    final AnimusDocument? file = editor.store.document(DocumentKind.skin, widget.skinId);
    if (file != null) return NpcSkinInfo.fromDocument(file.json);
    return switch (editor.store.libraryEntry(DocumentKind.skin, widget.skinId)?.summary) {
      null => null,
      final DocumentSummary summary => NpcSkinInfo(slim: summary.slim, textureUrl: summary.texture),
    };
  }

  /// Dresses the figure. True when it looks different now.
  bool _show() {
    final Editor editor = _editor!;
    final String id = widget.skinId;
    final NpcSkinInfo? info = _info;
    final Uint8List? png = editor.store.workspace?.resources[skinImagePath(id)];
    final LoadedSkin? loaded = editor.skins.face(id, png: png, address: info?.textureUrl);
    _failed = loaded == null && editor.skins.textures.stateOf(id)?.status == SkinTextureStatus.failed;
    final DefaultSkin standard = vanillaDefaultSkin(null);
    // Nothing is known of it, or nothing will come: the skin players see then.
    final bool stands = _failed || (loaded == null && png == null && info?.textureUrl == null);
    final String? texture = loaded?.textureId ?? (editor.models.has(id) ? id : (stands ? standard.texture : null));
    final String? cape = info?.capeUrl == null ? null : editor.skins.cape(info!.capeUrl!)?.textureId;
    final ({String? texture, bool slim, String? cape}) now = (texture: texture, slim: widget.slim ?? info?.slim ?? (stands && standard.slim), cape: cape);
    if (now == _shown) return false;
    final bool first = _shown == null;
    _shown = now;
    _stage!.touch();
    if (first) {
      final double yaw = _dressed.yawDeg + 160;
      _stage!.aim(<Vector3>[
        for (final ({double phase, double speed}) end in strideEnds) ..._stage!.corners(_figure(0, legs: end), yaw: yaw),
      ], yaw: yaw, fresh: true);
    }
    return true;
  }

  List<StageThing> _figure(double ticks, {({double phase, double speed})? legs}) {
    final ({String? texture, bool slim, String? cape})? shown = _shown;
    final NpcLook look = _layers && shown?.texture != null ? _dressed : _plain;
    final ({double phase, double speed}) stride = legs ?? walkInPlace(_walk.tick, until: _until);
    return npcThings(
      look,
      motionOf(look).copyWith(walkPhase: stride.phase, walkSpeed: stride.speed),
      key: _key,
      skin: NpcSkinChoice(textureId: shown?.texture ?? _blank, slim: shown?.slim ?? false, cape: shown?.cape),
      time: ticks,
    );
  }

  bool _moment(double ticks) {
    _stage!.stand(_key, _figure(ticks));
    return true;
  }

  void _retry() {
    unawaited(_editor!.skins.textures.retry(widget.skinId, _info?.textureUrl).then((void _) => _look()));
    _look();
  }

  @override
  Widget build(BuildContext context) => StageFrame(
        id: _id,
        view: StageView(_stage!, label: 'The skin on a figure', onPick: restsMotion(context) ? null : _press, onPoint: restsMotion(context) ? null : _isAt),
        tools: <Widget>[
          WorkToolButton(
            WorkTool(
              'Layers',
              id: '$_id-layers',
              icon: ArcaneIcon.layers,
              words: true,
              pressed: _layers,
              onPressed: () {
                setState(() => _layers = !_layers);
                _stage!.touch();
              },
            ),
          ),
        ],
        controls: PlayRow(_walk, id: '$_id-walk'),
        captions: <Widget>[
          if (_failed) StageCaption('Skin did not load', tone: WorkTone.warning, act: ('Retry', _retry)),
          if (_shown?.texture == null) const StageCaption('Loading the skin'),
        ],
        tip: _failed ? '${_editor!.skins.textures.stateOf(widget.skinId)?.message}.' : null,
        still: Face.skin(widget.skinId, size: 96),
      );
}

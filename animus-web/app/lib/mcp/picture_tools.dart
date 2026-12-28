/// Pictures of the page, and of single files off the page.
library;

import 'dart:async';
import 'dart:convert';

import 'package:block_stage/block_stage.dart' show Figure, FigurePart, StageThing;
import 'package:mcp_link/mcp_link.dart';

import '../frame/editor_scope.dart';
import '../host/page_pictures.dart';
import '../host/pixels.dart';
import '../logic/gui/gui_json.dart';
import '../logic/offline/new_documents.dart' show skinImagePath;
import '../mc/npc/npc_skin.dart';
import '../model/animus_document.dart';
import '../model/document_kind.dart';
import '../parts/stage/stage_controller.dart';
import '../parts/stage/stage_notes.dart' show stageFilePrefix;
import '../services/screen_pack.dart';
import '../services/terrain/terrain_assets.dart';
import 'reference_tools.dart';
import 'stage_drawings.dart';
import 'view_tools.dart';
import 'window_drawing.dart';
import 'workspace_files.dart';

final class PictureTools {
  PictureTools(this._files, this._references, this._views);

  final WorkspaceFiles _files;
  final ReferenceTools _references;
  final ViewTools _views;

  Editor get _editor => _files.editor;

  Future<Json> viewport() async {
    final PagePicture? picture = await _editor.host.pictures.shown();
    if (picture == null) {
      throw const Refusal('No stage, window or map shows. Open one with animus_open, such as the preview of an NPC, or draw a file with animus_render.');
    }
    return <String, Object?>{..._views.views(), ..._picture(picture, const <String>[])};
  }

  static const Map<DocumentKind, StageDrawing Function(Editor editor, AnimusDocument document, DrawnPart part)> _stages = <DocumentKind, StageDrawing Function(Editor, AnimusDocument, DrawnPart)>{
    DocumentKind.npc: figureDrawing,
    DocumentKind.group: figureDrawing,
    DocumentKind.skin: figureDrawing,
    DocumentKind.rig: figureDrawing,
    DocumentKind.animation: figureDrawing,
    DocumentKind.hologram: hologramDrawing,
    DocumentKind.menu: menuDrawing,
    DocumentKind.route: routeDrawing,
    DocumentKind.recording: routeDrawing,
  };
  static const Set<DocumentKind> _windows = <DocumentKind>{DocumentKind.inventory, DocumentKind.shop};

  /// The arguments that go with some files alone, and with which.
  static const List<(String, Set<DocumentKind>, String)> _own = <(String, Set<DocumentKind>, String)>[
    ('slot', _windows, 'shops and chest GUIs'),
    ('mode', <DocumentKind>{DocumentKind.shop}, 'shops'),
    ('page', <DocumentKind>{..._windows, DocumentKind.hologram}, 'shops, chest GUIs and holograms'),
    ('variant', <DocumentKind>{DocumentKind.inventory, DocumentKind.hologram}, 'chest GUIs and holograms'),
    ('animation', <DocumentKind>{DocumentKind.npc, DocumentKind.group, DocumentKind.rig}, 'NPCs, trait groups and rigs'),
  ];

  static const double _width = 960, _height = 720;

  Future<Json> render(ToolCall call) async {
    final AnimusDocument document = await _files.documentAt(call.text('path')!);
    final DocumentKind kind = document.kind;
    if (kind == DocumentKind.behavior) throw const Refusal('A behavior has no picture. animus_test tells what it does.');
    if (!_stages.containsKey(kind) && !_windows.contains(kind)) throw Refusal('${document.path} has no picture.');
    if (document.json is! JsonMap) throw Refusal('${document.path} cannot be drawn before its text is valid JSON.');
    for (final (String name, Set<DocumentKind> kinds, String words) in _own) {
      if (call.arguments[name] != null && !kinds.contains(kind)) throw Refusal('$name is for $words.');
    }
    await _references.bring(document);
    try {
      await TerrainAssets.load(_editor.models);
    } on Object {
      throw const Refusal('The models of the game did not load. Ask the person to reload the page.');
    }
    call.check();
    final double width = (call.whole('width') ?? _width).toDouble(), height = (call.whole('height') ?? _height).toDouble();
    return <String, Object?>{
      'path': document.path,
      ...await (_windows.contains(kind) ? _window(call, document, width, height) : _stage(call, document, width, height)),
    };
  }

  Future<Json> _window(ToolCall call, AnimusDocument document, double width, double height) async {
    for (final String name in const <String>['turn', 'tilt', 'zoom', 'time', 'player']) {
      if (call.arguments[name] != null) throw Refusal('$name is not for shops and chest GUIs.');
    }
    final int? page = switch (call.text('page')) {
      null => null,
      final String text => int.tryParse(text) ?? (throw const Refusal('page is a number here, from 1.')),
    };
    final ScreenPack pack = ScreenPack.of(_editor.host);
    await pack.load();
    if (pack.art == null) throw const Refusal('The pictures of the windows did not load. Ask the person to reload the page.');
    call.check();
    final WindowPart part = (page: page, variant: call.whole('variant'), mode: call.text('mode'), slot: call.whole('slot'), tick: call.whole('tick') ?? 0);
    final WindowDrawing drawing = windowDrawing(_editor, pack, document, part, width: width, height: height);
    final PagePicture? picture = await _editor.host.pictures.screen(drawing.screen, _editor.models);
    if (picture == null) throw const Refusal('The browser drew no picture. Try again.');
    return <String, Object?>{...drawing.facts, ..._picture(picture, const <String>[])};
  }

  Future<Json> _stage(ToolCall call, AnimusDocument document, double width, double height) async {
    await _skins();
    call.check();
    final DrawnPart part = (animation: call.text('animation'), page: call.text('page'), variant: call.whole('variant'), player: call.arguments['player'] as bool?);
    final StageDrawing drawing = _stages[document.kind]!(_editor, document, part);
    try {
      final StageController stage = drawing.stage
        ..calm = true
        ..resize(width, height)
        ..dayTime = (call.whole('time') ?? _noon).toDouble();
      _look(stage, turn: call.number('turn'), tilt: call.number('tilt'), zoom: call.number('zoom'));
      final int tick = call.whole('tick') ?? 0;
      drawing.pass(tick.toDouble());
      await _filePictures(stage);
      call.check();
      final PagePicture? picture = await _editor.host.pictures.stage(stage);
      if (picture == null) throw const Refusal('This browser cannot draw 3D. Ask the person to turn on hardware acceleration.');
      return <String, Object?>{...drawing.facts, 'tick': tick, ..._picture(picture, drawing.allNotes)};
    } finally {
      drawing.close();
    }
  }

  static const int _noon = 6000;

  /// Goes around the usual view.
  static void _look(StageController stage, {num? turn, num? tilt, num? zoom}) {
    if (turn == null && tilt == null && zoom == null) return;
    // A player who looks out of a menu steps aside first.
    stage.turnBy(0, 0);
    stage.moment?.call(stage.clock.ticks);
    stage.camera.advance(0);
    stage.moment?.call(stage.clock.ticks);
    stage.rig
      ..flyTo(yaw: stage.rig.goalYaw + (turn ?? 0), pitch: tilt?.toDouble(), distance: stage.rig.goalDistance / (zoom ?? 1))
      ..arrive();
  }

  /// How long a picture of the workspace or of Mojang may take.
  static const Duration _patience = Duration(seconds: 8);

  /// Reads the skins of the workspace that are not here yet.
  Future<void> _skins() async {
    await Future.wait(<Future<void>>[
      for (final AnimusDocument each in _files.workspace.documents)
        if (each.kind == DocumentKind.skin) _skin(each),
    ]).timeout(_patience, onTimeout: () => const <void>[]);
  }

  Future<void> _skin(AnimusDocument document) async {
    final String id = document.id;
    if (_editor.skins.forKeyOrWorkspace(id, _files.workspace.resources[skinImagePath(id)]) != null) return;
    if (_files.workspace.resources[skinImagePath(id)] == null) return _editor.skins.textures.load(id, NpcSkinInfo.fromDocument(document.json)?.textureUrl);
    final Completer<void> read = Completer<void>();
    void look() {
      if (!read.isCompleted && (_editor.skins.forKey(id) != null || _editor.skins.missed(id))) read.complete();
    }

    _editor.skins.addListener(look);
    look();
    await read.future.timeout(_patience, onTimeout: () {});
    _editor.skins.removeListener(look);
  }

  /// Waits until the pictures that a rig keeps in the workspace are decoded.
  static Future<void> _filePictures(StageController stage) async {
    final Set<String> names = <String>{
      for (final StageThing thing in stage.stage.things)
        if (thing is Figure)
          for (final FigurePart part in thing.parts)
            if (part.texture.startsWith(stageFilePrefix)) part.texture,
    };
    final Completer<void> here = Completer<void>();
    void look() {
      if (!here.isCompleted && !names.any((String name) => _isStandIn(stage.pictures?.call(name)))) here.complete();
    }

    final _Listener host = _Listener(look);
    stage.host = host;
    look();
    await here.future.timeout(_patience, onTimeout: () {});
    stage.host = null;
  }

  /// A picture that is still being decoded is one clear pixel.
  static bool _isStandIn(Pixels? picture) => picture != null && picture.width == 1 && picture.height == 1 && picture.rgba[3] == 0;

  static Json _picture(PagePicture picture, List<String> notes) => <String, Object?>{
        'width': picture.width,
        'height': picture.height,
        if (notes.isNotEmpty || picture.missing.isNotEmpty)
          'notes': <String>[...notes, for (final String each in picture.missing) '${each.startsWith('minecraft:') ? 'The item' : 'Texture'} $each did not arrive in time.'],
        'png': base64Encode(picture.png),
      };
}

/// The page around a stage while its pictures arrive.
final class _Listener implements StageHost {
  _Listener(this._look);

  final void Function() _look;

  @override
  void touch() => _look();

  @override
  bool ready(Iterable<StageThing> things) => true;
}

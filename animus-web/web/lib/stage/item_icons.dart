import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;

import 'package:animus_editor/host/pixels.dart';
import 'package:animus_editor/host/slots.dart' show ItemIconView;
import 'package:animus_editor/logic/inspect/named_ids.dart' show idName;
import 'package:animus_editor/logic/item_ids.dart' show vanillaItemKey;
import 'package:animus_editor/mc/assets/mc_display_pose.dart';
import 'package:animus_editor/mc/assets/mc_model_resolver.dart';
import 'package:animus_editor/mc/assets/mc_pack_manifest.dart';
import 'package:animus_editor/mc/assets/mc_uv.dart';
import 'package:animus_editor/mc/gui/worn_head.dart';
import 'package:animus_editor/mc/scene/figure_models.dart';
import 'package:animus_editor/services/figure_models.dart';
import 'package:animus_editor/services/model_pack.dart';
import 'package:block_stage/block_stage.dart' show Figure, Matrix4, TileImage;
import 'package:block_stage/web.dart' show ItemLight, StagePainter;
import 'package:jaspr/dom.dart' show Styles;
import 'package:jaspr/jaspr.dart';
import 'package:web/web.dart' as web;

import '../image_decoding.dart' show pictureCanvas;

/// An item as a picture is asked for: its key without `minecraft:`, whether it
/// glints, what it is dyed in, and the texture of the skin on a player head.
typedef AskedIcon = (String key, bool glint, int? dye, String? skin);

/// A picture that is asked for, with its width in pixels of the screen.
typedef _Sized = (AskedIcon, int);

/// The pictures of items in slots, windows and pickers. One hidden canvas draws
/// each of them once in every size that is asked for.
final class ItemIcons {
  ItemIcons._(this._pack) {
    _pack.addListener(_soon);
  }

  static final Expando<ItemIcons> _of = Expando<ItemIcons>('item icons');

  static ItemIcons of(ModelPack pack) => _of[pack] ??= ItemIcons._(pack);

  final ModelPack _pack;

  /// How long one frame may draw icons, so that a long list keeps scrolling.
  static const double _share = 8;

  /// Pictures kept, about 16 MB of them at the usual size.
  static const int _most = 1000;

  static const String _glint = 'glint';

  final Map<_Sized, web.HTMLCanvasElement> _drawn = <_Sized, web.HTMLCanvasElement>{};
  final Map<_Sized, String> _addresses = <_Sized, String>{};

  /// Items without a picture, and those whose textures did not come yet.
  final Set<AskedIcon> _none = <AskedIcon>{}, _late = <AskedIcon>{};
  final Set<_Sized> _wanted = <_Sized>{};
  final Map<String, Pixels> _skins = <String, Pixels>{};
  final Set<void Function()> _listeners = <void Function()>{};
  StagePainter? _painter;
  ModelPackData? _painted;
  bool _noWebGl = false, _glints = false, _waits = false;

  void addListener(void Function() listener) => _listeners.add(listener);

  void removeListener(void Function() listener) => _listeners.remove(listener);

  /// Whether [asked] was tried and has no picture.
  bool lacks(AskedIcon asked) => _none.contains(asked) || _late.contains(asked) || _pack.failure != null;

  /// The picture of [asked], [side] pixels wide, or null until it is drawn.
  /// [skin] holds the pixels of the skin that [asked] names.
  web.HTMLCanvasElement? picture(AskedIcon asked, int side, {Pixels? skin}) {
    if (skin != null) _skins[asked.$4!] = skin;
    final _Sized sized = (asked, side);
    final web.HTMLCanvasElement? drawn = _drawn[sized];
    if (drawn == null && !_none.contains(asked) && _wanted.add(sized)) {
      unawaited(_pack.load().then<void>((ModelPackData _) {}, onError: (Object _) {}));
      _soon();
    }
    return drawn;
  }

  /// The same as an address for the page.
  String? address(AskedIcon asked, int side) => switch (picture(asked, side)) {
    final web.HTMLCanvasElement drawn => _addresses[(asked, side)] ??= drawn.toDataURL('image/png'),
    null => null,
  };

  void _soon() {
    if (_wanted.isEmpty) {
      if (_pack.failure != null) _tell();
      return;
    }
    if (_waits) return;
    _waits = true;
    void draw() {
      _waits = false;
      _draw();
    }

    // A hidden tab has no frames.
    web.document.hidden ? Timer.run(draw) : web.window.requestAnimationFrame(((double _) => draw()).toJS);
  }

  void _tell() {
    for (final void Function() listener in _listeners.toList()) {
      listener();
    }
  }

  void _draw() {
    final ModelPackData? data = _pack.data;
    final FigureModels? models = figureModelsOf(_pack);
    if (data == null || models == null) {
      if (_pack.failure != null) _tell();
      return;
    }
    final StagePainter? painter = _open(data);
    if (painter?.lost ?? false) return;
    final double start = web.window.performance.now();
    bool changed = false;
    for (final _Sized sized in _wanted.toList()) {
      if (web.window.performance.now() - start > _share) {
        _soon();
        break;
      }
      final (AskedIcon asked, int side) = sized;
      final ModelPieces pieces = wornHead(models.item(asked.$1, McDisplayPose.gui, dye: asked.$3), asked.$4);
      if (painter != null && pieces.missing == null && !_ready(painter, pieces, glint: asked.$2)) {
        // The pack tells its listeners once the texture is there.
        if (pieces.pieces.any((ModelPiece piece) => _pack.broken(piece.texture))) changed = _late.add(asked) || changed;
        continue;
      }
      _wanted.remove(sized);
      _late.remove(asked);
      changed = true;
      final web.HTMLCanvasElement? drawn = painter == null || pieces.missing != null
          ? _sprite(data, asked.$1, side)
          : _icon(painter, data, asked, side, pieces);
      if (drawn == null) {
        _none.add(asked);
        continue;
      }
      if (_drawn.length >= _most) _addresses.remove(_drawn.keys.first);
      if (_drawn.length >= _most) _drawn.remove(_drawn.keys.first);
      _drawn[sized] = drawn;
    }
    if (changed) _tell();
  }

  web.HTMLCanvasElement _icon(StagePainter painter, ModelPackData data, AskedIcon asked, int side, ModelPieces pieces) {
    final web.HTMLCanvasElement canvas = web.HTMLCanvasElement()
      ..width = side
      ..height = side;
    painter.icon(
      Figure(
        'icon',
        place: Matrix4.identity(),
        parts: pieces.parts('item', Matrix4.identity(), glint: asked.$2),
      ),
      canvas,
      light: _lightOf(data, asked.$1),
    );
    return canvas;
  }

  /// `gui_light` of the model: only one that says `front` is lit as a flat one.
  static ItemLight _lightOf(ModelPackData data, String key) => switch (data.resolver.resolveItem(key, McDisplayPose.gui.key)) {
    McItemModelResolved(:final List<McItemPart> parts) when parts.first.model.guiLight == 'front' => ItemLight.flat,
    _ => ItemLight.solid,
  };

  /// Whether every texture is on the card. Asks for those that are not.
  bool _ready(StagePainter painter, ModelPieces pieces, {required bool glint}) {
    bool ready = true;
    for (final ModelPiece piece in pieces.pieces) {
      if (painter.textures.has(piece.texture)) continue;
      final Pixels? pixels = _skins[piece.texture] ?? _pack.texture(piece.texture);
      if (pixels == null) {
        unawaited(_pack.ensure(piece.texture));
        ready = false;
      } else {
        painter.textures.put(piece.texture, TileImage.skin(pixels.width, pixels.height, pixels.rgba));
      }
    }
    if (!glint || painter.textures.has(_glint)) return ready;
    if (!_glints) {
      _glints = true;
      unawaited(
        _pack
            .effect('$_glint.png')
            .then<void>((Pixels sheet) {
              _painter?.textures.put(_glint, TileImage(sheet.width, sheet.height, sheet.rgba, repeats: true, smooth: true));
              _soon();
            })
            .catchError((Object _) => _glints = false),
      );
    }
    return false;
  }

  StagePainter? _open(ModelPackData data) {
    if (_painter != null && identical(_painted, data) || _noWebGl) return _painter;
    final StagePainter? painter = _painter ??= StagePainter.on(web.HTMLCanvasElement());
    if (painter == null) {
      _noWebGl = true;
      return null;
    }
    _painted = data;
    return painter
      ..onReturn = _soon
      ..textures.put(mcBlockSheet, TileImage(data.blocks.width, data.blocks.height, data.blocks.rgba))
      ..textures.put(mcItemSheet, TileImage(data.items.width, data.items.height, data.items.rgba));
  }

  /// The flat picture of an item that has no model.
  static web.HTMLCanvasElement? _sprite(ModelPackData data, String key, int side) {
    final McAtlasEntry? entry = data.manifest.items.entries['item/$key'];
    if (entry == null) return null;
    final web.HTMLCanvasElement canvas = web.HTMLCanvasElement()
      ..width = side
      ..height = side;
    (canvas.getContext('2d')! as web.CanvasRenderingContext2D)
      ..imageSmoothingEnabled = false
      ..drawImage(_sheets[data] ??= pictureCanvas(data.items), entry.x, entry.y, entry.width, entry.height ~/ entry.frames, 0, 0, side, side);
    return canvas;
  }

  static final Expando<web.HTMLCanvasElement> _sheets = Expando<web.HTMLCanvasElement>('item sheets');
}

/// One item in its slot. An item without a picture shows two letters, a
/// picture on its way nothing.
class ItemIconBox extends StatefulComponent {
  const ItemIconBox(this.view, {super.key});

  final ItemIconView view;

  @override
  State<ItemIconBox> createState() => _ItemIconBoxState();
}

class _ItemIconBoxState extends State<ItemIconBox> {
  ItemIcons? _icons;
  late List<AskedIcon> _asked;

  /// What the last build showed, so that the pictures of others change
  /// nothing here.
  (String?, bool) _shows = (null, false);

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateComponent(ItemIconBox oldComponent) {
    super.didUpdateComponent(oldComponent);
    _read();
  }

  int get _side => (component.view.size * web.window.devicePixelRatio).round().clamp(1, 512);

  void _read() {
    final ItemIconView view = component.view;
    final ItemIcons? icons = view.models == null ? null : ItemIcons.of(view.models!);
    if (!identical(icons, _icons)) {
      _icons?.removeListener(_look);
      _icons = icons?..addListener(_look);
    }
    _asked = <AskedIcon>[
      for (final String item in <String>[view.item, ...view.or])
        if (vanillaItemKey(item) case final String key) (key, view.glint, view.dye, null),
    ];
    _shows = _now();
  }

  (String?, bool) _now() {
    final ItemIcons? icons = _icons;
    if (icons == null) return (null, true);
    for (final AskedIcon asked in _asked) {
      final String? address = icons.address(asked, _side);
      if (address != null) return (address, false);
      if (!icons.lacks(asked)) return (null, false);
    }
    return (null, true);
  }

  void _look() {
    if (!mounted) return;
    final (String?, bool) now = _now();
    if (now != _shows) setState(() => _shows = now);
  }

  @override
  void dispose() {
    _icons?.removeListener(_look);
    super.dispose();
  }

  @override
  Component build(BuildContext context) {
    final ItemIconView view = component.view;
    final String size = '${view.size}px';
    final Map<String, String> named = view.label.isEmpty
        ? const <String, String>{'aria-hidden': 'true'}
        : <String, String>{'role': 'img', 'aria-label': view.label};
    final (String? address, bool lacks) = _shows;
    if (address != null) {
      return Component.element(
        tag: 'img',
        attributes: <String, String>{...named, 'src': address, 'alt': '', 'draggable': 'false', 'data-item': view.item},
        styles: Styles(raw: <String, String>{'display': 'block', 'flex-shrink': '0', 'width': size, 'height': size, 'object-fit': 'contain'}),
      );
    }
    final String name = idName(view.item);
    return Component.element(
      tag: 'span',
      attributes: named,
      styles: Styles(
        raw: <String, String>{
          'display': 'inline-flex',
          'align-items': 'center',
          'justify-content': 'center',
          'flex-shrink': '0',
          'width': size,
          'height': size,
          'font-size': '${math.min(13, view.size * 9 / 16)}px',
          'line-height': '1',
          'white-space': 'nowrap',
        },
      ),
      children: <Component>[if (lacks) Component.text(name.length > 2 ? name.substring(0, 2) : name)],
    );
  }
}

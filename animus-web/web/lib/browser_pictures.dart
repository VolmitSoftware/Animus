import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:animus_editor/host/page_pictures.dart';
import 'package:animus_editor/mc/gui/screen/screen_art.dart';
import 'package:animus_editor/mc/gui/screen/screen_sheet.dart';
import 'package:animus_editor/parts/gui/screen_controller.dart';
import 'package:animus_editor/parts/stage/stage_controller.dart';
import 'package:animus_editor/services/model_pack.dart';
import 'package:block_stage/web.dart' show StagePicture;
import 'package:web/web.dart' as web;

import 'image_decoding.dart' show encodeCanvas, pictureCanvas;
import 'slots/screen_painter.dart';
import 'stage/item_icons.dart';
import 'stage/stage_canvas.dart';

final class BrowserPictures implements PagePictures {
  const BrowserPictures(this._stages);

  final StageCanvas _stages;

  /// How long a window waits for the pictures of its items.
  static const Duration _patience = Duration(seconds: 5);

  @override
  Future<PagePicture?> shown() async {
    web.HTMLCanvasElement? largest;
    double most = 0;
    final web.NodeList all = web.document.querySelectorAll('canvas');
    for (int at = 0; at < all.length; at++) {
      final web.HTMLCanvasElement canvas = all.item(at)! as web.HTMLCanvasElement;
      final double area = _seen(canvas.getBoundingClientRect());
      if (area <= most) continue;
      largest = canvas;
      most = area;
    }
    if (largest == null || largest.width == 0 || largest.height == 0) return null;
    // A stage has to be painted anew for a file.
    final Future<StagePicture>? stage = largest.closest('[data-stage]') == null ? null : _stages.shown();
    return stage == null ? _fileOf(_onPage(largest)) : _of(await stage);
  }

  /// [canvas] over the color that the page has behind it.
  static web.HTMLCanvasElement _onPage(web.HTMLCanvasElement canvas) {
    final web.HTMLCanvasElement copy = web.HTMLCanvasElement()
      ..width = canvas.width
      ..height = canvas.height;
    final web.CanvasRenderingContext2D context = copy.getContext('2d')! as web.CanvasRenderingContext2D;
    final List<String> colors = <String>[];
    for (web.Element? each = canvas; each != null; each = each.parentElement) {
      colors.add(web.window.getComputedStyle(each).backgroundColor);
    }
    for (final String color in colors.reversed) {
      context
        ..fillStyle = color.toJS
        ..fillRect(0, 0, copy.width, copy.height);
    }
    context.drawImage(canvas, 0, 0);
    return copy;
  }

  /// How much of [box] lies in the window.
  static double _seen(web.DOMRect box) {
    final double wide = box.right.clamp(0, web.window.innerWidth) - box.left.clamp(0, web.window.innerWidth).toDouble();
    final double high = box.bottom.clamp(0, web.window.innerHeight) - box.top.clamp(0, web.window.innerHeight).toDouble();
    return wide * high;
  }

  @override
  Future<PagePicture?> stage(StageController stage) async => switch (await _stages.picture(stage)) {
        final StagePicture picture => _of(picture),
        null => null,
      };

  static PagePicture _of(StagePicture picture) => PagePicture(picture.png, picture.width, picture.height, missing: picture.missing);

  static Future<PagePicture> _fileOf(web.HTMLCanvasElement canvas, {Set<String> missing = const <String>{}}) async {
    final Uint8List png = await encodeCanvas(canvas);
    return PagePicture(png, canvas.width, canvas.height, missing: missing);
  }

  @override
  Future<PagePicture?> screen(ScreenController screen, ModelPack models) async {
    final ScreenArt? art = screen.art;
    if (art == null) return null;
    final ItemIcons icons = ItemIcons.of(models);
    final int step = (screen.place.scale * screen.density).round();
    final ScreenSheet sheet = screen.sheet();
    final Set<AskedIcon> asked = <AskedIcon>{
      for (final ScreenMark mark in sheet.marks)
        if (mark is ItemMark) (mark.item.key, mark.item.glint, mark.item.dye, null),
    };
    final Set<AskedIcon> missing = await _items(icons, asked, 16 * step);
    final web.HTMLCanvasElement canvas = web.HTMLCanvasElement()
      ..width = (screen.place.boxWidth * screen.density).round()
      ..height = (screen.place.boxHeight * screen.density).round();
    ScreenPainter(
      canvas.getContext('2d')! as web.CanvasRenderingContext2D,
      art: art,
      sheet: pictureCanvas(art.sheet),
      step: step,
      left: (screen.place.left * screen.density).round(),
      top: (screen.place.top * screen.density).round(),
      item: (ScreenItem item, int side) => icons.picture((item.key, item.glint, item.dye, null), side),
    ).paint(sheet.marks);
    return _fileOf(canvas, missing: <String>{for (final AskedIcon each in missing) 'minecraft:${each.$1}'});
  }

  /// Waits for the pictures of [asked], and answers those without one.
  static Future<Set<AskedIcon>> _items(ItemIcons icons, Set<AskedIcon> asked, int side) async {
    Set<AskedIcon> late() => <AskedIcon>{
          for (final AskedIcon each in asked)
            if (icons.picture(each, side) == null) each,
        };
    final Completer<void> all = Completer<void>();
    void look() {
      if (!all.isCompleted && late().every(icons.lacks)) all.complete();
    }

    icons.addListener(look);
    look();
    await all.future.timeout(_patience, onTimeout: () {});
    icons.removeListener(look);
    return late();
  }
}

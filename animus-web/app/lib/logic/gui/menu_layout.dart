/// Where the pieces of an open holographic menu stand and what they draw, as
/// `MenuLayout` of the plugin: local x is the viewer's right, y up and z the
/// way they faced when it opened.
library;

import 'dart:math' as math;

import '../minecraft_ids.dart';
import '../motion/place.dart';
import 'gui_expr.dart';
import 'gui_expression.dart';
import 'gui_json.dart';
import 'gui_layout.dart';
import 'gui_text.dart';
import 'gui_values.dart';
import 'holo_piece.dart';
import 'hologram_layout.dart';
import 'window_item.dart';

/// The width a letter counts for a click, and how far a player clicks a menu.
const double menuLetter = 0.15;
const double menuReach = 16;

/// How often lists, toggles and texts are read again.
const int menuContentTicks = 10;

/// A clickable plane that faces the viewer, by the key of its piece.
typedef MenuPlane = ({String key, Place centre, double width, double height});

/// One drawn piece: a component, a list entry, a tab or a slider.
final class MenuPart {
  const MenuPart._(this.key, this.component, this.data, this.local, this.values, this.tab, this.rows);

  final String key;

  /// The component of the document it belongs to, and what it shows: the
  /// template for a list's entry.
  final JsonMap component, data;
  final Place local;
  final GuiValues values;

  /// The tab it stands for.
  final JsonMap? tab;

  /// Its coloured rows of text.
  final List<String> rows;

  String get type => asString(data['type']) ?? '';
  bool get clickable => type != 'decoration';
}

/// Where a moving component is and how large, and the ticks the client takes.
typedef _Motion = ({Place offset, double scale, int ticks});

final class MenuLayout {
  /// The menu of [document] opened by a viewer who stands at [feet] and faces
  /// [yaw].
  MenuLayout(this.document, {this.feet = Place.zero, this.yaw = 0});

  final JsonMap document;

  /// Moves with a viewer the menu follows.
  Place feet;
  double yaw;

  final Map<String, bool> _on = <String, bool>{};
  final Map<String, double> _risen = <String, double>{};
  final Map<String, int> _hovered = <String, int>{};
  final Map<String, int> _pages = <String, int>{};
  List<MenuPart> _parts = const <MenuPart>[];

  List<MenuPart> get parts => _parts;

  /// The page of the first list, from 0, as `page` reads it.
  int get page => _pages.values.firstOrNull ?? 0;

  Place get _right => lookAlong(yaw - 90, 0) * -1;
  Place get _forward => lookAlong(yaw, 0);

  /// The middle of the menu.
  Place get origin => _placed(feet, _vector(document['offset']));

  Place _placed(Place from, Place local) => from + _right * local.x + Place(0, local.y, 0) + _forward * local.z;

  /// Reads lists, toggles and texts for what the viewer has now.
  void read(GuiValues values) => _parts = <MenuPart>[
    for (final Object? component in asList(document['components']))
      if (component is JsonMap && values.holds(component['show'])) ..._read(component, values),
  ];

  Iterable<MenuPart> _read(JsonMap component, GuiValues values) sync* {
    final String id = asString(component['id']) ?? '';
    final JsonMap data = asMap(component['data']);
    final Place offset = _vector(component['offset']);
    switch (data['type']) {
      case 'list':
        final List<Object?> entries = values.list(asString(data['source']) ?? '[]') ?? const <Object?>[];
        final int size = asInt(data['pageSize']) ?? 6;
        final int last = math.max(1, (entries.length + size - 1) ~/ size) - 1;
        final int page = _pages[id] = (_pages[id] ?? 0).clamp(0, last);
        final JsonMap flow = asMap(data['flow']);
        final int columns = asInt(flow['columns']) ?? 3;
        final Place first = offset + Place(asDouble(flow['x']) ?? 0, asDouble(flow['y']) ?? 0, 0);
        for (final (int at, Object? entry) in entries.skip(page * size).take(size).indexed) {
          final Place cell = Place((at % columns) * (asDouble(flow['spacingX']) ?? 1), -(at ~/ columns) * (asDouble(flow['spacingY']) ?? 0.5), 0);
          yield _part('$id[$at]', component, asMap(data['template']), first + cell, values.withLocal(asString(data['var']) ?? 'entry', entry));
        }
      case 'tabs':
        final JsonList tabs = asList(data['tabs']);
        final double spacing = asDouble(data['spacing']) ?? 1;
        for (final (int at, Object? tab) in tabs.indexed) {
          yield _part('$id#$at', component, data, offset + Place(spacing * (at - (tabs.length - 1) / 2), 0, 0), values, tab: asMap(tab));
        }
      default:
        yield _part(id, component, data, offset, values);
    }
  }

  MenuPart _part(String key, JsonMap component, JsonMap data, Place local, GuiValues values, {JsonMap? tab}) {
    final MenuPart draft = MenuPart._(key, component, data, local, values, tab, const <String>[]);
    final String text = switch (draft.type) {
      'tabs' => tab?['label'] is String ? values.text(tab!['label']! as String) : asString(tab?['id']) ?? '',
      'slider' => values.text(asString(data['label']) ?? '{{ session.${asString(data['var']) ?? 'value'} }}'),
      _ => switch (icon(draft)) {
        {'type': 'text', 'text': final String text} => values.text(text),
        _ => '',
      },
    };
    return MenuPart._(key, component, data, local, values, tab, text.isEmpty ? const <String>[] : guiColorize(text).split('\n'));
  }

  /// Whether a toggle shows its true side. Its condition is read once; after
  /// that only clicks turn it.
  bool on(MenuPart part) => _on[part.key] ??= guiToggled(part.data, part.values, ignoreCase: true);
  void turn(MenuPart part, bool on) => _on[part.key] = on;

  /// The icon a piece shows now; null for tabs and sliders.
  JsonMap? icon(MenuPart part) => switch (part.type) {
    'button' || 'decoration' => asMap(part.data['icon']),
    'toggle' => asMap(on(part) ? part.data['trueIcon'] : part.data['falseIcon']),
    _ => null,
  };

  /// Turns every list: `next`, `prev` or the number of a page.
  void turnPage(String target) {
    _pages.updateAll((String list, int page) {
      final int next = switch (target.toLowerCase()) {
        'next' => page + 1,
        'prev' || 'previous' => page - 1,
        _ => RegExp(r'^[+-]?\d+$').hasMatch(target) ? int.parse(target) - 1 : page,
      };
      return math.max(0, next);
    });
  }

  /// The piece a viewer whose eye is at [eye] looks at along [look].
  MenuPart? aim(Place eye, Place look) {
    final Place normal = _forward;
    final double along = _dot(look, normal);
    // Never from behind, and not along the menu.
    if (along.abs() < 1e-6 || -(look.x * normal.x + look.z * normal.z) > 0) return null;
    String? aimed;
    double nearest = menuReach;
    for (final MenuPlane plane in planes()) {
      final double distance = _dot(plane.centre - eye, normal) / along;
      if (distance < 0 || distance >= nearest) continue;
      final Place hit = eye + look * distance - plane.centre;
      if (_dot(hit, _right).abs() < plane.width / 2 && hit.y.abs() < plane.height / 2) {
        aimed = plane.key;
        nearest = distance;
      }
    }
    return _parts.where((MenuPart part) => part.key == aimed).firstOrNull;
  }

  /// One tick of looking at [looked]: it rises, every other piece sinks.
  void hover(MenuPart? looked) {
    for (final MenuPart part in _parts) {
      final int ticks = _hover(part).ticks;
      final bool selected = part.key == looked?.key;
      final double step = ticks == 0 ? 1 : 1 / ticks;
      _risen[part.key] = ((_risen[part.key] ?? 0) + (selected ? step : -step)).clamp(0, 1);
      _hovered[part.key] = selected ? (_hovered[part.key] ?? 0) + 1 : 0;
    }
  }

  /// Whether another tick of looking at [looked] would change nothing.
  bool rests(MenuPart? looked) => _parts.every((MenuPart part) {
    if (part.key != looked?.key) return (_risen[part.key] ?? 0) == 0;
    final JsonMap? tooltip = part.data['tooltip'] is JsonMap ? asMap(part.data['tooltip']) : null;
    return _risen[part.key] == 1 && (tooltip == null || (_hovered[part.key] ?? 0) > (asInt(tooltip['delayTicks']) ?? 10));
  });

  List<MenuPlane> planes() => <MenuPlane>[
    for (final MenuPart part in _parts)
      if (part.clickable) _plane(part),
  ];

  MenuPlane _plane(MenuPart part) {
    final (double width, double height) = _size(part);
    final Place centre = _centre(part);
    final JsonMap? box = _hover(part).hitbox;
    if (box == null) return (key: part.key, centre: centre, width: width, height: height);
    return (
      key: part.key,
      centre: _placed(box['anchor'] == 'menu' ? origin : centre, _vector(box['offset'])),
      width: asDouble(box['width']) ?? width,
      height: asDouble(box['height']) ?? height,
    );
  }

  Place _centre(MenuPart part) => _placed(origin, part.local + _motion(part).offset);

  _Motion _motion(MenuPart part) {
    if (part.component['motion'] is! JsonMap) return (offset: Place.zero, scale: 1, ticks: 0);
    final JsonMap motion = asMap(part.component['motion']);
    double read(String field, double fallback) => switch (motion[field]) {
      final num constant => constant.toDouble(),
      final String source => switch (guiNumber(part.values.value(source))) {
        final double number when number.isFinite => number,
        _ => fallback,
      },
      _ => fallback,
    };
    return (
      offset: Place(read('x', 0), read('y', 0), read('z', 0)),
      scale: math.max(0.001, read('scale', 1)),
      ticks: (read('ticks', 3) + 0.5).floor().clamp(0, 59),
    );
  }

  static ({double highlight, int ticks, String easing, JsonMap? hitbox}) _hover(MenuPart part) {
    if (part.type != 'button' && part.type != 'toggle') return (highlight: 0, ticks: 0, easing: 'linear', hitbox: null);
    final JsonMap data = part.data;
    return (
      highlight: asDouble(data['highlightModifier']) ?? 0,
      ticks: asInt(data['hoverDurationTicks']) ?? 4,
      easing: asString(data['hoverEasing']) ?? 'ease_out_cubic',
      hitbox: data['hitbox'] is JsonMap ? asMap(data['hitbox']) : null,
    );
  }

  /// The size of a click before the piece's own box.
  (double, double) _size(MenuPart part) {
    final double scale = _motion(part).scale;
    final int rows = math.max(1, part.rows.length);
    double letters(double stretch) => math.max(0.3, part.rows.map((String row) => guiUnstyled(row).length).fold(0, math.max) * menuLetter * stretch);
    if (part.type == 'slider') return ((asDouble(part.data['width']) ?? 2) * scale, holoRow * _style(part.data).scaleY * scale);
    final JsonMap? shown = icon(part);
    if (shown == null) return (letters(1) * scale, holoRow * rows * scale);
    final HoloStyle style = _style(shown);
    return switch (shown['type']) {
      'entity' => ((asDouble(shown['width']) ?? 1) * scale, (asDouble(shown['height']) ?? 1) * scale),
      'item' || 'playerHead' || 'block' => (0.75 * style.scaleX * scale, 0.75 * style.scaleY * scale),
      _ => (letters(style.scaleX) * scale, holoRow * style.scaleY * rows * scale),
    };
  }

  static HoloStyle _style(JsonMap owner) => HoloStyle.of(owner['style'], HoloStyle.menu);

  /// What the client draws now, by slot; the click boxes end in `:box`.
  Map<String, HoloPiece> pieces() => <String, HoloPiece>{
    for (final MenuPart part in _parts) ..._drawn(part),
    for (final MenuPlane plane in planes()) '${plane.key}:box': _box(plane),
  };

  static HoloBox _box(MenuPlane plane) {
    final double width = plane.width.clamp(0.05, 64), height = plane.height.clamp(0.05, 64);
    return HoloBox(plane.centre - Place(0, height / 2, 0), width, height);
  }

  Map<String, HoloPiece> _drawn(MenuPart part) {
    final _Motion motion = _motion(part);
    final double lift = _hover(part).highlight * _eased(_hover(part).easing, _risen[part.key] ?? 0);
    final Place centre = _centre(part) - _forward * lift;
    final double scale = motion.scale;
    final JsonMap? shown = icon(part);
    final HoloText? text = shown == null || shown['type'] == 'text' ? _text(part.rows, _style(shown ?? part.data), centre, scale, motion.ticks) : null;
    return <String, HoloPiece>{
      part.key: ?text,
      if (shown != null)
        ...switch (shown['type']) {
          'item' || 'playerHead' => _item(part, shown, centre, motion),
          'block' => <String, HoloPiece>{part.key: _block(shown, centre, motion)},
          'entity' => <String, HoloPiece>{
            part.key: HoloEntity(
              centre - Place(0, (asDouble(shown['height']) ?? 1) * scale / 2, 0),
              normalizeMinecraftId(asString(shown['entity'])),
              yaw: yaw + 180,
            ),
          },
          _ => const <String, HoloPiece>{},
        },
      '${part.key}:tooltip': ?_tooltip(part, centre),
    };
  }

  HoloText? _text(List<String> rows, HoloStyle style, Place centre, double scale, int ticks) {
    if (rows.isEmpty) return null;
    final Place at = centre - Place(0, holoRow * style.scaleY * scale * rows.length / 2, 0);
    return HoloText(at, rows.join('\n'), yaw: yaw + 180, style: style, scale: _scaled(style, scale), ticks: ticks);
  }

  static Place _scaled(HoloStyle style, double scale) => Place(style.scaleX, style.scaleY, style.scaleZ) * scale;

  Map<String, HoloPiece> _item(MenuPart part, JsonMap icon, Place centre, _Motion motion) {
    final WindowItem item = WindowItem.of(icon, part.values);
    final HoloStyle style = _style(icon);
    final double scale = motion.scale;
    final String count = part.values.text(asString(icon['countFormat']) ?? '{count}').replaceAll('{count}', '${item.count}');
    return <String, HoloPiece>{
      part.key: HoloItem(
        centre - Place(0, 0.05 * scale, 0),
        item,
        pose: item.head == null ? HoloItemPose.gui : HoloItemPose.head,
        yaw: yaw + 180,
        style: style,
        scale: _scaled(style, scale),
        ticks: motion.ticks,
      ),
      if (item.count > 1)
        '${part.key}:count': HoloText(
          centre - Place(0, 0.37 * scale + holoRow / 2, 0),
          guiColorize(count),
          yaw: yaw + 180,
          style: HoloStyle.menu,
          scale: Place(scale, scale, scale),
          ticks: motion.ticks,
        ),
    };
  }

  HoloBlock _block(JsonMap icon, Place centre, _Motion motion) {
    final HoloStyle style = _style(icon);
    final double size = 0.75 * motion.scale;
    return HoloBlock(
      centre - Place(0, 0.05 * motion.scale, 0),
      normalizeMinecraftId(asString(icon['block'])),
      yaw: yaw + 180,
      style: style,
      scale: _scaled(style, size),
      move: Place(-size / 2, -size / 2, -size / 2),
      ticks: motion.ticks,
    );
  }

  HoloText? _tooltip(MenuPart part, Place centre) {
    if (part.type != 'button' || part.data['tooltip'] is! JsonMap) return null;
    final JsonMap tooltip = asMap(part.data['tooltip']);
    if ((_hovered[part.key] ?? 0) <= (asInt(tooltip['delayTicks']) ?? 10)) return null;
    final List<String> rows = <String>[for (final String line in jsonStrings(tooltip['lines'])) guiColorize(part.values.text(line))];
    final double above = _size(part).$2 / 2 + 0.08 + holoRow * rows.length / 2;
    return _text(rows, _style(tooltip), centre + Place(0, above, 0) - _forward * 0.05, 1, 0);
  }
}

/// The value of a slider after a click: a step up, down with the right button,
/// five steps with shift. [value] is what the session holds.
String menuSlid(JsonMap slider, String? value, {bool right = false, bool shift = false}) {
  final double least = asDouble(slider['min']) ?? 0, most = asDouble(slider['max']) ?? 100;
  final double current = value == null ? least : double.tryParse(value.trim()) ?? least;
  final double step = (asDouble(slider['step']) ?? 1) * (shift ? 5 : 1) * (right ? -1 : 1);
  return previewStringify((current + step).clamp(least, most));
}

double _dot(Place a, Place b) => a.x * b.x + a.y * b.y + a.z * b.z;

Place _vector(Object? json) => switch (json) {
  [final num x, final num y, final num z] => Place(x.toDouble(), y.toDouble(), z.toDouble()),
  _ => Place.zero,
};

double _eased(String easing, double t) => switch (easing) {
  'linear' => t,
  'ease_in_out_cubic' => t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2,
  'back_out' => 1 + 2.70158 * math.pow(t - 1, 3) + 1.70158 * math.pow(t - 1, 2),
  _ => 1 - math.pow(1 - t, 3).toDouble(),
};

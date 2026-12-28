import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/named_ids.dart' show facingWords;
import '../form/choice_field.dart';
import '../form/on_off.dart';
import '../form/setting_group.dart';
import '../form/setting_row.dart';
import '../pick/pick_field.dart';
import 'place_rows.dart';

/// How a part that floats in the world is drawn, with the keys of a `style`.
enum StylePart {
  facing('Facing and size', <String, String>{'billboard': 'Facing', 'scaleX': 'Scale', 'scaleY': 'Scale', 'scaleZ': 'Scale', 'viewRange': 'View range'}),
  text('Text', <String, String>{
    'textAlignment': 'Alignment', 'lineWidth': 'Line width', 'textOpacity': 'Text opacity', //
    'backgroundArgb': 'Background', 'shadow': 'Text shadow', 'seeThrough': 'Seen through blocks',
  }),
  light('Light, shadow and glow', <String, String>{
    'blockLight': 'Block light', 'skyLight': 'Sky light', //
    'shadowRadius': 'Shadow radius', 'shadowStrength': 'Shadow strength', 'glowColor': 'Glow color',
  }),

  /// Read by nothing yet, so it shows only where a file has it.
  culling('Culling', <String, String>{'cullingWidth': 'Culling width', 'cullingHeight': 'Culling height'});

  const StylePart(this.label, this.labels);

  final String label;

  /// The name of every setting by its key.
  final Map<String, String> labels;

  Iterable<String> get keys => labels.keys;
}

/// The groups of the style at [path], which leaves the file with its last
/// value. [facing] and [through] are what counts here while nothing is set.
List<Widget> styleGroups(FileContext file, String path, {int depth = 0, String facing = 'fixed', bool through = false, bool opens = false}) {
  final FileContext inner = file.tidy(path);
  final List<String> set = asMap(file.at(path)).keys.toList();
  return <Widget>[
    for (final StylePart part in StylePart.values)
      if (part != StylePart.culling || part.keys.any(set.contains))
        SettingGroup(
          inner,
          label: part.label,
          id: '$path ${part.label}',
          depth: depth,
          startsOpen: opens && (part == StylePart.facing || part == StylePart.text),
          paths: <String>[for (final String key in part.keys) childPath(path, key)],
          summary: () {
            final int count = part.keys.where((String key) => inner.at(childPath(path, key)) != null).length;
            return count == 0 ? 'Not set' : (opens ? null : 'Set $count');
          },
          rows: () => _rows(inner, path, part, facing, through),
        ),
  ];
}

/// The same groups under one name, for a part that has more to say than its
/// style.
SettingGroup styleGroup(FileContext file, String path, {String label = 'Style', int depth = 1, String facing = 'fixed', bool through = false}) => SettingGroup(
      file,
      label: label,
      id: path,
      depth: depth,
      paths: <String>[path],
      summary: () => switch (asMap(file.at(path)).length) {
            0 => 'Not set',
            final int count => 'Set $count',
          },
      rows: () => styleGroups(file, path, depth: depth + 1, facing: facing, through: through),
    );

List<Widget> _rows(FileContext file, String path, StylePart part, String facing, bool through) {
  String at(String key) => childPath(path, key);
  String name(String key) => part.labels[key]!;
  return switch (part) {
    StylePart.facing => <Widget>[
        ChoiceRow<String>(file, at('billboard'), label: name('billboard'), standard: facing, keepsStandard: true, tip: 'Fixed keeps its direction. The others turn to the player.', options: <Pick<String>>[for (final MapEntry<String, String> each in facingWords.entries) Pick<String>(each.key, each.value)]),
        PartsRow(file, <String>[at('scaleX'), at('scaleY'), at('scaleZ')], label: name('scaleX'), standards: const <double>[1, 1, 1], min: 0.01, max: 64),
        NumberRow(file, at('viewRange'), label: name('viewRange'), standard: 1, min: 0, step: 0.1, tip: 'A multiple of the view distance.'),
      ],
    StylePart.text => <Widget>[
        ChoiceRow<String>(file, at('textAlignment'), label: name('textAlignment'), standard: 'center', options: const <Pick<String>>[
          Pick<String>('left', 'Left'),
          Pick<String>('center', 'Center'),
          Pick<String>('right', 'Right'),
        ]),
        NumberRow(file, at('lineWidth'), label: name('lineWidth'), unit: 'px', whole: true, min: 1, max: 16384, step: 10, placeholder: 'Default', tip: 'Longer text goes on in the next line.'),
        NumberRow(file, at('textOpacity'), label: name('textOpacity'), whole: true, min: 0, max: 255, standard: 255, step: 5),
        ColorRow(file, at('backgroundArgb'), label: name('backgroundArgb')),
        _YesNoRow(file, at('shadow'), label: name('shadow')),
        _YesNoRow(file, at('seeThrough'), label: name('seeThrough'), standard: through),
      ],
    StylePart.light => <Widget>[
        NumberRow(file, at('blockLight'), label: name('blockLight'), whole: true, min: 0, max: 15, placeholder: 'From the world', tip: 'Set block light and sky light together.'),
        NumberRow(file, at('skyLight'), label: name('skyLight'), whole: true, min: 0, max: 15, placeholder: 'From the world'),
        NumberRow(file, at('shadowRadius'), label: name('shadowRadius'), unit: 'blocks', min: 0, max: 64, step: 0.1, placeholder: 'Default'),
        NumberRow(file, at('shadowStrength'), label: name('shadowStrength'), min: 0, max: 1, step: 0.1, placeholder: 'Default'),
        ColorRow(file, at('glowColor'), label: name('glowColor')),
      ],
    StylePart.culling => <Widget>[
        NumberRow(file, at('cullingWidth'), label: name('cullingWidth'), min: 0, max: 4096, note: 'Not used yet'),
        NumberRow(file, at('cullingHeight'), label: name('cullingHeight'), min: 0, max: 4096, note: 'Not used yet'),
      ],
  };
}

/// A setting that is on, off, or left to what counts otherwise.
class _YesNoRow extends StatelessWidget implements SettingPlace {
  const _YesNoRow(this.file, this.path, {required this.label, this.standard});

  final FileContext file;
  final String path, label;

  /// What counts while the file has nothing; null when only the game knows.
  final bool? standard;

  @override
  Iterable<String> get places => <String>[path];

  @override
  Widget build(BuildContext context) {
    final Object? value = file.at(path);
    return SettingRow(
      file,
      path,
      label: label,
      control: (String id) => OnOffOrLeft(id: id, label: label, value: value is bool ? value : null, standard: standard, onChanged: (bool? next) => file.edit(path, next, step: changeStep(label))),
    );
  }
}

/// A color with its transparency, which the file has as `#AARRGGBB`.
class ColorRow extends StatefulWidget implements SettingPlace {
  const ColorRow(this.file, this.path, {required this.label, this.tip, super.key});

  final FileContext file;
  final String path, label;
  final String? tip;

  @override
  Iterable<String> get places => <String>[path];

  @override
  State<ColorRow> createState() => _ColorRowState();
}

class _ColorRowState extends State<ColorRow> {
  String? _fault;

  static String _write(Color color) => '#${color.value.toRadixString(16).padLeft(8, '0').toUpperCase()}';

  @override
  Widget build(BuildContext context) {
    final FileContext file = widget.file;
    return SettingRow(
      file,
      widget.path,
      label: widget.label,
      tip: widget.tip,
      fault: _fault,
      control: (String id) => WorkColor(
        id: id,
        label: widget.label,
        alpha: true,
        value: WorkColor.read(asString(file.at(widget.path)) ?? ''),
        placeholder: 'Default',
        onProblem: (String? fault) => setState(() => _fault = fault),
        onChanged: (Color? next) => file.edit(widget.path, next == null ? null : _write(next), step: changeStep(widget.label), coalesce: widget.path),
        onSettled: file.store.endStep,
      ),
    );
  }
}

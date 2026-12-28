import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_layout.dart';
import '../../logic/gui/gui_text.dart' show guiPlainText;
import '../../logic/gui/gui_validation.dart' show chestSize;
import '../../logic/inspect/named_ids.dart' show idName;

/// Letters that a new key takes, in this order.
const String keyPool = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789#@*+=';

/// What a new key and a slot of its own start with.
JsonMap blankKey() => <String, Object?>{
      'type': 'decoration',
      'icon': <String, Object?>{'type': 'item', 'item': 'minecraft:stone'},
    };

const String variantsPath = r'$.variants';

/// What the window, the dock and the header of one chest GUI share. It stays
/// while the page is open.
final class ChestWork {
  ChestWork._();

  static final Expando<ChestWork> _kept = Expando<ChestWork>();

  static ChestWork of(FileContext file) => _kept[file.state] ??= ChestWork._();

  int _slot = 0;
  String? _brush;

  /// The row of the variant that the window shows. It follows the variant
  /// when the order changes.
  String? _variant;
  bool _plays = false;
  int _asked = 0;

  /// Somebody asked for a place of the file. Answers false for a [request]
  /// that was followed before.
  bool asked(int request) {
    if (request == _asked) return false;
    _asked = request;
    return true;
  }
}

/// One chest GUI as it shows now: the picked slot, the variant and the letter
/// that a press paints.
final class ChestView {
  ChestView._(this.file, this.slot, this.variant, this.brush);

  factory ChestView(FileContext file) {
    final ChestWork work = ChestWork.of(file);
    final JsonMap json = asMap(file.document.json);
    final List<Object?> variants = asList(json['variants']);
    final int at = work._variant == null ? -1 : file.state.lists.of(variantsPath, variants).indexOf(work._variant!);
    final int? variant = at < 0 ? null : at;
    final (int width, int rows) = chestSize(asString(json['resolution']));
    final int slot = work._slot < width * rows ? work._slot : 0;
    final ChestView view = ChestView._(file, slot, variant, null);
    final String? brush = work._brush;
    return brush != null && (brush == ' ' || view.letters.contains(brush)) ? ChestView._(file, slot, variant, brush) : view;
  }

  final FileContext file;
  final int slot;
  final int? variant;

  /// The letter that fills the slots under a press, a space for none, or null
  /// while a press picks a slot.
  final String? brush;

  ChestWork get _work => ChestWork.of(file);
  void _change(void Function() edit) => file.editor.view.change(edit);

  JsonMap get json => asMap(file.document.json);
  (int, int) get size => chestSize(asString(json['resolution']));
  late final ChestLayout layout = layoutChest(json, variant: variant);

  /// Whether presses do what they do in the game.
  bool get plays => _work._plays;

  /// What a [Watch] compares to draw again.
  (int, int?, String?, bool) get now => (slot, variant, brush, plays);

  void pick(int slot) => _change(() => _work._slot = slot);
  void show(int? variant) => _change(() => _work._variant = variant == null ? null : file.state.lists.of(variantsPath, asList(json['variants']))[variant]);
  void play(bool on) => _change(() => _work._plays = on);
  void paintWith(String? letter) => _change(() => _work._brush = letter);

  /// The same without telling anybody, for a request that is followed while
  /// the page is drawn.
  void turnTo({int? slot, int? variant}) {
    _work._plays = false;
    if (slot != null) _work._slot = slot;
    _work._variant = variant == null ? null : file.state.lists.of(variantsPath, asList(json['variants']))[variant];
  }

  String nameOf(int variant) => variantName(asList(json['variants'])[variant], variant);

  /// Where the shown window has [field]: `title`, `mask`, `keys` or `slots`.
  String place(String field) => formatPath(<JsonStep>[...chestFieldOwner(json, variant, field), field]);

  /// Where an edit of the shown window writes [field].
  String target(String field) => variant == null ? '\$.$field' : '$variantsPath[$variant].presentation.$field';

  /// Whether the shown variant takes [field] from the base window.
  bool takes(String field) => variant != null && chestFieldOwner(json, variant, field).isEmpty;

  /// Gives the shown variant its own copy of [field].
  void own(String field) => file.latest.edit(target(field), variantFieldStart(asMap(file.latest.document.json), field), step: 'replace the $field in ${nameOf(variant!)}');

  JsonMap get keys => asMap(file.at(place('keys')));
  String? get listLetter => asMap(json['list'])['template'] is JsonMap ? asString(asMap(json['list'])['area']) : null;

  /// The letters that mean something: those of the keys and that of the list.
  List<String> get letters => <String>[...keys.keys, if (listLetter case final String letter when letter.isNotEmpty && !keys.containsKey(letter)) letter];

  /// Letters of the mask that draw nothing.
  List<String> get unknown {
    final Set<String> known = letters.toSet();
    return <String>[for (final String letter in <String>{for (final ChestCell cell in layout.cells) ?cell.maskChar}) if (!known.contains(letter)) letter];
  }

  /// What [letter] draws, in a few words.
  String letterName(String letter) => keys.containsKey(letter) ? keyName(asMap(keys[letter]), letter) : (letter == listLetter ? 'List' : 'No key');

  /// The rows of the mask as wide and as many as those of the window.
  static List<String> _mask(JsonMap json, int? variant) {
    final (int width, int rows) = chestSize(asString(json['resolution']));
    final List<Object?> mask = asList(readIn(json, <JsonStep>[...chestFieldOwner(json, variant, 'mask'), 'mask']));
    return <String>[for (int row = 0; row < rows; row++) (row < mask.length && mask[row] is String ? mask[row]! as String : '').padRight(width).substring(0, width)];
  }

  /// Fits the mask to the window.
  void fitMask() => file.latest.edit(place('mask'), _mask(asMap(file.latest.document.json), variant), step: 'fit the mask');

  /// Puts [letter] at [slot] of the mask. A stroke is one step of Undo.
  void paint(int slot, String letter) {
    final FileContext now = file.latest;
    final JsonMap json = asMap(now.document.json);
    final List<String> mask = _mask(json, variant);
    final int width = size.$1, row = slot ~/ width, column = slot % width;
    if (row >= mask.length || mask[row][column] == letter) return;
    mask[row] = mask[row].replaceRange(column, column + 1, letter);
    now.edit(target('mask'), mask, step: letter == ' ' ? 'empty slots' : 'paint $letter', coalesce: 'mask-paint');
  }

  void endStroke() => file.store.endStep();

  /// Takes out what [slot] has of its own. Slots of the base window go with
  /// the last one of them. A variant keeps its empty map, which says that it
  /// has none.
  void useMask(int slot) {
    final String slots = place('slots');
    (slots == r'$.slots' ? file.latest.tidy(slots) : file.latest).edit(childPath(slots, '$slot'), null, step: 'use the mask');
  }

  /// What Delete does: a slot of its own goes back to the mask, and the mask
  /// loses its letter there.
  void empty(int slot) {
    if (layout.cell(slot).source == ChestCellSource.slot) return useMask(slot);
    paint(slot, ' ');
    endStroke();
  }

  /// Gives the key [from] another letter, in the masks that it draws as well.
  void renameKeyLetter(String from, String to) {
    final FileContext now = file.latest;
    final JsonMap json = asMap(now.document.json);
    List<String> renamed(Object? mask) => <String>[for (final Object? row in asList(mask)) '${row ?? ''}'.replaceAll(from, to)];
    final Map<String, Object?> edits = <String, Object?>{place('keys'): renameKey(asMap(now.at(place('keys'))), from, to)};
    if (variant != null && !takes('keys')) {
      edits[target('mask')] = renamed(now.at(place('mask')));
    } else {
      if (json['mask'] is List<Object?>) edits[r'$.mask'] = renamed(json['mask']);
      for (final (int at, Object? each) in asList(json['variants']).indexed) {
        final JsonMap own = asMap(asMap(each)['presentation']);
        if (own['mask'] is List<Object?> && !own.containsKey('keys')) edits['$variantsPath[$at].presentation.mask'] = renamed(own['mask']);
      }
    }
    now.editAll(edits, step: 'rename key');
  }

  /// The first letter that is still free, or null.
  String? get freeLetter => keyPool.split('').where((String letter) => !letters.contains(letter)).firstOrNull;

  /// Makes a key for [letter] and leads to its settings.
  void addKey(String letter) {
    final FileContext now = file.latest;
    final String keys = place('keys');
    now.expect(childPath(keys, letter));
    now.edit(childPath(keys, letter), blankKey(), step: 'add key');
  }
}

String variantName(Object? variant, int index) {
  final String id = asString(asMap(variant)['id']) ?? '';
  return id.isEmpty ? 'variant ${index + 1}' : id;
}

/// The name of an icon of a key, else its item, else its letter.
String keyName(JsonMap key, String letter) {
  final JsonMap icon = componentIcon(key);
  final String name = guiPlainText(asString(icon['name']) ?? '').trim();
  if (name.isNotEmpty) return name;
  final String? item = asString(icon['type']) == 'playerHead' ? 'minecraft:player_head' : asString(icon['item']);
  return item == null || item.isEmpty || item.contains('{{') ? 'Key $letter' : idName(item);
}

import '../../frame/editor_view.dart' show FileState;
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/offline/document_fixes.dart' show parseJsonPath;

/// Which lines of a hologram the form shows, so that the picture shows them
/// as well.
extension ShownLines on FileState {
  static const String _page = r'shown $.pages', _variant = r'shown $.variants';

  /// The index of the page or of the variant that is worked on, or null.
  int? get shownPage => pages[_page];
  int? get shownVariant => pages[_variant];

  /// Without either the lines of the hologram itself are worked on.
  void showLines({int? page, int? variant}) {
    pages.remove(_page);
    pages.remove(_variant);
    if (page != null) pages[_page] = page;
    if (variant != null) pages[_variant] = variant;
  }
}

const String pagesPath = r'$.pages', variantsPath = r'$.variants';

/// "page1", or "page 2" for one without a name.
String partName(Object? part, String noun, int index) {
  final String id = asString(asMap(part)['id']) ?? '';
  return id.isEmpty ? '$noun ${index + 1}' : id;
}

/// Whose lines the form and the picture of a hologram show: its own, those of
/// a page or those of a variant.
final class HologramView {
  const HologramView._(this.file, this.page, this.variant);

  final FileContext file;
  final int? page, variant;

  /// The row of the page or the variant, so that it stays the shown one when
  /// it moves.
  static final Expando<String> _rows = Expando<String>();

  static List<String> _ids(FileContext file, String path) => file.state.lists.of(path, asList(file.at(path)));

  factory HologramView.of(FileContext file) {
    final FileState state = file.state;
    final List<String> pages = _ids(file, pagesPath), variants = _ids(file, variantsPath);
    _turnToWanted(file, pages, variants);
    if (_rows[state] case final String row) {
      // A row that is not there is one that was removed, or that comes with
      // the edit that is under way.
      final int page = pages.indexOf(row), variant = variants.indexOf(row);
      if ((page < 0 ? null : page) != state.shownPage || (variant < 0 ? null : variant) != state.shownVariant) {
        state.showLines(page: page < 0 ? null : page, variant: variant < 0 ? null : variant);
        // The picture may have drawn the other lines by now.
        file.editor.window.afterBuild(() => file.editor.view.change(() {}));
      }
    }
    final int? variant = state.shownVariant;
    // A hologram with pages never shows its own lines.
    return HologramView._(file, state.shownPage ?? (variant == null && pages.isNotEmpty ? 0 : null), variant);
  }

  /// Shows the lines that hold the place somebody asked to see.
  static void _turnToWanted(FileContext file, List<String> pages, List<String> variants) {
    final String? row = switch (file.wanted == null ? null : parseJsonPath(file.wanted!)) {
      <JsonStep>['pages', final int at, 'lines', ...] => pages.elementAtOrNull(at),
      <JsonStep>['variants', final int at, 'presentation', 'lines', ...] => variants.elementAtOrNull(at),
      _ => null,
    };
    if (row != null) _rows[file.state] = row;
  }

  /// The part of the file that has the lines.
  String get owner => page != null ? indexPath(pagesPath, page!) : (variant != null ? '${indexPath(variantsPath, variant!)}.presentation' : r'$');
  String get lines => childPath(owner, 'lines');

  /// The variant has other looks but the lines of the hologram.
  bool get takesLines => variant != null && !asMap(file.at(owner)).containsKey('lines');

  /// What a new variant starts with.
  static List<Object?> firstLines(JsonMap json) => asList(deepCopy(asList(json['pages']).isEmpty ? json['lines'] : asMap(asList(json['pages']).first)['lines']));

  String get key => page != null ? 'page:$page' : (variant != null ? 'variant:$variant' : 'own');

  /// Every choice by its key.
  static Map<String, String> choices(FileContext file) {
    final List<Object?> pages = asList(file.at(pagesPath)), variants = asList(file.at(variantsPath));
    return <String, String>{
      if (pages.isEmpty) 'own': 'Hologram',
      for (final (int at, Object? each) in pages.indexed) 'page:$at': _titled('Page', partName(each, 'page', at)),
      for (final (int at, Object? each) in variants.indexed) 'variant:$at': _titled('Variant', partName(each, 'variant', at)),
    };
  }

  /// "Page news", but "Page1" for a page that is named so already.
  static String _titled(String noun, String name) => name.toLowerCase().startsWith(noun.toLowerCase()) ? '$noun${name.substring(noun.length)}' : '$noun $name';

  static void show(FileContext file, String key) {
    final List<String> parts = key.split(':');
    final int? at = parts.length < 2 ? null : int.parse(parts[1]);
    file.editor.view.change(() {
      _rows[file.state] = switch (parts.first) { 'page' => _ids(file, pagesPath).elementAtOrNull(at!), 'variant' => _ids(file, variantsPath).elementAtOrNull(at!), _ => null };
      file.state.showLines(page: parts.first == 'page' ? at : null, variant: parts.first == 'variant' ? at : null);
    });
  }

  /// Turns to the page or the variant that the next edit adds to [path].
  static void showNext(FileContext file, String path) => _rows[file.state] = file.state.lists.next(path);

  @override
  bool operator ==(Object other) => other is HologramView && other.page == page && other.variant == variant && identical(other.file, file);

  @override
  int get hashCode => Object.hash(page, variant);
}

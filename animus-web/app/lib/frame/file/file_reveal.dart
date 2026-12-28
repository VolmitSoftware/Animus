import 'package:arcane_ui/arcane_ui.dart';

import '../../logic/gui/gui_json.dart';
import '../../logic/offline/document_fixes.dart' show parseJsonPath;
import '../../logic/page/setting_index.dart';
import '../../state/workspace_route.dart';
import '../editor_scope.dart';
import '../reveal.dart';
import 'file_editor.dart';
import 'open_file.dart';

/// Leads to the field that somebody asked to see: turns to its tab, waits
/// until groups and rows have opened, scrolls there and gives it the focus.
final class FileReveal {
  FileReveal(this._editor);

  final Editor _editor;
  int? _asked;
  bool _gone = false;

  /// A group that opens draws its rows in the next frame, and rows inside of
  /// them one later.
  static const int _tries = 4;

  /// Called while the open file is built.
  void follow(FileContext file) {
    final int asked = _editor.reveal.asked;
    final String? wanted = file.wanted;
    if (wanted == null || asked == _asked) return;
    // An edit shows once it is stored, which builds the file again.
    if (_editor.reveal.expected && !_holds(file.document.json, wanted)) return;
    _asked = asked;
    _editor.window.afterBuild(() => _turn(asked));
  }

  void dispose() => _gone = true;

  static bool _holds(Object? json, String path) {
    final List<JsonStep>? steps = parseJsonPath(path);
    if (steps == null || steps.isEmpty) return true;
    final Object? around = readIn(json, steps.sublist(0, steps.length - 1));
    return switch (steps.last) {
      final int at => around is List<Object?> && at < around.length,
      final String key => around is Map<String, Object?> && around.containsKey(key),
      _ => false,
    };
  }

  FileContext? _file(int asked) {
    final FileContext? file = _gone || asked != _editor.reveal.asked ? null : _editor.open.context;
    return file?.wanted == null ? null : file;
  }

  void _turn(int asked) {
    final FileContext? file = _file(asked);
    if (file == null) return;
    final String wanted = file.wanted!;
    final DocumentRoute route = _editor.file!;
    final SettingEntry? entry = entryAt(file.settings, wanted);
    if (entry != null) {
      final bool hidden = entry.advanced && !file.advanced;
      final bool left = file.finding && !file.found!.has(wanted);
      if (hidden || left || _editor.view.dockDrawer) {
        _editor.view.change(() {
          if (hidden) file.state.showsAdvanced = true;
          if (left) {
            file.state.find = '';
            file.state.onlySet = false;
          }
          _editor.view.dockDrawer = false;
        });
      }
      final FileContext now = _file(asked) ?? file;
      final FileTab? tab = tabAt(now, wanted);
      if (!now.finding && tab != null && (tab.slug != now.tab?.slug || phoneDock(now) != null || route.view == ViewMode.code)) {
        _editor.go(DocumentRoute(route.workspaceId, route.kind, route.documentId, route.view == ViewMode.split ? ViewMode.split : ViewMode.visual, tab.slug), replace: true);
      }
    } else if (phoneDock(file) != null) {
      // The form of a kind without a list of settings is its first tab.
      if (formTabs(file).firstOrNull case final FileTab first) _editor.go(route.withTab(first.slug), replace: true);
    }
    _editor.window.afterBuild(() => _show(asked, 0));
  }

  void _show(int asked, int pass) {
    final FileContext? file = _file(asked);
    if (file == null) return;
    final String wanted = file.wanted!;
    final (String, String)? place = _placeOn(file, wanted);
    if (place?.$1 != wanted && pass < _tries) {
      _editor.window.afterBuild(() => _show(asked, pass + 1));
      return;
    }
    final bool known = place?.$1 == wanted || entryAt(file.settings, wanted) != null || file.settings.isEmpty;
    if (place == null || !known) {
      _code(file);
      return;
    }
    final PageWindow window = _editor.window;
    window.reveal(place.$2, nearest: true);
    final String field = '${place.$2}-field';
    if (window.scrollOf(field) != null) {
      // The name belongs to a control or to the box around one.
      if (!window.holdsFocus(field)) window.moveFocus(<String>[field], 1);
      if (!window.holdsFocus(field)) window.focus(field, scrolls: false);
    } else if (place.$2.contains('#')) {
      window.focus(place.$2, scrolls: false);
    } else {
      window.moveFocus(<String>[place.$2], 1);
    }
    _editor.reveal.shown(place.$1);
  }

  /// A place without a row of its own is shown in the code, which Simple does
  /// not have.
  void _code(FileContext file) {
    final DocumentRoute route = _editor.file!;
    if (!_editor.advanced) {
      _editor.reveal.shown(null);
    } else if (route.view != ViewMode.code && route.view != ViewMode.split) {
      _editor.go(route.withView(ViewMode.code), replace: true);
    }
  }

  /// The row on the page that is or holds [wanted], the innermost one.
  (String path, String id)? _placeOn(FileContext file, String wanted) {
    final List<JsonStep>? steps = parseJsonPath(wanted);
    if (steps == null) return null;
    for (int length = steps.length; length > 0; length--) {
      final String path = formatPath(steps.sublist(0, length));
      final JsonStep last = steps[length - 1];
      final String? row = last is int ? file.state.lists.nameAt(formatPath(steps.sublist(0, length - 1)), last) : null;
      for (final String id in <String>[fieldId(path), ?row]) {
        if (_editor.window.scrollOf(id) != null) return (path, id);
      }
    }
    return null;
  }
}

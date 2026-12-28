import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart' show KeyPress;
import 'package:arcane_ui/workbench.dart';

import '../logic/page/shortcuts.dart';
import 'editor_scope.dart';

/// The key of the page [key] with what it does right now.
WorkShortcut shortcutOf(Editor editor, PageKey key) => WorkShortcut(
      key.keys,
      key.label,
      also: key.also,
      action: _action(editor, key),
    );

void Function()? _action(Editor editor, PageKey key) {
  final bool inside = editor.inWorkspace;
  return switch (key) {
    PageKey.search => () => editor.view.change(() => editor.view.searching = true),
    PageKey.shortcuts => () => editor.view.change(() => editor.view.shortcuts = true),
    PageKey.undo => inside && editor.store.canUndo ? () => unawaited(editor.actions.undo()) : null,
    PageKey.redo => inside && editor.store.canRedo ? () => unawaited(editor.actions.redo()) : null,
    PageKey.save => inside ? () => unawaited(editor.actions.save()) : null,
    PageKey.newFile => inside ? editor.actions.newFile : null,
    PageKey.npcs => inside ? editor.actions.focusCast : null,
    PageKey.sideColumn => inside ? editor.actions.toggleSide : null,
    PageKey.dock => inside && editor.place == Place.file ? editor.actions.toggleDock : null,
  };
}

/// Undo and Redo in the fields of a form. Each key there is an edit of the
/// file, and the browser's own history would only write over it.
bool undoKeys(Editor editor, KeyPress press) {
  if (!press.typing || press.covered) return false;
  for (final (PageKey key, bool can, Future<void> Function() act) in <(PageKey, bool, Future<void> Function())>[
    (PageKey.undo, editor.store.canUndo, editor.actions.undo),
    (PageKey.redo, editor.store.canRedo, editor.actions.redo),
  ]) {
    if (!WorkShortcut(key.keys, key.label, also: key.also, restsWhileTyping: false).matches(press)) continue;
    if (can) unawaited(act());
    return true;
  }
  return false;
}

/// Every key of the page, for `WorkPage.onKey`.
WorkShortcuts pageShortcuts(Editor editor) => WorkShortcuts(<WorkShortcut>[for (final PageKey key in PageKey.values) shortcutOf(editor, key)]);

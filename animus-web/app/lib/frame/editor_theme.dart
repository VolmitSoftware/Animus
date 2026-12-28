import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import 'editor_scope.dart';
import 'editor_view.dart';

final ArcaneTheme _theme = workbenchTheme('Animus', WorkAccent.pink);

/// One object each, as a new theme draws the whole page again. `boot.js`
/// paints the ground of the same two before the program is there.
final ArcaneTheme lightTheme = _theme.preferences();
final ArcaneTheme darkTheme = _theme.preferences(dark: true);

/// The picked theme, or that of the system until one is picked.
bool isDark(Editor editor) => switch (editor.view.theme) {
      ThemeChoice.light => false,
      ThemeChoice.dark => true,
      ThemeChoice.system => editor.host.page.dark,
    };

ArcaneTheme themeOf(Editor editor) => isDark(editor) ? darkTheme : lightTheme;

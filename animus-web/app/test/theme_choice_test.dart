import 'dart:io';

import 'package:arcane_ui/arcane_ui.dart' show ArcaneTheme, Color;
import 'package:arcane_ui/workbench.dart';
import 'package:test/test.dart';

void main() {
  test('should make the same choice before paint in boot.js', () {
    final String boot = File('../web/web/boot.js').readAsStringSync();
    expect(boot, contains("matchMedia('(prefers-color-scheme: light)')"));
    expect(boot, isNot(contains("mode = 'dark'; }")), reason: 'no fixed dark default before a theme is picked');
  });

  test('should paint the grounds of the theme before the program is there', () {
    final String boot = File('../web/web/boot.js').readAsStringSync();
    final String style = File('../web/web/page.css').readAsStringSync();
    final ArcaneTheme theme = workbenchTheme('Animus', WorkAccent.pink);
    String hex(Color color) => '#${(color.value & 0xffffff).toRadixString(16).padLeft(6, '0')}';
    final String light = hex(WorkColors(theme.preferences()).editor), dark = hex(WorkColors(theme.preferences(dark: true)).editor);
    expect(boot, contains("light ? '$light' : '$dark'"));
    expect(style, contains('html { background: $light;'));
    expect(style, contains('html.dark { background: $dark;'));
  });
}

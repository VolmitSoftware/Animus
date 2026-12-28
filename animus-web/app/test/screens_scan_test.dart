import 'dart:io';

import 'package:test/test.dart';

/// Colors belong to the theme. Those of the game stand in one file.
const String _gameColors = 'lib/parts/game_colors.dart';

final RegExp _dash = RegExp('\u2014');
final RegExp _emoji = RegExp('[\u{1F000}-\u{1FFFF}\u2600-\u27BF]', unicode: true);
final RegExp _color = RegExp(r'\b0x(?:[0-9A-Fa-f]{8}|[0-9A-Fa-f]{6})\b|#[0-9A-Fa-f]{6}\b|\brgba?\(');

/// The lines of the written sources in [folders], with their place.
Iterable<(String, String)> _lines(List<String> folders) sync* {
  for (final String folder in folders) {
    for (final File file in Directory(folder).listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart') || file.path.endsWith('.g.dart')) continue;
      for (final (int at, String line) in file.readAsLinesSync().indexed) {
        yield ('${file.path}:${at + 1}', line);
      }
    }
  }
}

void main() {
  const List<String> interface = <String>['lib/frame', 'lib/parts', 'lib/screens', 'lib/host'];

  test('should have no long dash and no emoji in what people read', () {
    final List<String> found = <String>[
      for (final (String place, String line) in _lines(<String>['lib']))
        // The heart is a character that Denizen scripts can ask for.
        if (_dash.hasMatch(line) || (_emoji.hasMatch(line) && !line.contains("'&hrt'"))) place,
    ];
    expect(found, isEmpty);
  });

  test('should take every color from the theme or from the colors of the game', () {
    final List<String> found = <String>[
      for (final (String place, String line) in _lines(interface))
        if (!place.startsWith(_gameColors) && _color.hasMatch(line)) place,
    ];
    expect(found, isEmpty);
  });

  test('should draw every on and off in one way', () {
    final List<String> found = <String>[for (final (String place, String line) in _lines(interface)) if (line.contains('ToggleSwitch(')) place];
    expect(found, isEmpty);
  });

  test('should keep every file under 800 lines', () {
    final List<String> found = <String>[
      for (final File file in Directory('lib').listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart') && !file.path.endsWith('.g.dart') && file.readAsLinesSync().length > 800) file.path,
    ];
    expect(found, isEmpty);
  });
}

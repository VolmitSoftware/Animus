import 'package:animus_editor/logic/motion/effect_place.dart';
import 'package:test/test.dart';

import 'support/preview.dart';

void main() {
  test('should put sounds and particles where the plugin does', () {
    comparePreview(
      'effect-place',
      (PreviewCase entry) => placeJson(effectPlace(entry.place('feet'), entry.number('tall'), height: entry.numberOrNull('height'))),
    );
  });
}

import 'package:test/test.dart';

import '../support/coverage/settings_walk.dart';
import '../support/coverage/trade_kinds.dart';

void main() {
  for (final SeenKind kind in tradeKinds) {
    test('should show every setting of a ${kind.name}, or say why it does not', () {
      final SettingsSeen found = walkSettings(kind);
      expect(found.missing.entries.map((MapEntry<String, String> each) => '${each.key}: ${each.value}').join('\n'), '');
      expect(found.stale, isEmpty);
    });
  }
}

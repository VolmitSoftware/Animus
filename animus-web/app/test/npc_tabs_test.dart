import 'package:animus_editor/logic/npc/npc_tabs.dart';
import 'package:test/test.dart';

void main() {
  group('NpcTab', () {
    test('should give each tab a slug for its panel', () {
      expect(NpcTab.talk.slug, 'talk-and-trade');
      expect(NpcTab.basics.slug, 'basics');
      expect(NpcTab.more.slug, 'modules');
    });

    test('should read the slugs of tabs that are gone', () {
      expect(NpcTab.parse('attributes'), NpcTab.more);
      expect(NpcTab.parse('integrations'), NpcTab.look);
      for (final NpcTab tab in NpcTab.values) {
        expect(NpcTab.parse(tab.slug), tab);
      }
      expect(NpcTab.parse('nowhere'), isNull);
    });
  });
}

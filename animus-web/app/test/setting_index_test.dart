import 'package:animus_editor/frame/file/editors.dart';
import 'package:animus_editor/logic/page/setting_index.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

const SettingEntry _name = SettingEntry(r'$.display.name', 'Name', tab: 'basics', group: 'Who it is', words: <String>['title']);
const SettingEntry _combat = SettingEntry(r'$.modules["animus:combat"]', 'Fights', tab: 'combat', group: 'Combat', module: 'animus:combat');
const SettingEntry _leash =
    SettingEntry(r'$.modules["animus:combat"].leashRange', 'Leash range', tab: 'combat', group: 'Combat', module: 'animus:combat', tip: 'How far it follows a target.');
const SettingEntry _step = SettingEntry(r'$.behaviors[*].trigger', 'Runs on', tab: 'talk-and-trade', group: 'Behaviors');
const List<SettingEntry> _all = <SettingEntry>[_name, _combat, _leash, _step];

bool _notZero(Object? value) => value != 0;

void main() {
  test('should find the row that names most of a path', () {
    expect(entryAt(_all, r'$.modules["animus:combat"].leashRange'), _leash);
    expect(entryAt(_all, r'$.modules["animus:combat"].targets[2]'), _combat);
    expect(entryAt(_all, r'$.behaviors[3].trigger.type'), _step);
  });

  test('should lead a path above every row to the first one inside', () {
    expect(entryAt(_all, r'$.display'), _name);
    expect(entryAt(_all, r'$.position.world'), isNull);
    expect(entryAt(_all, r'$'), isNull);
  });

  test('should not take a key for a place in a list', () {
    expect(pathWithin(r'$.behaviors.first.trigger', r'$.behaviors[*].trigger'), isFalse);
    expect(pathWithin(r'$.keys.A.item', r'$.keys.*.item'), isTrue);
  });

  test('should read every value a pattern stands for', () {
    final Map<String, Object?> json = <String, Object?>{
      'behaviors': <Object?>[
        <String, Object?>{'trigger': 'click'},
        <String, Object?>{'other': 1},
        <String, Object?>{'trigger': 'near'},
      ],
    };
    expect(valuesAt(json, r'$.behaviors[*].trigger'), <(String, Object?)>[(r'$.behaviors[0].trigger', 'click'), (r'$.behaviors[2].trigger', 'near')]);
    expect(valuesAt(json, r'$.nothing'), isEmpty);
  });

  test('should tell the settings that are set', () {
    final Map<String, Object?> json = <String, Object?>{
      'display': <String, Object?>{'name': 'Baker'},
      'modules': <String, Object?>{
        'animus:combat': <String, Object?>{'leashRange': 12},
      },
    };
    expect(_all.where((SettingEntry each) => isSet(each, json)), <SettingEntry>[_name, _combat, _leash]);
    expect(_all.where((SettingEntry each) => isSet(each, const <String, Object?>{})), isEmpty);
  });

  test('should not count a value that every file has', () {
    const SettingEntry tilt = SettingEntry(r'$.pitch', 'Head tilt', tab: 'basics', group: 'Place', counts: _notZero);
    expect(isSet(tilt, const <String, Object?>{'pitch': 0}), isFalse);
    expect(isSet(tilt, const <String, Object?>{'pitch': 20}), isTrue);
  });

  test('should count the pages of a shop from the second one, and rows that somebody chose', () {
    List<String> set(List<Object?> pages) => <String>[
          for (final SettingEntry each in editors(DocumentKind.shop).settings)
            if (each.group == 'Pages' && isSet(each, <String, Object?>{'pages': pages})) each.label,
        ];
    const Map<String, Object?> page = <String, Object?>{'name': 'Goods', 'rows': 3};
    expect(set(<Object?>[page]), isEmpty);
    expect(set(<Object?>[page, page]), <String>['Pages']);
    expect(set(<Object?>[<String, Object?>{...page, 'rows': 6}]), <String>['Rows']);
  });

  test('should search label, words, tip, module and key', () {
    expect(findSettings(_all, 'leash'), <SettingEntry>[_leash]);
    expect(findSettings(_all, 'title'), <SettingEntry>[_name]);
    expect(findSettings(_all, 'follows'), <SettingEntry>[_leash]);
    expect(findSettings(_all, 'animus:combat'), <SettingEntry>[_combat, _leash]);
    expect(findSettings(_all, 'combat range'), <SettingEntry>[_leash]);
    expect(findSettings(_all, 'zebra'), isEmpty);
    expect(findSettings(_all, '  '), isEmpty);
  });

  test('should put a label that starts with the words first', () {
    const SettingEntry other = SettingEntry(r'$.bossBar.name', 'Bar name', tab: 'look', group: 'Boss bar');
    expect(findSettings(const <SettingEntry>[other, _name], 'name'), <SettingEntry>[_name, other]);
  });
}

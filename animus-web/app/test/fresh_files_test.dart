import 'dart:convert';

import 'package:animus_editor/frame/file/editors.dart';
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/shop_board.dart';
import 'package:animus_editor/logic/page/new_file_kinds.dart';
import 'package:animus_editor/logic/page/setting_index.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/screens/create/new_file_draft.dart';
import 'package:animus_editor/state/editor_store.dart';
import 'package:test/test.dart';

import 'screens/trade/town.dart';
import 'support/page.dart';

void main() {
  List<String> advanced(DocumentKind kind, Object? json) => <String>[for (final SettingEntry each in advancedSet(editors(kind).settings, json)) each.label];

  test('should count no advanced setting in a new file or a new offer', () async {
    final TestPage page = await TestPage.open(files: townFiles(const <String, Object?>{}));
    final Map<DocumentKind, JsonMap> made = <DocumentKind, JsonMap>{
      for (final DocumentKind kind in simpleNewKinds)
        for (final DocumentChange change in await NewFileDraft(page.editor, kind, name: 'Thing').prepare())
          if (change.kind == kind) kind: asMap(jsonDecode(change.source!)),
    };
    await page.close();
    expect(made.keys, containsAll(simpleNewKinds));
    for (final MapEntry<DocumentKind, JsonMap> each in made.entries) {
      expect(advanced(each.key, each.value), isEmpty, reason: '${each.key}');
    }
    for (final String kind in shopOfferKinds) {
      expect(advanced(DocumentKind.shop, addOffer(made[DocumentKind.shop]!, kind).shop), isEmpty, reason: kind);
    }
  });

  test('should count the pages of a shop from the second one, and rows that somebody chose', () {
    JsonMap shop(List<Object?> pages) => <String, Object?>{'pages': pages};
    const JsonMap page = <String, Object?>{'name': 'Goods', 'rows': 3};
    expect(advanced(DocumentKind.shop, shop(<Object?>[page])), isEmpty);
    expect(advanced(DocumentKind.shop, shop(<Object?>[page, page])), <String>['Pages']);
    expect(advanced(DocumentKind.shop, shop(<Object?>[<String, Object?>{...page, 'rows': 6}])), <String>['Rows']);
  });
}

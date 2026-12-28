import 'package:animus_editor/logic/gui/gui_expression.dart';
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/gui_layout.dart';
import 'package:animus_editor/logic/gui/gui_text.dart';
import 'package:animus_editor/logic/gui/gui_values.dart';
import 'package:animus_editor/logic/gui/shop_offers.dart';
import 'package:animus_editor/logic/gui/shop_texts.dart';
import 'package:animus_editor/logic/gui/shop_viewer.dart';
import 'package:animus_editor/logic/gui/shop_visit.dart';
import 'package:test/test.dart';

import 'support/holo_json.dart';
import 'support/preview.dart';

Map<String, int> _counts(Object? json) => <String, int>{for (final MapEntry<String, Object?> count in asMap(json).entries) count.key: count.value! as int};

Object? _draw(PreviewCase entry) {
  final JsonMap input = entry.input, villager = asMap(input['villager']);
  final Object? gui = input['gui'];
  ShopVisit? visit = ShopVisit(
    asMap(input['shop']),
    viewer: ShopViewer(
      refused: jsonStrings(input['refused']).toSet(),
      used: _counts(input['used']),
      all: _counts(input['all']),
      stock: _counts(input['stock']),
      now: DateTime.parse(input['now']! as String),
    ),
    native: input['style'] == 'native',
    gui: gui is JsonMap ? gui : null,
    values: GuiValues(GuiSampleScope(extra: const <String, Object?>{'viewer.name': 'Alex'})),
  );
  if (visit.refusal case final String refusal) return <String, Object?>{'refused': refusal};
  for (final Object? slot in asList(input['clicks'])) {
    final ChestCell? cell = visit!.trades || slot! as int >= visit.chest.cells.length ? null : visit.chest.cell(slot as int);
    final String? target = cell == null || visit.gui == null || cell.definition == null
        ? null
        : asString(asMap(asList(asMap(readIn(visit.gui!, cell.definition!))['actions']).firstOrNull)['target']);
    visit = target == null ? visit.clicked(slot! as int) : visit.turned(target);
    if (visit == null) return const <String, Object?>{'closed': true};
  }
  if (!visit!.trades) return frameJson(visit.chest);
  return <String, Object?>{
    'title': guiColorize(
      shopTradeTitle(visit.shop, villager: villager.isEmpty ? null : (profession: villager['profession']! as String, level: villager['level']! as int)),
    ),
    'offers': <Object?>[
      for (final ShopOffer offer in nativeShopOffers(visit.shop, viewer: visit.viewer))
        <String, Object?>{
          'costA': itemJson(offer.costA.shown!),
          'costB': offer.costB == null ? null : itemJson(offer.costB!.shown!),
          'result': itemJson(offer.result.shown!),
          'uses': offer.uses.uses,
          'maxUses': offer.uses.most ?? 0x7fffffff,
        },
    ],
  };
}

void main() {
  test('should show a shop, its trades and what a click does as the plugin does', () {
    comparePreview(
      'shop',
      (PreviewCase entry) => switch (entry.input['do']) {
        'messages' => shopTexts,
        'price' => shopPrice(double.parse(entry.input['price']! as String)),
        _ => _draw(entry),
      },
    );
  });
}

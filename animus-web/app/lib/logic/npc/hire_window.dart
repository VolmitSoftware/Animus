/// The window in which a player hires an NPC, as `HireDesk` draws it, in the
/// form of a chest GUI.
library;

import '../gui/gui_json.dart';
import '../gui/gui_text.dart' show guiPlainText;
import '../gui/shop_texts.dart' show shopItemName, shopPrice;

const String _pink = '&#FF5FA8', _pale = '&#FFB3D6';

/// The window of [npc] for a player who has not hired it yet.
JsonMap hireWindow(JsonMap npc) {
  final JsonMap terms = asMap(asMap(npc['modules'])['animus:hire']);
  final String name = asString(npc['name']) ?? '', plain = guiPlainText(name), lasts = _duration((asInt(terms['durationMinutes']) ?? 60) * 60);
  final double price = asDouble(terms['price']) ?? 0;
  final List<JsonMap> items = <JsonMap>[for (final Object? each in asList(terms['items'])) asMap(each)];
  final List<String> goods = <String>[for (final JsonMap each in items) '&f${asInt(each['count']) ?? 1}x ${shopItemName(asString(each['id']) ?? '')}'];
  final String cost = <String>[if (price > 0) '$_pale${shopPrice(price)}', ...goods].join('&7, ');
  return <String, Object?>{
    'title': '&8Hire $plain',
    'resolution': '9x3',
    'mask': const <String>['.........', '.........', '.........'],
    'keys': <String, Object?>{'.': _icon('minecraft:gray_stained_glass_pane', ' ')},
    'slots': <String, Object?>{
      '4': _icon('minecraft:player_head', '$_pink$name', const <String>['&7Status: &aAvailable for hire', '&7Bodyguard for hire']),
      '11': _icon(price > 0 ? 'minecraft:gold_ingot' : asString(items.firstOrNull?['id']) ?? 'minecraft:paper', '${_pink}Cost', <String>[
        '&7Price per hire:',
        if (price <= 0 && items.isEmpty) ' &aFree',
        if (price > 0) ' $_pale${shopPrice(price)}',
        for (final String each in goods) ' $each',
      ]),
      '13': _icon('minecraft:clock', '${_pink}Duration', <String>['&7Each hire lasts &f$lasts']),
      '15': _icon('minecraft:shield', '&aWhat you get', const <String>[
        '&7Follows you wherever you go',
        '&7Fights whatever attacks you',
        '&7Only you can dismiss it',
      ]),
      '20': _button('minecraft:lime_concrete', '&a&lHire', <String>[
        '&7Pay ${cost.isEmpty ? '&anothing' : cost}',
        '&7Hire for $lasts',
      ], says: '&aHired $name&a for $lasts&7, &f$lasts &7left'),
      '22': _icon('minecraft:gray_dye', '&7Dismiss', const <String>['&7Only the hirer can dismiss']),
      '24': _button('minecraft:barrier', '&cCancel', const <String>['&7Close this window']),
    },
  };
}

JsonMap _icon(String item, String name, [List<String> lore = const <String>[]]) => <String, Object?>{
  'type': 'decoration',
  'icon': <String, Object?>{'item': item, 'name': name, if (lore.isNotEmpty) 'lore': lore},
};

JsonMap _button(String item, String name, List<String> lore, {String? says}) => <String, Object?>{
  ..._icon(item, name, lore),
  'type': 'button',
  'actions': <Object?>[
    if (says != null) <String, Object?>{'type': 'message', 'message': says},
    const <String, Object?>{'type': 'close'},
  ],
};

String _duration(int seconds) {
  final int days = seconds ~/ 86400, hours = seconds % 86400 ~/ 3600, minutes = seconds % 3600 ~/ 60;
  if (days > 0) return '${days}d ${hours}h';
  if (hours > 0) return '${hours}h ${minutes}m';
  return '$minutes ${minutes == 1 ? 'minute' : 'minutes'}';
}

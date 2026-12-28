/// The words of a shop window as the plugin has them before a server changes
/// `[shops] messages`, and how it writes a price and the name of an item.
library;

import '../words.dart';

const Map<String, String> shopTexts = <String, String>{
  'bookCopy': 'Copy of {title}',
  'bought': '&aBought {item} for {price}.',
  'boughtFree': '&aReceived {item}.',
  'cancel': '&cCancel',
  'changed': '&e{shop} changed; check the offer again.',
  'close': '&cClose',
  'closed': '&c{shop} is closed: {reason}.',
  'confirm': '&aConfirm',
  'confirmTitle': '&8Confirm purchase',
  'containerFull': "&cThe shop's chest has no room for your items.",
  'containerUnavailable': "&cThe shop's chest cannot be used: {reason}",
  'economyUnavailable': '&cMoney trades are unavailable: {reason}',
  'empty': '&7Nothing here yet',
  'emptyHint': '&7No offers have been added to this shop',
  'failed': '&cThat trade failed and was undone: {reason}',
  'freeLine': '&7Free',
  'givesLine': '&7Gives:',
  'goodsLine': '&8- &f{item}',
  'insufficientFunds': '&cYou need {price} for that.',
  'inventoryFull': '&cYour inventory has no room for {item}.',
  'level1': 'Novice',
  'level2': 'Apprentice',
  'level3': 'Journeyman',
  'level4': 'Expert',
  'level5': 'Master',
  'levelsLine': '&7Levels: &f{levels}',
  'limitLine': '&7Limit: &f{used}/{limit}',
  'limitReached': '&cYou have reached the limit for {item}.',
  'lockedLine': '&cNeeds permission',
  'merchantTitle': '{title} - {level}',
  'mode': '&#FFB3D6Showing: {mode}',
  'modeBuy': 'Buy',
  'modeHint': '&7Click to switch',
  'modeSell': 'Sell',
  'modeTrade': 'Trade',
  'needsLine': '&7Needs:',
  'next': '&#FF5FA8Next page',
  'noPages': '&cThis shop has nothing you can use.',
  'noPermission': '&cYou do not have permission for that.',
  'notEnoughItems': '&cYou need {reason}.',
  'notEnoughLevels': '&cYou need {levels} levels for that.',
  'notTradable': '&7That item is not for sale.',
  'nothingToSell': '&cYou have no {item} to sell.',
  'outOfStock': '&c{item} is out of stock.',
  'outOfStockChest': '&c{shop} is out of {item}: {reason}.',
  'payLine': '&7Pays: &f{price}',
  'paymentFailed': '&cThe payment failed; your items were returned.',
  'previous': '&#FF5FA8Previous page',
  'priceLine': '&7Price: &f{price}',
  'purchased': '&aPurchased {item} for {price}.',
  'refundFailed': '&cThat trade failed and {price} could not be refunded; tell staff.',
  'resetLine': '&7Resets every {period}',
  'shopMissing': '&cThe shop {shop} is not available.',
  'shopPermission': '&cYou cannot use this shop.',
  'sold': '&aSold {item} for {price}.',
  'stackLine': '&8Shift-click for a stack',
  'stockLine': '&7Stock: &f{left}',
  'tokenFree': '&aFree',
  'tokenPays': '&ePays {price}',
  'tokenPrice': '&e{price}',
  'traded': '&aTraded for {item}.',
};

/// The text [key] with [fills] in its `{places}`.
String shopText(String key, [Map<String, String> fills = const <String, String>{}]) {
  String text = shopTexts[key] ?? key;
  for (final MapEntry<String, String> fill in fills.entries) {
    text = text.replaceAll('{${fill.key}}', fill.value);
  }
  return text;
}

/// A price as `[shops] priceFormat` writes it: `#,##0.##`, a half to the even
/// digit. A server with an economy writes it in that economy's own way.
String shopPrice(double price) {
  int whole = price.truncate();
  final int rest = ((price - whole) * 10000).round();
  int cents = rest ~/ 100;
  final int half = rest % 100;
  if (half > 50 || half == 50 && cents.isOdd) cents++;
  if (cents >= 100) {
    whole++;
    cents -= 100;
  }
  final String grouped = '$whole'.replaceAllMapped(RegExp(r'(?<=\d)(?=(\d{3})+$)'), (Match _) => ',');
  final String fraction = '$cents'.padLeft(2, '0').replaceFirst(RegExp(r'0+$'), '');
  return fraction.isEmpty ? grouped : '$grouped.$fraction';
}

/// `minecraft:oak_log` as `Oak Log`.
String shopItemName(String id) => <String>[
  for (final String word in id.substring(id.indexOf(':') + 1).split(RegExp('[_/]')))
    if (word.isNotEmpty) capital(word),
].join(' ');

/// `1d` for 86400 seconds: the largest unit that fits evenly.
String shopPeriod(int seconds) => switch (seconds) {
  _ when seconds % 86400 == 0 => '${seconds ~/ 86400}d',
  _ when seconds % 3600 == 0 => '${seconds ~/ 3600}h',
  _ when seconds % 60 == 0 => '${seconds ~/ 60}m',
  _ => '${seconds}s',
};

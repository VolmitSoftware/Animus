import '../../config/docs_links.dart';
import '../../logic/page/setting_index.dart';

const String _offers = 'offers', _settings = 'settings';
const String _offer = r'$.pages[*].*.*';

// A shop has a page and an offer an id without anybody setting them.
bool _never(Object? _) => false;
bool _several(Object? pages) => pages is List<Object?> && pages.length > 1;
bool _chosen(Object? rows) => rows != 3;

/// Every setting of a shop, for Search and for the places of problems.
const List<SettingEntry> shopEntries = <SettingEntry>[
  SettingEntry(_offer, 'Offer', tab: _offers, group: 'Offer', words: <String>['item for sale', 'trade'], docs: Docs.shopEntries),
  SettingEntry('$_offer.type', 'Kind', tab: _offers, group: 'Offer', words: <String>['trade', 'buy', 'sell', 'command', 'decoration'], docs: Docs.shopEntries),
  SettingEntry('$_offer.item', 'Item', tab: _offers, group: 'Offer', words: <String>['gives', 'takes', 'amount', 'count'], docs: Docs.shopEntries),
  SettingEntry('$_offer.needs', 'Takes', tab: _offers, group: 'Offer', words: <String>['needs', 'items', 'trade'], docs: Docs.shopEntries),
  SettingEntry('$_offer.gives', 'Gives', tab: _offers, group: 'Offer', words: <String>['items', 'trade'], docs: Docs.shopEntries),
  SettingEntry('$_offer.book', 'Book title', tab: _offers, group: 'Offer', words: <String>['copy', 'written book'], tip: 'The title of a written book in the chest. Each copy uses up a book and quill from the chest.', docs: Docs.playerShops),
  SettingEntry('$_offer.price', 'Price', tab: _offers, group: 'Offer', words: <String>['money', 'cost', 'pays'], docs: Docs.shopEntries),
  SettingEntry('$_offer.levels', 'Levels', tab: _offers, group: 'Offer', words: <String>['experience', 'xp'], advanced: true, tip: 'Experience levels that go with the price.', docs: Docs.shopEntries),
  SettingEntry('$_offer.discount', 'Sale price', tab: _offers, group: 'Offer', words: <String>['discount', 'cheaper'], advanced: true, docs: Docs.shopEntries),
  SettingEntry('$_offer.discount.start', 'Sale starts', tab: _offers, group: 'Offer', words: <String>['discount'], advanced: true, tip: 'A date and time such as 2026-12-20T00:00:00Z. Empty starts now.', docs: Docs.shopEntries),
  SettingEntry('$_offer.discount.end', 'Sale ends', tab: _offers, group: 'Offer', words: <String>['discount'], advanced: true, tip: 'A date and time such as 2026-12-27T00:00:00Z. Empty never ends.', docs: Docs.shopEntries),
  SettingEntry('$_offer.commands', 'Commands', tab: _offers, group: 'Offer', words: <String>['run', 'console'], docs: Docs.shopEntries),
  SettingEntry('$_offer.display.name', 'Name', tab: _offers, group: 'Name and lore', words: <String>['title', 'display'], docs: Docs.shopEntries),
  SettingEntry('$_offer.display.lore', 'Lore', tab: _offers, group: 'Name and lore', words: <String>['text', 'lines', 'description'], tip: 'Stands under the name, before the price and the limit.', docs: Docs.shopEntries),
  SettingEntry('$_offer.display.showPrice', 'Price line', tab: _offers, group: 'Name and lore', advanced: true, docs: Docs.shopEntries),
  SettingEntry('$_offer.display.showLimit', 'Limit line', tab: _offers, group: 'Name and lore', advanced: true, docs: Docs.shopEntries),
  SettingEntry('$_offer.stock', 'Stock', tab: _offers, group: 'Rules', words: <String>['sold out', 'supply'], advanced: true, docs: Docs.shopEntries),
  SettingEntry('$_offer.stock.restockSeconds', 'Restock', tab: _offers, group: 'Rules', words: <String>['refill'], advanced: true, tip: 'How long until the stock is full again. 3600 is an hour.', docs: Docs.shopEntries),
  SettingEntry('$_offer.limit.perPlayer', 'Per player', tab: _offers, group: 'Rules', words: <String>['limit', 'maximum'], advanced: true, docs: Docs.shopEntries),
  SettingEntry('$_offer.limit.global', 'All players', tab: _offers, group: 'Rules', words: <String>['limit', 'maximum', 'global'], advanced: true, docs: Docs.shopEntries),
  SettingEntry('$_offer.limit.resetSeconds', 'Limits reset', tab: _offers, group: 'Rules', words: <String>['limit', 'daily'], advanced: true, docs: Docs.shopEntries),
  SettingEntry('$_offer.permission', 'Permission', tab: _offers, group: 'Rules', words: <String>['who may buy', 'rank'], advanced: true, tip: 'Players without it see the offer crossed out.', docs: Docs.shopEntries),
  SettingEntry('$_offer.allowStack', 'Shift buys a stack', tab: _offers, group: 'Rules', advanced: true, docs: Docs.shopEntries),
  SettingEntry('$_offer.sellPartial', 'Sell a part', tab: _offers, group: 'Rules', words: <String>['partial', 'fewer'], advanced: true, tip: 'A player with fewer items than the offer takes can sell those.', docs: Docs.shopEntries),
  SettingEntry('$_offer.dropWhenFull', 'Drop when full', tab: _offers, group: 'Rules', words: <String>['inventory full'], advanced: true, tip: 'Items without room in the inventory fall at the feet of the player.', docs: Docs.shopEntries),
  SettingEntry('$_offer.closeAfterPurchase', 'Close after', tab: _offers, group: 'Rules', words: <String>['close window'], advanced: true, docs: Docs.shopEntries),
  SettingEntry('$_offer.broadcast', 'Broadcast', tab: _offers, group: 'Rules', words: <String>['chat', 'announce'], advanced: true, tip: 'A line in the chat of everyone after a purchase.', docs: Docs.shopEntries),
  SettingEntry('$_offer.match', 'Item matching', tab: _offers, group: 'Rules', words: <String>['compare', 'exact'], advanced: true, tip: 'Exact compares all data of an item. Loose leaves out what imported shops never set.', docs: Docs.shopEntries),
  SettingEntry('$_offer.item.components', 'Components', tab: _offers, group: 'Item details', words: <String>['enchantments', 'custom model data', 'model number'], advanced: true, docs: Docs.shopEntries),
  SettingEntry('$_offer.id', 'Id', tab: _offers, group: 'Placement', advanced: true, tip: 'Limits and stock are kept under it, so keep it once players have bought.', docs: Docs.shopEntries, counts: _never),

  SettingEntry(r'$.title', 'Title', tab: _settings, group: 'Shop', words: <String>['name', 'window title'], docs: Docs.shops),
  SettingEntry(r'$.kind', 'Kind', tab: _settings, group: 'Shop', words: <String>['selling', 'buying', 'trading', 'book', 'chest shop'], tip: 'What the shop does with its chest. The trades change to fit.', docs: Docs.playerShops),
  SettingEntry(r'$.owner', 'Owner', tab: _settings, group: 'Shop', words: <String>['player', 'who'], tip: 'The player who runs this shop in the game and whose chests hold the stock.', docs: Docs.playerShops),
  SettingEntry(r'$.owner.name', 'Owner name', tab: _settings, group: 'Shop', advanced: true, tip: 'What messages call the owner while the server does not know the player.', docs: Docs.playerShops),
  SettingEntry(r'$.closed', 'Status', tab: _settings, group: 'Shop', words: <String>['open', 'closed', 'reason'], tip: 'A closed shop trades nothing, and says so to players.', docs: Docs.playerShops),
  SettingEntry(r'$.containers', 'Chests', tab: _settings, group: 'Chests', words: <String>['container', 'stock', 'chest shop', 'barrel'], tip: 'They hold the stock and take the earnings. With a chest, offers trade items for items only.', docs: Docs.chestShops),
  SettingEntry(r'$.style', 'Opens as', tab: _settings, group: 'Window', words: <String>['trading screen', 'chest window', 'native', 'style'], advanced: true, tip: 'The server has the chest window unless config.toml says otherwise. An NPC can have its own.', docs: Docs.shops),
  SettingEntry(r'$.layout', 'Layout', tab: _settings, group: 'Window', words: <String>['chest gui', 'design'], advanced: true, tip: 'A chest GUI whose list shows the offers. Only the chest window has it.', docs: Docs.shops),
  SettingEntry(r'$.modes', 'Modes', tab: _settings, group: 'Window', words: <String>['tabs', 'buy', 'sell', 'trade'], advanced: true, tip: 'What players can switch between, in this order.', docs: Docs.shops),
  SettingEntry(r'$.defaultMode', 'First mode', tab: _settings, group: 'Window', words: <String>['default mode', 'opens on'], advanced: true, docs: Docs.shops),
  SettingEntry(r'$.permission', 'Permission', tab: _settings, group: 'Rules', words: <String>['who may open', 'rank'], advanced: true, docs: Docs.shops),
  SettingEntry(r'$.confirm', 'Confirm each', tab: _settings, group: 'Rules', words: <String>['ask', 'sure'], advanced: true, docs: Docs.shops),
  SettingEntry(r'$.closeAfterPurchase', 'Close after', tab: _settings, group: 'Rules', words: <String>['close window', 'purchase'], advanced: true, docs: Docs.shops),
  SettingEntry(r'$.log', 'Log', tab: _settings, group: 'Rules', words: <String>['record', 'history'], advanced: true, tip: 'Writes each purchase to logs/shops.', docs: Docs.shops),
  SettingEntry(r'$.match', 'Item matching', tab: _settings, group: 'Rules', words: <String>['compare', 'exact', 'loose'], advanced: true, tip: 'Exact compares all data of an item. Loose leaves out what imported shops never set.', docs: Docs.shops),
  SettingEntry(r'$.pages', 'Pages', tab: _settings, group: 'Pages', words: <String>['rows', 'size'], advanced: true, docs: Docs.shops, counts: _several),
  SettingEntry(r'$.pages[*].name', 'Name', tab: _settings, group: 'Pages', advanced: true, docs: Docs.shops, counts: _never),
  SettingEntry(r'$.pages[*].rows', 'Rows', tab: _settings, group: 'Pages', advanced: true, docs: Docs.shops, counts: _chosen),
  SettingEntry(r'$.pages[*].permission', 'Permission', tab: _settings, group: 'Pages', advanced: true, tip: 'Players without it do not get the page.', docs: Docs.shops),
];

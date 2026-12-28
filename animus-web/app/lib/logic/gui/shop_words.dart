/// The shop editor's words for offer kinds, offer groups, the tabs players
/// switch between and a chest shop's kinds. Sells and buys are always said
/// from the shop's side: a `buy` offer is one the shop sells, a `sell`
/// offer one the shop buys. The file keys stay as they are.
library;

/// Short names for the board's kind tag.
const Map<String, String> offerKindTags = <String, String>{'trade': 'Trade', 'buy': 'Sells', 'sell': 'Buys', 'command': 'Command', 'static': 'Decoration'};

/// Grid names as offer group headings.
const Map<String, String> offerGridTitles = <String, String>{'buy': 'Sells', 'sell': 'Buys', 'trade': 'Trades'};

/// The tabs (modes) players switch between, by grid.
const Map<String, String> shopModeLabels = <String, String>{'buy': 'Sells', 'sell': 'Buys', 'trade': 'Trades'};

/// A chest shop's kinds, as its owner picks them in game.
const Map<String, String> shopKindLabels = <String, String>{'selling': 'Selling', 'buying': 'Buying', 'trading': 'Trading', 'book': 'Selling book copies'};

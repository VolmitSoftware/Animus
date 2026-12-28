import 'dart:convert';
import 'dart:typed_data';

import '../../fixtures.dart';

/// The exported examples and a town whose shop, windows and signs use every
/// part of their files, with [more] files by their path.
Map<String, Uint8List> townFiles([Map<String, Object?> more = const <String, Object?>{}]) => <String, Uint8List>{
      ...fixtureFiles('export'),
      for (final MapEntry<String, String> each in _town.entries) each.key: utf8.encode(each.value),
      for (final MapEntry<String, Object?> each in more.entries) each.key: utf8.encode(jsonEncode(each.value)),
    };

const Map<String, String> _town = <String, String>{
  'shops/town/market.json': r'''
{
  "schemaVersion": 1,
  "revision": 2,
  "id": "town:market",
  "title": "&6Market",
  "modes": ["buy", "sell", "trade"],
  "defaultMode": "buy",
  "confirm": true,
  "pages": [
    {
      "name": "Food",
      "rows": 3,
      "buy": {
        "10": {
          "id": "bread",
          "type": "buy",
          "item": {"id": "minecraft:bread", "count": 4},
          "price": 12,
          "allowStack": true,
          "limit": {"perPlayer": 64, "resetSeconds": 86400},
          "discount": {"price": 9, "start": "2026-12-20T00:00:00Z", "end": "2026-12-27T00:00:00Z"}
        },
        "12": {
          "id": "golden-apple",
          "type": "buy",
          "item": {"id": "minecraft:golden_apple"},
          "price": 250.5,
          "stock": {"maximum": 8, "restockSeconds": 3600},
          "permission": "town.market.rare",
          "display": {"name": "&6Golden apple", "lore": ["&7Restocked every hour."]}
        },
        "14": {
          "id": "town-kit",
          "type": "command",
          "item": {"id": "minecraft:chest"},
          "price": 100,
          "commands": [{"command": "give {player} minecraft:torch 16", "as": "console"}],
          "display": {"name": "&eStarter kit"}
        }
      },
      "sell": {
        "11": {"id": "wheat", "type": "sell", "item": {"id": "minecraft:wheat", "count": 16}, "price": 4, "sellPartial": true}
      },
      "trade": {
        "13": {
          "id": "emerald-for-diamond",
          "type": "trade",
          "item": {"id": "minecraft:diamond"},
          "needs": [{"item": {"id": "minecraft:emerald"}, "amount": 8}],
          "gives": [{"item": {"id": "minecraft:diamond"}, "amount": 1}],
          "limit": {"global": 100}
        }
      }
    },
    {
      "name": "Tools",
      "rows": 2,
      "permission": "town.market.tools",
      "buy": {
        "4": {"id": "iron-pickaxe", "type": "buy", "item": {"id": "minecraft:iron_pickaxe"}, "price": 80}
      }
    }
  ]
}
''',
  'gui/inventories/town/board.json': r'''
{
  "schemaVersion": 1,
  "revision": 3,
  "title": "&8Town board &7({{ server.online }} online)",
  "resolution": "9x4",
  "mask": [
    "#########",
    "#LLLLLLL#",
    "#LLLLLLL#",
    "##P#T#N##"
  ],
  "keys": {
    "#": {
      "type": "decoration",
      "icon": {"type": "item", "item": "minecraft:gray_stained_glass_pane", "name": " "}
    },
    "P": {
      "type": "button",
      "icon": {"type": "item", "item": "minecraft:arrow", "name": "&ePrevious", "lore": ["&7Page {{ page }} of {{ pages }}"]},
      "actions": [{"type": "navigate", "mode": "page", "target": "prev"}]
    },
    "N": {
      "type": "button",
      "icon": {"type": "item", "item": "minecraft:arrow", "name": "&eNext"},
      "actions": [{"type": "navigate", "mode": "page", "target": "next"}]
    },
    "T": {
      "type": "toggle",
      "condition": "viewer.sneaking",
      "expectedValue": "true",
      "trueIcon": {"type": "item", "item": "minecraft:lime_dye", "name": "&aSneaking"},
      "falseIcon": {"type": "item", "item": "minecraft:gray_dye", "name": "&7Standing"},
      "trueActions": [{"type": "message", "message": "&aYou are sneaking."}],
      "falseActions": [{"type": "call", "action": "greet"}]
    }
  },
  "slots": {
    "0": {
      "type": "button",
      "icon": {"type": "playerHead", "player": "{{ viewer.name }}", "name": "&b{{ viewer.name }}"},
      "actions": [{"type": "animus:open-shop", "shop": "town:market"}]
    }
  },
  "list": {
    "area": "L",
    "var": "entry",
    "source": "['bread', 'cake', 'cookie', 'apple']",
    "template": {
      "type": "button",
      "icon": {"type": "item", "item": "minecraft:paper", "name": "&f{{ upper(entry) }}"},
      "actions": [{"type": "setSession", "var": "picked", "value": "entry"}]
    }
  },
  "variants": [
    {
      "id": "night",
      "priority": 10,
      "when": "time.hour >= 20",
      "presentation": {"title": "&1Town board at night"}
    }
  ],
  "actions": {
    "greet": [
      {"type": "sound", "sound": "minecraft:ui.button.click"},
      {"type": "message", "message": "&7Hello, {{ viewer.name }}."}
    ]
  },
  "closeOnTeleport": true
}
''',
  'gui/menus/town/hub.json': r'''
{
  "offset": [0, 1.6, 2.5],
  "lockPosition": false,
  "followPlayer": false,
  "maxDistance": 6,
  "closeOnTeleport": true,
  "components": [
    {
      "id": "title",
      "offset": [0, 1.1, 0],
      "data": {"type": "decoration", "icon": {"type": "text", "text": "&6&lTown hub\n&7Hello, {{ viewer.name }}"}}
    },
    {
      "id": "market",
      "offset": [-0.8, 0.4, 0],
      "data": {
        "type": "button",
        "icon": {"type": "item", "item": "minecraft:emerald", "name": "&aMarket"},
        "actions": [{"type": "inventory", "id": "town:board"}]
      }
    },
    {
      "id": "stone",
      "offset": [0, 0.4, 0],
      "data": {"type": "decoration", "icon": {"type": "block", "block": "minecraft:stone_bricks"}}
    },
    {
      "id": "head",
      "offset": [0.8, 0.4, 0],
      "data": {
        "type": "button",
        "icon": {"type": "playerHead", "player": "{{ viewer.name }}"},
        "actions": [{"type": "message", "message": "&bThat is you."}]
      }
    },
    {
      "id": "sound",
      "offset": [0, -0.3, 0],
      "data": {
        "type": "toggle",
        "condition": "session.muted == true",
        "expectedValue": "true",
        "trueIcon": {"type": "text", "text": "&cSound off"},
        "falseIcon": {"type": "text", "text": "&aSound on"},
        "trueActions": [{"type": "setSession", "var": "muted", "value": "false"}],
        "falseActions": [{"type": "setSession", "var": "muted", "value": "true"}]
      }
    },
    {
      "id": "close",
      "offset": [0, -0.9, 0],
      "data": {
        "type": "button",
        "icon": {"type": "item", "item": "minecraft:barrier", "name": "&cClose"},
        "actions": [{"type": "close"}]
      }
    }
  ]
}
''',
  'gui/holograms/town/welcome.json': r'''
{
  "schemaVersion": 3,
  "revision": 1,
  "anchor": {"world": "world", "position": [12.5, 66, -4.5]},
  "lines": [
    "&6&lWelcome to town",
    "<gray>Hello, <aqua>{{ viewer.name }}</aqua>",
    {"item": {"type": "item", "item": "minecraft:emerald"}},
    {"block": "minecraft:oak_log"},
    "&7Right click for the market"
  ],
  "actions": [
    {"type": "message", "message": "&7The market is to the east."}
  ],
  "hitbox": {"width": 1.5, "height": 0.4}
}
''',
  'gui/text-animations/town/sparkle.json': r'''
{
  "schemaVersion": 1,
  "revision": 1,
  "preset": "glow",
  "frameIntervalMs": 300,
  "frames": ["&e*  ", "&6 * ", "&e  *"]
}
''',
  'gui/presets.json': r'''
{
  "schemaVersion": 1,
  "revision": 1,
  "defaults": {
    "animations": {"frameIntervalMs": 250}
  },
  "presets": {
    "animations": {
      "glow": {"extends": null, "values": {"mode": "ascend_descend"}}
    }
  }
}
''',
};

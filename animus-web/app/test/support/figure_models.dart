import 'package:animus_editor/mc/assets/mc_model_resolver.dart';
import 'package:animus_editor/mc/assets/mc_model_store.dart';
import 'package:animus_editor/mc/assets/mc_uv.dart';
import 'package:animus_editor/mc/mesh/mc_generated_mesher.dart';
import 'package:animus_editor/mc/scene/figure_models.dart';

Map<String, Object?> _item(String model) => <String, Object?>{'model': <String, Object?>{'type': 'minecraft:model', 'model': 'minecraft:$model'}};

/// A pack with a few flat items, one solid one (`carved_pumpkin`) and the blocks `sand` and `carved_pumpkin`, a block across each.
/// [items] come on top of these, and [display] says how an item lies in the hand and elsewhere.
FigureModels testModels({Map<String, Object?> items = const <String, Object?>{}, Map<String, Object?> display = const <String, Object?>{}}) => FigureModels(
      resolver: McModelResolver(McJsonModelStore.fromJson(<String, Object?>{
        'models': <String, Object?>{
          'item/iron_sword': <String, Object?>{'parent': 'item/generated', 'textures': <String, Object?>{'layer0': 'minecraft:item/iron_sword'}},
          'item/generated': <String, Object?>{'parent': 'builtin/generated', 'display': display},
          for (final String block in const <String>['sand', 'carved_pumpkin', 'item_frame', 'glow_item_frame'])
            'block/$block': <String, Object?>{
              'textures': <String, Object?>{'all': 'minecraft:block/$block'},
              'elements': <Object?>[
                <String, Object?>{
                  'from': <int>[0, 0, 0],
                  'to': <int>[16, 16, 16],
                  'faces': <String, Object?>{
                    for (final String side in const <String>['north', 'south', 'east', 'west', 'up', 'down']) side: <String, Object?>{'texture': '#all'},
                  },
                },
              ],
            },
        },
        'items': <String, Object?>{for (final String flat in const <String>['iron_sword', 'diamond_sword', 'torch', 'paper', 'stick']) flat: _item('item/iron_sword'), 'carved_pumpkin': _item('block/carved_pumpkin'), 'sand': _item('block/sand'), ...items},
        'blockstates': <String, Object?>{
          for (final String block in const <String>['sand', 'carved_pumpkin'])
            block: <String, Object?>{'variants': <String, Object?>{'': <String, Object?>{'model': 'minecraft:block/$block'}}},
        },
      })),
      blocks: (String _) => const McUvRect(0, 0, 0.5, 0.5),
      items: (String id) => id.startsWith('item/') ? const McUvRect(0.5, 0.5, 1, 1) : null,
      tile: (String _) => McListPixels(16, 16, List<int>.filled(256, 255)),
      states: () => null,
    );

// Items that the client draws with code, and what an item definition says
// about the place and the display context of a model.
import 'dart:convert';
import 'dart:io';

import 'package:animus_editor/mc/assets/mc_model_resolver.dart';
import 'package:animus_editor/mc/assets/mc_model_store.dart';
import 'package:animus_editor/mc/assets/mc_uv.dart';
import 'package:animus_editor/mc/npc/npc_picture.dart';
import 'package:animus_editor/mc/rigs/mc_item_layers.dart';
import 'package:animus_editor/mc/rigs/mc_rigs.dart';
import 'package:animus_editor/mc/scene/figure_models.dart';
import 'package:block_stage/block_stage.dart';
import 'package:test/test.dart';

import 'support/figure_models.dart';
import 'support/pictures.dart';

const Map<String, Object?> _models = <String, Object?>{
  'item/template_skull': <String, Object?>{
    'display': <String, Object?>{
      'gui': <String, Object?>{'rotation': <Object?>[30, 45, 0], 'translation': <Object?>[0, 3, 0], 'scale': <Object?>[1, 1, 1]},
    },
  },
  'item/chest': <String, Object?>{'textures': <String, Object?>{'particle': 'block/oak_planks'}},
  'item/trident': <String, Object?>{'parent': 'builtin/generated', 'textures': <String, Object?>{'layer0': 'item/trident'}},
  'item/trident_in_hand': <String, Object?>{'textures': <String, Object?>{'particle': 'item/trident'}},
  'block/bed_head': <String, Object?>{
    'elements': <Object?>[
      <String, Object?>{'from': <Object?>[0, 0, 0], 'to': <Object?>[16, 9, 16], 'faces': <String, Object?>{'up': <String, Object?>{'texture': '#a'}}},
    ],
  },
  'block/bed_foot': <String, Object?>{'parent': 'block/bed_head'},
};

/// The definitions of a 26.4 client, cut to what decides the model.
const Map<String, Object?> _items = <String, Object?>{
  'zombie_head': <String, Object?>{
    'model': <String, Object?>{
      'type': 'minecraft:special',
      'base': 'minecraft:item/template_skull',
      'model': <String, Object?>{'type': 'minecraft:head', 'kind': 'zombie'},
      'transformation': <String, Object?>{
        'left_rotation': <Object?>[1.0, 0.0, 0.0, 0.0],
        'right_rotation': <Object?>[0.0, 0.0, 0.0, 1.0],
        'scale': <Object?>[1.0, 1.0, 1.0],
        'translation': <Object?>[0.5, 0.0, 0.5],
      },
    },
  },
  'chest': <String, Object?>{
    'model': <String, Object?>{
      'type': 'minecraft:select',
      'property': 'minecraft:local_time',
      'cases': <Object?>[
        <String, Object?>{
          'when': <Object?>['12-24'],
          'model': <String, Object?>{'type': 'minecraft:special', 'base': 'minecraft:item/chest', 'model': <String, Object?>{'type': 'minecraft:chest', 'texture': 'minecraft:christmas'}},
        },
      ],
      'fallback': <String, Object?>{'type': 'minecraft:special', 'base': 'minecraft:item/chest', 'model': <String, Object?>{'type': 'minecraft:chest', 'texture': 'minecraft:normal'}},
    },
  },
  'trident': <String, Object?>{
    'model': <String, Object?>{
      'type': 'minecraft:select',
      'property': 'minecraft:display_context',
      'cases': <Object?>[
        <String, Object?>{'when': <Object?>['gui', 'ground'], 'model': <String, Object?>{'type': 'minecraft:model', 'model': 'minecraft:item/trident'}},
      ],
      'fallback': <String, Object?>{
        'type': 'minecraft:condition',
        'property': 'minecraft:using_item',
        'transformation': <String, Object?>{'scale': <Object?>[1.0, -1.0, -1.0]},
        'on_true': <String, Object?>{'type': 'minecraft:empty'},
        'on_false': <String, Object?>{'type': 'minecraft:special', 'base': 'minecraft:item/trident_in_hand', 'model': <String, Object?>{'type': 'minecraft:trident'}},
      },
    },
  },
  'white_bed': <String, Object?>{
    'model': <String, Object?>{
      'type': 'minecraft:composite',
      'models': <Object?>[
        <String, Object?>{'type': 'minecraft:model', 'model': 'minecraft:block/bed_head'},
        <String, Object?>{'type': 'minecraft:model', 'model': 'minecraft:block/bed_foot', 'transformation': <String, Object?>{'translation': <Object?>[0.0, 0.0, 1.0]}},
      ],
    },
  },
  'gadget': <String, Object?>{
    'model': <String, Object?>{'type': 'minecraft:special', 'base': 'minecraft:item/chest', 'model': <String, Object?>{'type': 'minecraft:gadget'}},
  },
};

final McModelResolver _resolver = McModelResolver(McJsonModelStore.fromJson(const <String, Object?>{'models': _models, 'items': _items}));

List<McItemPart> _parts(String item, String context) => (_resolver.resolveItem(item, context) as McItemModelResolved).parts;

/// The parts of [layer] with their places, as the item renderer draws them.
List<ModelPiece> _drawn(McItemLayer layer, [Matrix4? place]) => FigureModels.rigPieces(layer.rig, layer.pose, layer.textureId, place ?? Matrix4.identity()).toList();

Bounds3 _box(List<ModelPiece> pieces) => pieces.map((ModelPiece piece) => piece.place!.applyBounds(piece.mesh.bounds)).reduce((Bounds3 a, Bounds3 b) => a.union(b));

NpcPicture _wears(String type, String item, {String? components}) => still(
      body(type, <String, Object?>{
        'equipment': <String, Object?>{
          'head': <String, Object?>{'id': item, 'components': ?components},
        },
      }),
      models: testModels(),
    );

List<FigurePart> _head(NpcPicture picture) => under(picture, 'equipment:head').values.toList();

void main() {
  test('a head stands on the floor of its block', () {
    final McItemCodePart head = _parts('zombie_head', 'gui').single as McItemCodePart;
    expect(head.layers.single.textureId, 'entity/zombie/zombie');
    expect(head.model.display, contains('gui'));
    final Bounds3(min: Vector3 low, max: Vector3 high) = _box(_drawn(head.layers.single, head.placement));
    // The hat reaches a quarter pixel past the head.
    expect(low.y, closeTo(-0.25 / 16, 1e-6));
    expect(high.y, closeTo(8.25 / 16, 1e-6));
    expect((low.x + high.x) / 2, closeTo(0.5, 1e-6));
    expect((low.z + high.z) / 2, closeTo(0.5, 1e-6));
  });

  test('a chest is the ordinary one on any day and stands upright', () {
    final McItemCodePart chest = _parts('chest', 'gui').single as McItemCodePart;
    expect(chest.layers.single.textureId, 'entity/chest/normal');
    final Bounds3(min: Vector3 low, max: Vector3 high) = _box(_drawn(chest.layers.single));
    expect(low.y, closeTo(0, 1e-6));
    expect(high.y, closeTo(14 / 16, 1e-6));
  });

  test('a trident is flat in a slot and a model in a hand', () {
    expect((_parts('trident', 'gui').single as McItemModelPart).model.id, 'item/trident');
    final McItemCodePart held = _parts('trident', 'thirdperson_righthand').single as McItemCodePart;
    expect(held.layers.single.textureId, 'entity/trident/trident');
    final Vector3 turned = held.placement!.apply(const Vector3(1, 2, 3));
    expect(<double>[turned.x, turned.y, turned.z], <double>[1, -2, -3]);
  });

  test('the halves of a bed lie one behind the other', () {
    final List<McItemPart> halves = _parts('white_bed', 'gui');
    expect(halves, hasLength(2));
    expect(halves.first.placement, isNull);
    final Vector3 foot = halves.last.placement!.apply(Vector3.zero);
    expect(<double>[foot.x, foot.y, foot.z], <double>[0, 0, 1]);
  });

  test('a renderer that is not known keeps its reason', () {
    expect((_resolver.resolveItem('gadget', 'gui') as McItemModelSprite).reason, contains('gadget'));
  });

  test('every texture of a head is extracted into the pack', () {
    for (final String kind in <String>['player', 'zombie', 'creeper', 'piglin', 'dragon', 'skeleton', 'wither_skeleton']) {
      expect(mcEntityTextureIds, contains(mcHeadLayer(kind)!.textureId), reason: kind);
    }
  });

  final File pack = File('../web/web/assets/mc/26.4.1/models.json');
  test('every item of the extracted pack has a model, with textures the pack has', () {
    final McJsonModelStore store = McJsonModelStore.fromJson(jsonDecode(pack.readAsStringSync()) as Map<String, Object?>);
    final McModelResolver resolver = McModelResolver(store);
    final List<String> without = <String>[];
    for (final String id in store.itemIds) {
      for (final String context in <String>['gui', 'thirdperson_righthand', 'ground']) {
        switch (resolver.resolveItem(id, context)) {
          case McItemModelSprite():
            without.add(id);
          case McItemModelResolved(:final List<McItemPart> parts):
            for (final McItemCodePart part in parts.whereType<McItemCodePart>()) {
              for (final McItemLayer layer in part.layers) {
                expect(mcEntityTextureIds, contains(layer.textureId), reason: id);
              }
            }
        }
      }
    }
    expect(without.toSet(), <String>{'air'});
  }, skip: pack.existsSync() ? false : 'no model pack extracted in ../web/web/assets/mc/26.4.1');

  group('a head in the head slot', () {
    test('is drawn over the own head of players, armor stands and zombies', () {
      for (final String type in <String>['minecraft:player', 'minecraft:armor_stand', 'minecraft:zombie']) {
        expect(_head(_wears(type, 'minecraft:creeper_head')).map((FigurePart part) => part.texture).toSet(), <String>{'entity/creeper/creeper'}, reason: type);
      }
    });

    test('is a little larger than the head under it', () {
      final NpcPicture picture = _wears('minecraft:player', 'minecraft:skeleton_skull');
      final Bounds3 own = boxOf(picture, bare(picture).where((FigurePart part) => part.name == 'head')), worn = boxOf(picture, _head(picture));
      // 8 px at 1.1875 and at the 0.9375 of a player.
      expect(worn.size.y, closeTo(0.5 * 1.1875 * 0.9375, 1e-3));
      expect(worn.max.y, greaterThan(own.max.y));
    });

    test('looks where the body looks', () {
      final NpcPicture picture = _wears('minecraft:player', 'minecraft:dragon_head');
      final Bounds3 box = boxOf(picture, _head(picture));
      // The muzzle; a body without a yaw faces +Z.
      expect(box.max.z, greaterThan(-box.min.z * 1.5));
    });

    test('is the default one for a player head, and says so when it has a skin', () {
      expect(_head(_wears('minecraft:player', 'minecraft:player_head')).first.texture, mcSteveTexture);
      expect(_wears('minecraft:player', 'minecraft:player_head').notes, isEmpty);
      expect(_wears('minecraft:player', 'minecraft:player_head', components: '[profile={name:"Notch"}]').notes.single, contains('its own skin'));
    });

    test('leaves other blocks to the item model', () {
      final NpcPicture picture = _wears('minecraft:player', 'minecraft:carved_pumpkin');
      expect(figureOf(picture).parts.singleWhere((FigurePart part) => part.name == 'equipment:head').texture, mcBlockSheet);
    });
  });
}

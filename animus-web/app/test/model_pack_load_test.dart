import 'dart:typed_data';

import 'package:animus_editor/host/pixels.dart';
import 'package:animus_editor/logic/npc/placeholder_skins.dart';
import 'package:animus_editor/logic/suggest/completion_sources.dart';
import 'package:animus_editor/services/bundled_lists.dart';
import 'package:animus_editor/services/model_pack.dart';
import 'package:test/test.dart';

import 'support/hastily.dart';
import 'support/memory_host.dart';
import 'support/small_pack.dart';

/// A pack of one block texture, one item texture and one mob.
Future<Map<String, Object>> _pack(MemoryHost host) async => <String, Object>{
      ...await smallPack(
        block: 'block/stone',
        blockColour: <int>[90, 90, 90, 255],
        item: 'item/stick',
        itemColour: <int>[120, 80, 20, 0],
        entities: <String, String>{'entity/cow': 'entity/cow.png', 'entity/gone': 'entity/gone.png'},
      ),
      '$packFolder/entity/cow.png': await host.encodeImage(Pixels(2, 2, Uint8List.fromList(<int>[for (int pixel = 0; pixel < 4; pixel++) ...<int>[60, 40, 20, 255]]))),
    };

void main() {
  late MemoryHost host;
  late ModelPack pack;

  setUp(() async {
    host = MemoryHost();
    host.files.files.addAll(await _pack(host));
    pack = ModelPack(host.files, host.decodeImage);
  });

  test('should load the pack once and read textures when they are asked for', () async {
    int heard = 0;
    pack.addListener(() => heard++);
    expect(pack.loading, isFalse);
    expect(pack.has('entity/cow'), isFalse);
    await pack.ensure('entity/cow');
    expect(pack.broken('entity/cow'), isFalse, reason: 'the pack is not there yet');

    final Future<ModelPackData> first = pack.load();
    expect(pack.loading, isTrue);
    expect(await pack.load(), same(await first));
    expect(host.files.asked.where((String path) => path.endsWith('pack.json')), hasLength(1));
    expect(heard, 1);
    expect(pack.data!.tile('item/stick').alphaAt(1, 1), 0);
    expect(pack.data!.tile('block/stone').alphaAt(1, 1), 255);
    expect(pack.data!.tile('block/stone').alphaAt(2, 0), 0, reason: 'outside the texture');
    expect(await pack.blockStates(), isNull, reason: 'a pack without blockstates.json');

    await pack.ensure('entity/cow');
    expect(pack.texture('entity/cow')!.rgba.take(3), <int>[60, 40, 20]);
    await pack.ensure('entity/gone');
    expect(pack.broken('entity/gone'), isTrue);
  });

  test('should tell a site without the pack from one that did not answer, and load again after a retry', () async {
    final ModelPack none = ModelPack(MemoryFiles(), host.decodeImage);
    await expectLater(none.load(), throwsA(anything));
    expect(none.failure, ModelPackFailure.missing);

    host.files.offline = true;
    await expectLater(pack.load(), throwsA(anything));
    expect(pack.failure, ModelPackFailure.network);
    await expectLater(pack.load(), throwsA(anything), reason: 'a failed load stays failed');
    host.files.offline = false;
    await pack.retry();
    expect(pack.failure, isNull);
    expect(pack.data, isNotNull);
  });

  test('should ask again by itself for what did not arrive, and never for what is not there', () async {
    int asked(String name) => host.files.asked.where((String path) => path.endsWith(name)).length;
    await hastily(() async {
      host.files.offline = true;
      await expectLater(pack.load(), throwsA(anything));
      host.files.offline = false;
      await until(() => pack.data != null);
      expect(pack.failure, isNull);

      host.files.offline = true;
      await pack.ensure('entity/cow');
      expect((pack.broken('entity/cow'), pack.late('entity/cow')), (true, true));
      host.files.offline = false;
      await until(() => pack.texture('entity/cow') != null);
      expect((pack.broken('entity/cow'), pack.late('entity/cow')), (false, false));

      await pack.ensure('entity/gone');
      expect((pack.broken('entity/gone'), pack.late('entity/gone')), (true, false));
      await Future<void>.delayed(Duration.zero);
      expect(asked('entity/gone.png'), 1);

      host.files.offline = true;
      await expectLater(pack.blockStates(), throwsA(anything), reason: 'no pack of default shapes for good');
    });
  });

  test('should have the skins of the editor without the pack', () async {
    final PlaceholderSkin guard = placeholderSkins.first;
    host.files.files[guard.url] = await host.encodeImage(Pixels(1, 1, Uint8List.fromList(<int>[1, 2, 3, 255])));
    expect(pack.has(guard.textureId), isTrue);
    await pack.ensure(guard.textureId);
    expect(pack.texture(guard.textureId)!.rgba, <int>[1, 2, 3, 255]);
  });

  test('should offer the bundled names, none without them, and fail when they did not arrive', () async {
    expect((await bundledLists(host.files)).registries, isEmpty);
    host.files.files['$packFolder/registries.json'] = <String, Object?>{
      RegistryKind.item.wireName: <String>['minecraft:stick'],
    };
    expect((await bundledLists(host.files)).registries, isNotEmpty);
    host.files.offline = true;
    await expectLater(bundledLists(host.files), throwsA(anything));
  });
}

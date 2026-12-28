import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/offline/new_documents.dart';
import 'package:animus_editor/logic/rig_sampler.dart' hide Vector3;
import 'package:animus_editor/mc/npc/npc_look.dart';
import 'package:animus_editor/mc/npc/npc_picture.dart';
import 'package:animus_editor/mc/npc/npc_with_rig.dart';
import 'package:block_stage/block_stage.dart';
import 'package:test/test.dart';

import 'fixtures.dart';
import 'support/figure_models.dart';
import 'support/pictures.dart';

void main() {
  final NpcLook tom = lookOf(newNpc(const NpcSeed(name: 'Tom'), uuid: newUuid()));

  NpcPicture wearing(JsonMap rig, {NpcLook? look, Map<String, BonePose>? bones}) =>
      npcWithRig(look ?? tom, motionOf(look ?? tom), models: testModels(), rig: NpcRig(rig), bones: bones);

  List<String> keys(NpcPicture picture) => <String>[for (final StageThing thing in picture.things) thing.key];

  test('should draw the body alone without a rig', () {
    expect(keys(npcWithRig(tom, motionOf(tom))), <String>['npc', 'npc/name']);
  });

  test('should hide the body under a rig, and keep it where the rig says so', () {
    expect(keys(wearing(newRig('a:r'))), <String>['npc/name', 'npc/rig']);
    expect(keys(wearing(newRig('a:r', bodyShown: true))), <String>['npc', 'npc/name', 'npc/rig']);
  });

  test('should move a bone when the animation plays', () {
    final JsonMap rig = newRig('a:r');
    final List<Layer> bob = <Layer>[Layer(Clip.fromJson(newRigAnimation('a:r/bob', 'a:r', rig)))];
    Vector3 bodyAt(double tick) => wearing(rig, bones: sampleRig(Rig.fromJson(rig), bob, 0, tick)).things.whereType<Figure>().single.parts.firstWhere((FigurePart part) => part.name == 'head').matrix.translation;
    expect((bodyAt(10) - bodyAt(0)).length, greaterThan(0.01));
  });

  test('should turn the bones with the body', () {
    final JsonMap rig = newRig('a:r');
    Matrix4 head(double yaw) => npcWithRig(tom, motionOf(tom).copyWith(bodyYaw: yaw), models: testModels(), rig: NpcRig(rig), bones: sampleRig(Rig.fromJson(rig), const <Layer>[], 0, 0)).things.whereType<Figure>().single.parts.firstWhere((FigurePart part) => part.name == 'head').matrix;
    expect((head(90).axisX - head(0).axisZ).length, closeTo(0, 1e-6));
  });

  test('should hang what the NPC holds on a socket only while the body is hidden', () {
    final NpcLook armed = body('minecraft:player', <String, Object?>{'equipment': <String, Object?>{'main_hand': <String, Object?>{'id': 'minecraft:diamond_sword'}}});
    final JsonMap golem = readFixture('animation/rigs/golem.json')! as JsonMap;
    List<String> parts(JsonMap rig) => <String>[for (final Figure figure in wearing(rig, look: armed).things.whereType<Figure>()) for (final FigurePart part in figure.parts) part.name];
    expect(parts(golem), contains('@main_hand'));
    final List<String> both = parts(<String, Object?>{...golem, 'body': 'shown'});
    expect(both, contains('equipment:main_hand'));
    expect(both, isNot(contains('@main_hand')));
  });

  test('should keep the body and say why when the rig cannot be read', () {
    final NpcPicture picture = wearing(<String, Object?>{'id': 'a:r', 'bones': 3});
    expect(keys(picture), <String>['npc', 'npc/name']);
    expect(picture.notes.last, 'The rig a:r is not drawn until it is valid.');
  });
}

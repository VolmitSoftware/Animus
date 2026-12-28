import 'package:animus_editor/logic/rig_edit.dart';
import 'package:animus_editor/logic/rig_sampler.dart' hide Vector3;
import 'package:animus_editor/mc/npc/npc_look.dart';
import 'package:animus_editor/mc/rig/rig_picture.dart';
import 'package:block_stage/block_stage.dart';
import 'package:test/test.dart';

import 'fixtures.dart';
import 'support/figure_models.dart';

JsonMap golem() => cloneJson(readFixture('animation/rigs/golem.json')! as JsonMap);

Map<String, BonePose> posesOf(JsonMap rig, {JsonMap? clip, double tick = 0}) => sampleRig(Rig.fromJson(rig), <Layer>[if (clip != null) Layer(Clip.fromJson(clip))], 0, tick);

RigPicture pictureOf(JsonMap rig, {JsonMap? clip, double tick = 0, Map<String, NpcItem> equipment = const <String, NpcItem>{}, double scale = 1}) =>
    rigPicture(rig, posesOf(rig, clip: clip, tick: tick), models: testModels(), equipment: equipment, scale: scale);

Figure figureOf(RigPicture picture) => picture.things.whereType<Figure>().single;

FigurePart partOf(RigPicture picture, String name) => figureOf(picture).parts.singleWhere((FigurePart part) => part.name == name);

void main() {
  test('should draw a part for each bone that shows an item or a block, and a text for each that shows one', () {
    final RigPicture picture = pictureOf(golem());
    expect(figureOf(picture).parts.map((FigurePart part) => boneOfPart(part.name)), <String>['torso', 'head', 'arm']);
    final WorldText label = picture.things.whereType<WorldText>().single;
    expect(label.key, 'rig/label');
    expect(label.rows.single.single.text, 'Golem');
    expect(label.place.y, closeTo(posesOf(golem())['label']!.visual!.m[7], 1e-9));
    expect(label.billboard, Billboard.center);
    expect(picture.notes.single, contains('animus:golem/torso'));
  });

  test('should leave out hidden bones', () {
    final RigPicture picture = pictureOf(golem(), clip: readFixture('animation/clips/golem-wave.json')! as JsonMap, tick: 7);
    expect(figureOf(picture).parts.map((FigurePart part) => part.name), isNot(contains('head')));
    expect(picture.things.whereType<WorldText>(), isEmpty);
  });

  test('should turn the item of a display once around', () {
    final FigurePart stick = partOf(pictureOf(golem()), 'arm');
    final Matrix4 visual = matrixOf(posesOf(golem())['arm']!.visual!);
    expect((stick.matrix.applyBounds(stick.mesh.bounds).center - visual.translation).length, lessThan(1e-6));
    Vector3 across(Matrix4 at) => at.apply(const Vector3(1, 0, 0)) - at.translation;
    final Vector3 item = across(stick.matrix), display = across(visual);
    expect(item.dot(display) / item.length / display.length, closeTo(-1, 1e-6));
  });

  test('should hang the equipment of a socket on its bone and say so', () {
    final RigPicture picture = pictureOf(golem(), equipment: socketSampleItems);
    final FigurePart sword = partOf(picture, '@main_hand');
    expect(boneOfPart(sword.name), isNull);
    expect((sword.matrix.applyBounds(sword.mesh.bounds).center - originOf(posesOf(golem())['arm']!.model)).length, lessThan(1));
    expect(picture.notes.join(' '), contains('main_hand on arm'));
  });

  test('should carry the width, background and shadow of a text', () {
    final JsonMap rig = updateBone(golem(), 'label', (JsonMap bone) {
      (bone['visual']! as JsonMap)
        ..['lineWidth'] = 80
        ..['background'] = '#80ff0000'
        ..['shadow'] = true;
    });
    final WorldText text = pictureOf(rig).things.whereType<WorldText>().single;
    expect(text.lineWidth, 80);
    expect(text.plate, 0x80FF0000);
    expect(text.shadow, isTrue);
  });

  test('should grow about the feet with the scale of the NPC', () {
    final Matrix4 plain = partOf(pictureOf(golem()), 'arm').matrix, twice = partOf(pictureOf(golem(), scale: 2), 'arm').matrix;
    expect((twice.translation - plain.translation * 2).length, lessThan(1e-6));
  });

  test('should keep its meshes while only the pose changes', () {
    final JsonMap walk = readFixture('animation/clips/golem-walk.json')! as JsonMap;
    final FigureParts first = figureOf(pictureOf(golem(), clip: walk)).parts, later = figureOf(pictureOf(golem(), clip: walk, tick: 5)).parts;
    expect(later.map((FigurePart part) => part.name), first.map((FigurePart part) => part.name));
    expect(later.any((FigurePart part) => (part.matrix.translation - first.singleWhere((FigurePart each) => each.name == part.name).matrix.translation).length > 1e-3), isTrue);
  });
}

typedef FigureParts = List<FigurePart>;

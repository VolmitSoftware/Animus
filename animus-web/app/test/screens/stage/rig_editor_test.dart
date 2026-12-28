import 'package:animus_editor/host/slots.dart' show StagePoint, StageView;
import 'package:animus_editor/logic/gui/gui_json.dart' show asMap;
import 'package:animus_editor/logic/rig_edit.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/parts/stage/stage_controller.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:block_stage/block_stage.dart' show ScreenPoint, StageThing, Vector3, WorldText;
import 'package:test/test.dart';

import '../../support/page.dart';
import 'stage_page.dart';

const String _walk = '/animation/town:golem%2Fwalk', _wave = '/animation/town:golem%2Fwave', _golem = '/rig/town:golem';

late DrawnStages _drawn;

/// The editor of the golem, with one of its animations or at rest.
Future<TestPage> openRig(String at, {double width = 1440, bool advanced = true}) => TestPage.open(files: townOf('rig_editor'), at: at, width: width, advanced: advanced, slots: (_drawn = DrawnStages()).slots);

extension on TestPage {
  JsonMap get rig => json(DocumentKind.rig, 'town:golem')! as JsonMap;
  JsonMap clip([String name = 'walk']) => json(DocumentKind.animation, 'town:golem/$name')! as JsonMap;
  List<Object?> ticks(int track, [String name = 'walk']) => <Object?>[for (final JsonMap each in keyframesOf(tracksOf(clip(name))[track])) each['tick']];
  List<String> get bones => <String>[for (final JsonMap each in bonesOf(rig)) '${each['id']}'];

  Future<void> key(String id, String keys) async {
    driver.byId(id)
      ..focus()
      ..press(keys);
    await settle();
  }

  Future<void> dock(String tab) async {
    driver.tab(RegExp('^$tab')).tap();
    await settle();
  }

  /// Gives a lane a width of ten pixels for each of its twenty ticks.
  void lay(String lane, List<String> marks) {
    driver.byId('rig-line-$lane').place(const BoxArea(200, 700, 200, 28));
    for (final String each in marks) {
      driver.byId(each).place(const BoxArea(200, 700, 20, 28));
    }
  }

  Future<void> measure() => _drawn.measure(this, 'Golem');

  void sound() => expect(driver.faults, isEmpty);
}

void main() {
  for (final (String name, double width, bool advanced) in pages) {
    test('A rig and an animation open soundly at $name', () async {
      final TestPage page = await openRig(_walk, width: width, advanced: advanced);
      page.sound();
      if (advanced) {
        if (width < 760) await page.dock('Timeline');
        page.driver.button('Play').mustExist();
      }
      await page.go(_golem);
      page.sound();
      await page.close();
    });
  }

  group('Bones', () {
    test('The arrow keys go through the tree and Enter picks', () async {
      final TestPage page = await openRig(_golem);
      await page.dock('Bones');
      page.driver.byId('rig-bone-root').focus();
      page.driver.press('ArrowDown');
      page.driver.press('ArrowDown');
      expect(page.driver.focused.name, startsWith('head'));
      page.driver.press('Enter');
      await page.settle();
      page.driver.role('img', RegExp('bone head picked')).mustExist();
      page.sound();
      await page.close();
    });

    test('A new bone hangs from the picked one and asks for its name', () async {
      final TestPage page = await openRig(_golem);
      await page.dock('Bones');
      page.driver.byId('rig-bone-head').tap();
      await page.settle();
      await page.press('Add child to head');
      expect(page.bones, contains('bone'));
      expect(parentOf(boneById(page.rig, 'bone')!), 'head');
      final PageFind field = page.driver.field('Name of the bone');
      expect(field.isFocused, isTrue);
      field
        ..edit('jaw')
        ..press('Enter');
      await page.settle();
      expect(page.bones, contains('jaw'));
      page.sound();
      await page.close();
    });

    test('A new name goes into sockets and tracks, and a taken one is refused', () async {
      final TestPage page = await openRig(_walk);
      await page.dock('Bones');
      page.driver.byId('rig-bone-arm').tap();
      await page.settle();
      await page.dock('Bone\$');
      final PageFind name = page.driver.field('Name');
      name
        ..edit('head')
        ..press('Enter');
      await page.settle();
      expect(page.bones, contains('arm'));
      expect(name.description, isNotEmpty);
      name
        ..edit('left_arm')
        ..press('Enter');
      await page.settle();
      expect(page.bones, isNot(contains('arm')));
      expect(asMap(page.rig['sockets'])['main_hand'], 'left_arm');
      expect(<Object?>[for (final JsonMap each in tracksOf(page.clip())) each['bone']], <String>['torso', 'head', 'left_arm', 'left_arm']);
      page.driver.press('Mod+z');
      await page.settle();
      expect(page.bones, contains('arm'));
      expect(tracksOf(page.clip())[2]['bone'], 'arm');
      page.sound();
      await page.close();
    });

    test('Delete takes the tracks of the bone along, and Undo brings all back', () async {
      final TestPage page = await openRig(_walk);
      await page.dock('Bones');
      page.driver.byId('rig-bone-torso').focus();
      page.driver.press('Delete');
      await page.settle();
      expect(page.bones, <String>['root', 'head', 'arm', 'label']);
      expect(parentOf(boneById(page.rig, 'head')!), 'root');
      expect(tracksOf(page.clip()), hasLength(3));
      page.driver.text('Deleted torso and 1 track in 1 animation').mustExist();
      page.driver.button('Undo').last.tap();
      await page.settle();
      expect(page.bones, <String>['root', 'torso', 'head', 'arm', 'label']);
      expect(tracksOf(page.clip()), hasLength(4));
      await page.close();
    });

    test('Rest values, sockets and the body are written to the rig', () async {
      final TestPage page = await openRig(_golem);
      await page.dock('Bones');
      page.driver.byId('rig-bone-head').tap();
      await page.settle();
      await page.dock('Bone\$');
      page.driver.field(RegExp('Pivot.*Y|Y.*Pivot'))
        ..edit('1.8')
        ..press('Enter');
      await page.settle();
      expect(boneById(page.rig, 'head')!['pivot'], <num>[0, 1.8, 0]);
      page.driver.role('radio', 'With body').tap();
      await page.settle();
      expect(page.rig['body'], 'shown');
      page.sound();
      await page.close();
    });
  });

  group('Handles', () {
    test('An arrow key moves the bone at rest, and ten presses are one step of Undo', () async {
      final TestPage page = await openRig(_golem);
      await page.measure();
      await page.dock('Bones');
      page.driver.byId('rig-bone-head').tap();
      await page.settle();
      page.driver.byId('rig-handle-x').focus();
      for (int press = 0; press < 10; press++) {
        page.driver.press('ArrowRight');
      }
      await page.settle();
      expect((boneById(page.rig, 'head')!['pivot']! as List<Object?>).first, greaterThan(0));
      page.driver.press('Mod+z');
      await page.settle();
      expect(boneById(page.rig, 'head')!['pivot'], <num>[0, 1.6, 0]);
      await page.close();
    });

    test('With an animation open the handle keys the bone at the playhead', () async {
      final TestPage page = await openRig(_walk);
      await page.measure();
      await page.dock('Bones');
      page.driver.byId('rig-bone-torso').tap();
      await page.settle();
      page.driver.byId('rig-ruler').focus();
      for (int press = 0; press < 5; press++) {
        page.driver.press('ArrowRight');
      }
      page.driver.role('radio', 'Rotate').tap();
      await page.settle();
      await page.key('rig-handle-y', 'ArrowRight');
      expect(page.ticks(0), <num>[0, 5, 10, 20]);
      expect(boneById(page.rig, 'torso')!['rotation'], isNull);
      page.sound();
      await page.close();
    });

    test('A drag writes one step when it ends, and Escape leaves the file alone', () async {
      final TestPage page = await openRig(_golem);
      await page.measure();
      await page.dock('Bones');
      page.driver.byId('rig-bone-head').tap();
      await page.settle();
      final JsonMap before = page.rig;
      final PageGrip dropped = page.driver.byId('rig-handle-x').grab()..moveBy(30, 0);
      page.driver.byId('rig-handle-x').press('Escape');
      dropped.release();
      await page.settle();
      expect(page.rig, before);
      final PageGrip held = page.driver.byId('rig-handle-x').grab()..moveBy(30, 0);
      expect(page.rig, before);
      held.release();
      await page.settle();
      expect(boneById(page.rig, 'head')!['pivot'], isNot(<num>[0, 1.6, 0]));
      page.driver.press('Mod+z');
      await page.settle();
      expect(boneById(page.rig, 'head')!['pivot'], <num>[0, 1.6, 0]);
      await page.close();
    });
  });

  group('The stage', () {
    StagePoint at(StageController stage, Vector3 place) {
      final ScreenPoint point = stage.locate(place)!;
      return StagePoint(point.x, point.y);
    }

    List<String> shown() => <String>[
          for (final StageThing each in _drawn.stage('Golem').stage.things) each.key,
        ];

    Vector3 joint(TestPage page, String bone) {
      final List<Object?> pivot = boneById(page.rig, bone)!['pivot']! as List<Object?>;
      return Vector3((pivot[0]! as num).toDouble(), (pivot[1]! as num).toDouble(), (pivot[2]! as num).toDouble());
    }

    test('A press on a joint picks its bone, two show it alone, and two more all again', () async {
      final TestPage page = await openRig(_golem);
      await page.measure();
      final StageView view = _drawn.view('Golem');
      final StagePoint on = at(view.controller, joint(page, 'arm'));
      expect(shown(), <String>['rig/label']);
      void press(int times) => page.driver.run(() {
            for (int time = 0; time < times; time++) {
              view.onPick!(on);
            }
          });
      press(1);
      await page.settle();
      page.driver.role('img', RegExp('bone arm picked')).mustExist();
      expect(shown(), <String>['rig/label']);
      press(1);
      await page.settle();
      expect(shown(), isEmpty);
      page.driver.text('Only arm').mustExist();
      press(2);
      await page.settle();
      expect(shown(), <String>['rig/label']);
      page.driver.text('Only arm').mustBeGone();
      page.driver.run(() => view.onPick!(const StagePoint(2, 2)));
      await page.settle();
      page.driver.role('img', RegExp('bone arm picked')).mustExist();
      page.sound();
      await page.close();
    });

    test('The bone under the pointer has its name beside it', () async {
      final TestPage page = await openRig(_golem);
      await page.measure();
      final StageView view = _drawn.view('Golem');
      final int before = page.driver.text('torso').count;
      page.driver.run(() => expect(view.onPoint!(at(view.controller, joint(page, 'torso'))), isTrue));
      await page.settle();
      expect(page.driver.text('torso').count, before + 1);
      page.driver.run(() => expect(view.onPoint!(null), isFalse));
      await page.settle();
      expect(page.driver.text('torso').count, before);
      await page.close();
    });

    test('1, 2 and 3 look from the front, the side and above, and the bar says which', () async {
      final TestPage page = await openRig(_golem);
      await page.measure();
      final StageController stage = _drawn.stage('Golem');
      final PageFind picture = page.driver.role('img', RegExp('Golem'))..focus();
      for (final (String key, StageSide side) in <(String, StageSide)>[('1', StageSide.front), ('2', StageSide.side), ('3', StageSide.top)]) {
        picture.press(key);
        await page.settle();
        expect(stage.side, side);
        expect(page.driver.role('radio', side.label).isChecked, isTrue, reason: side.label);
      }
      picture.press('ArrowLeft');
      await page.settle();
      expect(stage.side, isNull);
      expect(page.driver.role('radio', 'Top').isChecked, isFalse);
      page.driver.role('radio', 'Front').tap();
      await page.settle();
      expect(stage.side, StageSide.front);
      page.sound();
      await page.close();
    });

    test('The rig walks over the ground while its walk plays, and the view goes along', () async {
      final TestPage page = await openRig(_walk);
      await page.measure();
      final StageController stage = _drawn.stage('Golem');
      final Vector3 home = stage.camera.eye.place;
      await page.key('rig-ruler', 'Space');
      expect((stage.stage['rig/label']! as WorldText).place.z, greaterThan(.5));
      expect(stage.camera.eye.place.z - home.z, greaterThan(.5));
      await page.close();
    });

    test('What an event of the animation does is seen when the playhead passes it', () async {
      final TestPage page = await openRig(_walk);
      await page.measure();
      await page.key('rig-ruler', 'Space');
      await page.settle(const Duration(seconds: 1));
      _drawn.stage('Golem').frame;
      expect(shown(), contains(startsWith('events/')));
      await page.close();
    });
  });

  group('Keyframes', () {
    test('The arrow keys move one, over the ticks that are taken', () async {
      final TestPage page = await openRig(_walk);
      await page.key('rig-key-1-1', 'ArrowRight');
      expect(page.ticks(1), <num>[0, 6, 10]);
      await page.key('rig-key-1-1', 'Shift+ArrowLeft');
      expect(page.ticks(1), <num>[0, 5.75, 10]);
      for (int press = 0; press < 5; press++) {
        page.driver.press('ArrowRight');
        await page.settle();
      }
      expect(page.ticks(1), <num>[0, 10, 10.75]);
      expect(page.driver.focused.id, 'rig-key-1-2');
      page.sound();
      await page.close();
    });

    test('A drag moves one to a quarter of a tick, and not onto another', () async {
      final TestPage page = await openRig(_walk);
      page.lay('1', <String>['rig-key-1-1']);
      page.driver.byId('rig-key-1-1').drag(23, 0);
      await page.settle();
      expect(page.ticks(1), <num>[0, 7.25, 10]);
      page.lay('1', <String>['rig-key-1-1']);
      page.driver.byId('rig-key-1-1').drag(27.5, 0);
      await page.settle();
      expect(page.ticks(1), <num>[0, 7.25, 10]);
      page.driver.text('Tick 10 has a keyframe already').mustExist();
      await page.close();
    });

    test('Delete removes one, and the track with its last', () async {
      final TestPage page = await openRig(_wave);
      await page.key('rig-key-1-1', 'Delete');
      expect(page.ticks(1, 'wave'), <num>[0]);
      page.driver.text('Removed the keyframe at tick 6').mustExist();
      await page.key('rig-key-1-0', 'Backspace');
      expect(tracksOf(page.clip('wave')), hasLength(2));
      page.driver.press('Mod+z');
      page.driver.press('Mod+z');
      await page.settle();
      expect(page.ticks(1, 'wave'), <num>[0, 6]);
      page.sound();
      await page.close();
    });

    test('The button keys the picked bone at the playhead on the chosen channel', () async {
      final TestPage page = await openRig(_walk);
      await page.dock('Bones');
      page.driver.byId('rig-bone-label').tap();
      await page.settle();
      page.driver.byId('rig-ruler').focus();
      page.driver.press('PageUp');
      await page.settle();
      await page.press('Add keyframe to label');
      final List<JsonMap> tracks = tracksOf(page.clip());
      expect(tracks, hasLength(5));
      expect(tracks.last['bone'], 'label');
      expect(tracks.last['target'], 'rotation');
      expect(keyframesOf(tracks.last), hasLength(1));
      page.sound();
      await page.close();
    });

    test('A picked keyframe shows its values, curve and tick in the dock', () async {
      final TestPage page = await openRig(_walk);
      page.driver.byId('rig-key-0-1').tap();
      await page.settle();
      expect(page.driver.byId('rig-key-0-1').isPressed, isTrue);
      page.driver.role('group', 'Keyframe').mustExist();
      page.driver.field('Tick')
        ..edit('12')
        ..press('Enter');
      await page.settle();
      expect(page.ticks(0), <num>[0, 12, 20]);
      page.driver.button('Delete keyframe').tap();
      await page.settle();
      expect(page.ticks(0), <num>[0, 20]);
      page.sound();
      await page.close();
    });

    test('An event has the fields that an animation can use', () async {
      final TestPage page = await openRig(_walk);
      page.driver.byId('rig-event-0').tap();
      await page.settle();
      for (final String each in <String>['Sound', 'Volume', 'Pitch', 'Radius']) {
        page.driver.field(each).mustExist();
      }
      for (final String each in <String>['Head tilt', 'At', 'At player', 'Player', 'Audience']) {
        page.driver.field(each).mustBeGone();
      }
      page.sound();
      await page.close();
    });

    test('An event is added at the playhead, moved by key and removed', () async {
      final TestPage page = await openRig(_walk);
      page.driver.byId('rig-ruler').focus();
      page.driver.press('ArrowRight');
      page.driver.press('ArrowRight');
      await page.press('Event here');
      expect(<Object?>[for (final JsonMap each in eventsOf(page.clip())) each['tick']], <num>[2, 10]);
      await page.key('rig-event-0', 'ArrowRight');
      expect(<Object?>[for (final JsonMap each in eventsOf(page.clip())) each['tick']], <num>[3, 10]);
      await page.key('rig-event-0', 'Delete');
      expect(eventsOf(page.clip()), hasLength(1));
      page.sound();
      await page.close();
    });
  });

  group('Playback', () {
    test('Space on the ruler plays and pauses, and the playhead follows', () async {
      final TestPage page = await openRig(_walk);
      final PageFind ruler = page.driver.byId('rig-ruler');
      expect(ruler.value, 'Tick 0, 0 s');
      await page.key('rig-ruler', 'Space');
      page.driver.button('Pause').mustExist();
      expect(ruler.value, isNot('Tick 0, 0 s'));
      page.driver.press('Space');
      await page.settle();
      page.driver.button('Play').mustExist();
      final String rests = ruler.value;
      await page.settle();
      expect(ruler.value, rests);
      page.driver.press('End');
      expect(ruler.value, startsWith('Tick 20'));
      page.driver.press('Home');
      expect(ruler.value, startsWith('Tick 0'));
      page.driver.press('Shift+ArrowRight');
      expect(ruler.value, startsWith('Tick 0.25'));
      page.sound();
      await page.close();
    });

    test('Speed and what comes after the end are menus', () async {
      final TestPage page = await openRig(_walk);
      await page.press('Speed, 1x');
      await page.pick('0.5x');
      page.driver.button('Speed, 0.5x').mustExist();
      await page.press('After the end, Loop');
      await page.pick('Back and forth');
      expect(page.clip()['loop'], 'pingpong');
      page.sound();
      await page.close();
    });

    test('A shorter end cuts what stands behind it and says so', () async {
      final TestPage page = await openRig(_walk);
      page.driver.field('Length in ticks')
        ..edit('8')
        ..press('Enter');
      await page.settle();
      expect(page.clip()['durationTicks'], 8);
      expect(page.ticks(1), <num>[0, 5]);
      expect(eventsOf(page.clip()), isEmpty);
      page.driver.text(RegExp(r'^Shortened to 8 ticks\. ')).mustExist();
      page.driver.button('Undo').last.tap();
      await page.settle();
      expect(page.ticks(1), <num>[0, 5, 10]);
      page.sound();
      await page.close();
    });
  });

  group('Animations', () {
    test('The menu goes from one to the other and keeps the picked bone', () async {
      final TestPage page = await openRig(_walk);
      await page.dock('Bones');
      page.driver.byId('rig-bone-arm').tap();
      await page.settle();
      page.driver.button('Animation, ${page.driver.byId('file-name').words}').tap();
      await page.settle();
      await page.pick('Rest pose');
      expect(page.address, '/rig/town%3Agolem');
      page.driver.role('img', RegExp('bone arm picked')).mustExist();
      page.driver.byId('rig-ruler').mustBeGone();
      page.sound();
      await page.close();
    });

    test('A new one starts in the dialog with this rig filled in', () async {
      final TestPage page = await openRig(_golem);
      page.driver.button(RegExp('^Animation, ')).tap();
      await page.settle();
      await page.pick('New animation');
      page.driver.dialog().mustExist();
      page.sound();
      await page.close();
    });

    test('A name without its animation offers to create it', () async {
      final TestPage page = await openRig(_golem);
      await page.dock('Bones');
      page.driver.text(RegExp('Idle is not in this workspace')).mustExist();
      await page.press('Create Idle');
      expect(page.json(DocumentKind.animation, 'town:golem/idle'), isNotNull);
      expect(page.address, '/animation/town%3Agolem%2Fidle');
      page.sound();
      await page.close();
    });

    test('Names are added, renamed and removed', () async {
      final TestPage page = await openRig(_golem);
      await page.dock('Bones');
      await page.press('Add name');
      final JsonMap names = animationNames(page.rig);
      expect(names, hasLength(3));
      final String added = names.keys.last;
      final PageFind field = page.driver.field('Name $added');
      expect(field.isFocused, isTrue);
      field
        ..edit('walk')
        ..press('Enter');
      await page.settle();
      expect(animationNames(page.rig), contains(added));
      page.driver.field('Name $added')
        ..edit('greet')
        ..press('Enter');
      await page.settle();
      expect(animationNames(page.rig), contains('greet'));
      await page.press('Remove greet');
      expect(animationNames(page.rig), hasLength(2));
      page.driver.text('Removed the name greet').mustExist();
      page.sound();
      await page.close();
    });
  });

  test('On a phone the stage and the timeline are tabs', () async {
    final TestPage page = await openRig(_walk, width: 390);
    await page.dock('Timeline');
    page.driver.byId('rig-ruler').mustExist();
    await page.key('rig-key-1-1', 'ArrowRight');
    expect(page.ticks(1), <num>[0, 6, 10]);
    expect(page.driver.tab(RegExp('^Timeline')).isSelected, isTrue);
    await page.dock('Keyframe');
    page.driver.role('group', 'Keyframe').mustExist();
    page.sound();
    await page.close();
  });

  test('On a tablet the sides stand in the menu of the stage', () async {
    final TestPage page = await openRig(_golem, width: 768);
    page.driver.role('radio', 'Front').mustBeGone();
    await page.openMenu('More for the view');
    await page.pick('Front');
    expect(_drawn.stage(RegExp('^Golem')).side, StageSide.front);
    page.sound();
    await page.close();
  });

  test('On a phone Reset view stands in the menu of the stage', () async {
    final TestPage page = await openRig(_golem, width: 390);
    final StageController stage = _drawn.stage(RegExp('^Golem'));
    page.driver.run(() => stage.key('ArrowLeft'));
    expect(stage.touched, isTrue);
    page.driver.button('Reset view').mustBeGone();
    await page.openMenu('More for the view');
    await page.pick('Reset view');
    await page.settle(const Duration(seconds: 1));
    expect(stage.touched, isFalse);
    page.sound();
    await page.close();
  });

  test('An animation of a rig that is not here says which', () async {
    final Map<String, Object> clip = <String, Object>{'schemaVersion': 1, 'revision': 1, 'id': 'town:ghost/float', 'rig': 'town:ghost', 'durationTicks': 10, 'loop': 'loop', 'tracks': <Object?>[]};
    final TestPage page = await TestPage.open(files: filesOf(<String, Object?>{'animations/town/ghost/float.json': clip}), at: '/animation/town:ghost%2Ffloat', advanced: true);
    page.driver.button('Show rigs').mustExist();
    page.sound();
    await page.close();
  });
}

import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/inspect/behavior_steps.dart';
import 'package:animus_editor/logic/inspect/inspect_schemas.dart';
import 'package:animus_editor/screens/behavior/step_place.dart';
import 'package:test/test.dart';

import 'town.dart';

const StepPlace _main = StepPlace.list(<JsonStep>['routines', 'main', 'steps']);
const StepPlace _alarm = StepPlace.list(<JsonStep>['routines', 'alarm', 'steps']);
const StepPlace _yes = StepPlace.list(<JsonStep>['routines', 'main', 'steps', 2, 'then', 'steps']);
const StepPlace _no = StepPlace.single(<JsonStep>['routines', 'main', 'steps', 2, 'else']);

String _texts(StepPlace place, JsonMap document) => place.read(document).map((Object? each) => asMap(asMap(each)['arguments'])['text'] ?? asMap(each)['type']).join(' ');

void main() {
  final JsonMap document = guard();

  test('should read a sequence as its steps and any other field as one', () {
    expect(StepPlace.of(document, const <JsonStep>['routines', 'main', 'steps', 2, 'then']), _yes);
    expect(StepPlace.of(document, const <JsonStep>['routines', 'main', 'steps', 2, 'else']), _no);
    expect(_no.at(0), r'$.routines.main.steps[2].else');
    expect(_yes.at(0), r'$.routines.main.steps[2].then.steps[0]');
  });

  test('should turn a field with one step into a sequence when another is added', () {
    final JsonMap before = _no.insert(document, 0, say('First.'));
    final StepPlace now = StepPlace.of(before, _no.steps);
    expect(now.single, isFalse);
    expect(_texts(now, before), 'First. Who are you?');
    expect(_texts(now, _no.insert(document, 1, say('Last.'))), 'Who are you? Last.');
  });

  test('should take out the No with its only step, and leave a Yes that can be filled again', () {
    expect(asMap(readIn(_no.remove(document, 0), const <JsonStep>['routines', 'main', 'steps', 2])).containsKey('else'), isFalse);
    const StepPlace loop = StepPlace.single(<JsonStep>['routines', 'main', 'steps', 3, 'body']);
    expect(readIn(loop.remove(document, 0), loop.steps), <String, Object?>{'type': 'sequence', 'steps': <Object?>[]});
  });

  test('should move a step into another list, also when that shifts the target', () {
    final JsonMap down = moveBetween(document, _main, 0, _yes, 1)!;
    expect(_texts(_main, down), 'wait condition repeat');
    expect(_texts(const StepPlace.list(<JsonStep>['routines', 'main', 'steps', 1, 'then', 'steps']), down), 'Pass, friend. Halt!');
    final JsonMap out = moveBetween(document, _yes, 0, _main, 0)!;
    expect(_texts(_main, out), 'Pass, friend. Halt! wait condition repeat');
    expect(_texts(const StepPlace.list(<JsonStep>['routines', 'main', 'steps', 3, 'then', 'steps']), out), '');
  });

  test('should move the only step of a No and leave none behind', () {
    final JsonMap moved = moveBetween(document, _no, 0, _alarm, 1)!;
    expect(_texts(_alarm, moved), 'Alarm! Who are you?');
    expect(asMap(readIn(moved, const <JsonStep>['routines', 'main', 'steps', 2])).containsKey('else'), isFalse);
  });

  test('should refuse to move a step into itself', () {
    expect(canMoveStep(_main, 2, _yes), isFalse);
    expect(moveBetween(document, _main, 2, _no, 0), isNull);
    expect(canMoveStep(_main, 3, _yes), isTrue);
  });

  test('should give a step that stands alone an id that leads back to it', () {
    expect(singleOf(singleId(_no)), _no);
    expect(singleOf('something'), isNull);
  });

  test('should paste a copied step with the variable that it reads', () {
    final CopiedStep copied = copyStep(document, <String, Object?>{'type': 'set', 'variable': 'count', 'value': 3}, InspectSchemas.embedded.catalog);
    final JsonMap empty = <String, Object?>{...guard()}..remove('variables');
    final JsonMap pasted = _alarm.paste(empty, 0, copied);
    expect(asMap(asMap(pasted['variables'])['count'])['type'], 'integer');
    expect(asMap(_alarm.read(pasted)[1])['variable'], 'count');
  });
}

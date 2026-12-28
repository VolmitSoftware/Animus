// Review's field lists: what each changed file changes, field by field,
// old to new, and what Compare's merge takes from each side.
import 'package:animus_editor/logic/change_sets.dart';
import 'package:animus_editor/logic/json_merge.dart';
import 'package:animus_editor/logic/page/compare_rows.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/model/server_binding.dart';
import 'package:test/test.dart';

void main() {
  group('fieldChanges', () {
    test('should compare lists whole and list removed fields', () {
      final List<FieldChange> changes = fieldChanges(
        <String, Object?>{'lines': <Object?>['a', 'b'], 'skin': 'baker'},
        <String, Object?>{'lines': <Object?>['b', 'a']},
      );
      expect(changes.map((FieldChange change) => change.path), <String>[r'$.lines', r'$.skin']);
      expect(isAbsent(changes.last.after), isTrue);
    });

    test('should find nothing between equal copies', () {
      expect(fieldChanges(<String, Object?>{'a': 1, 'revision': 2}, <String, Object?>{'a': 1, 'revision': 5}), isEmpty);
    });
  });

  group('reviewBase', () {
    const ServerBase town = ServerBase(revision: 3, hash: 'sha256:x', path: 'npcs/town/baker.json', source: <String, Object?>{'name': 'Baker'});
    const ServerBinding binding = ServerBinding(serverId: 's', fingerprint: 'f', bases: <String, ServerBase>{'npc:town/baker': town});

    test('should compare a move with the copy the server has at its old id', () {
      const DraftChange moved = DraftChange('npc:market/baker', DocumentKind.npc, 'market/baker', DraftState.moved, null, from: 'town/baker');
      expect(reviewBase(moved, binding), town.source);
    });

    test('should compare a new file with nothing and know when the server copy is not here', () {
      expect(isAbsent(reviewBase(const DraftChange('npc:new', DocumentKind.npc, 'new', DraftState.created, null), binding)), isTrue);
      expect(reviewBase(const DraftChange('npc:town/baker', DocumentKind.npc, 'town/baker', DraftState.modified, null), binding), town.source);
      expect(reviewBase(const DraftChange('npc:other', DocumentKind.npc, 'other', DraftState.modified, null), binding), isNull);
    });
  });

  group('mergedFields', () {
    test('should name what the merge takes from the server and what it keeps of yours', () {
      final Map<String, Object?> base = <String, Object?>{'name': 'Baker', 'spawned': true, 'position': <String, Object?>{'x': 1}};
      final Map<String, Object?> mine = <String, Object?>{'name': 'Head baker', 'spawned': true, 'position': <String, Object?>{'x': 5}};
      final Map<String, Object?> server = <String, Object?>{'name': 'Baker', 'spawned': false, 'position': <String, Object?>{'x': 9}};
      final MergeResult merge = mergeJson(base, mine, server);
      final ({List<FieldChange> server, List<FieldChange> mine}) fields = mergedFields(base, mine, server, merge.conflicts);
      expect(<String>[for (final FieldChange each in fields.server) each.path], <String>[r'$.spawned'], reason: 'the server-only change merges in by itself and is listed');
      expect(<String>[for (final FieldChange each in fields.mine) each.path], <String>[r'$.name']);
      expect(merge.conflicts.single.path, r'$.position.x', reason: 'the field both changed is the conflict, in neither list');
    });

    test('should list nothing when a side is gone', () {
      final ({List<FieldChange> server, List<FieldChange> mine}) gone = mergedFields(<String, Object?>{'a': 1}, <String, Object?>{'a': 2}, null, const <MergeConflict>[]);
      expect(gone.server, isEmpty);
      expect(gone.mine, isEmpty);
    });
  });
}

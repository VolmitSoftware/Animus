import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/offline/new_documents.dart';
import 'package:animus_editor/logic/shared_schemas.dart';
import 'package:animus_editor/model/animus_document.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/state/editor_store.dart';
import 'package:animus_editor/state/workspace_records.dart';
import 'package:animus_editor/state/workspace_repository.dart';
import 'package:test/test.dart';

import 'screens/moves/moves.dart' show filesOf;

const DocumentKind _rig = DocumentKind.rig, _animation = DocumentKind.animation;

/// Two rigs, each with an animation that it plays.
Map<String, Object?> _files() => <String, Object?>{
      for (final String name in const <String>['golem', 'owl']) ...<String, Object?>{
        'rigs/town/$name.json': <String, Object?>{
          ...newRig('town:$name'),
          'animations': <String, Object?>{'idle': 'town:$name-idle'},
        },
        'animations/town/$name-idle.json': newRigAnimation('town:$name-idle', 'town:$name', newRig('town:$name')),
      },
    };

void main() {
  late EditorStore store;

  setUp(() async {
    store = EditorStore(repository: MemoryWorkspaceRepository(MemoryWorkspaceRecords()), schemas: SharedSchemas.embedded, newId: () => 'ws-checks');
    await store.openFiles('Town', filesOf(_files()));
  });

  List<String?> codes(DocumentKind kind, String id) => <String?>[for (final Diagnostic each in store.document(kind, id)!.diagnostics) each.code];

  Future<void> rename(String rig, String from, String to) => store.commit(documents: <DocumentChange>[
        DocumentChange.update(_rig, rig, (Object? json) => <String, Object?>{
              ...asMap(json),
              'bones': <Object?>[
                for (final Object? bone in asList(asMap(json)['bones']))
                  <String, Object?>{...asMap(bone), if (asMap(bone)['id'] == from) 'id': to, if (asMap(bone)['parent'] == from) 'parent': to},
              ],
            }),
      ]);

  test('should store the file that the screen has checked, not check it a second time', () async {
    final Future<void> writing = store.commit(documents: <DocumentChange>[
      DocumentChange.update(_animation, 'town:owl-idle', (Object? json) => <String, Object?>{...asMap(json), 'loop': 'once'}),
    ]);
    final List<Diagnostic> seen = store.shown(_animation, 'town:owl-idle')!.diagnostics;
    final Object? json = store.shown(_animation, 'town:owl-idle')!.json;
    await writing;
    expect(asMap(json)['loop'], 'once');
    expect(store.document(_animation, 'town:owl-idle')!.json, same(json));
    expect(store.document(_animation, 'town:owl-idle')!.diagnostics, seen);
  });

  test('should check only the animations of the rig that changed, and take that back with Undo', () async {
    final AnimusDocument owl = store.document(_rig, 'town:owl')!, owlIdle = store.document(_animation, 'town:owl-idle')!;
    final String bone = asMap(asList(asMap(store.document(_animation, 'town:golem-idle')!.json)['tracks']).first)['bone']! as String;
    expect(codes(_animation, 'town:golem-idle'), isEmpty);

    await rename('town:golem', bone, 'other');
    expect(codes(_animation, 'town:golem-idle'), contains('animation-bone'));
    expect(store.document(_rig, 'town:owl'), same(owl));
    expect(store.document(_animation, 'town:owl-idle'), same(owlIdle));

    await rename('town:golem', 'other', bone);
    expect(codes(_animation, 'town:golem-idle'), isEmpty, reason: 'the old problem does not stay');
    await store.undo();
    expect(codes(_animation, 'town:golem-idle'), contains('animation-bone'));
  });

  test('should say in the rig that an animation of it was deleted', () async {
    expect(codes(_rig, 'town:golem'), isEmpty);
    await store.commit(documents: const <DocumentChange>[DocumentChange(_animation, 'town:golem-idle', null)]);
    expect(codes(_rig, 'town:golem'), <String>['rig-animation-missing']);
    expect(codes(_rig, 'town:owl'), isEmpty);
  });
}

import 'package:animus_editor/mc/npc/touched_parts.dart';
import 'package:block_stage/block_stage.dart';
import 'package:test/test.dart';

void main() {
  test('should name the slot whose item changed, and the body for the rest', () {
    const Map<String, Object?> before = <String, Object?>{
      'type': 'minecraft:player',
      'equipment': <String, Object?>{
        'head': <String, Object?>{'id': 'minecraft:iron_helmet'},
        'feet': <String, Object?>{'id': 'minecraft:iron_boots'},
      },
    };
    Set<String> after(Map<String, Object?> more) => touchedParts(before, <String, Object?>{...before, ...more});
    expect(after(const <String, Object?>{}), isEmpty);
    expect(
      after(const <String, Object?>{
        'equipment': <String, Object?>{
          'head': <String, Object?>{'id': 'minecraft:gold_helmet'},
          'feet': <String, Object?>{'id': 'minecraft:iron_boots'},
          'legs': <String, Object?>{'id': 'minecraft:iron_leggings'},
        },
      }),
      <String>{'equipment:head', 'equipment:legs'},
    );
    expect(after(const <String, Object?>{'skin': 'abc'}), <String>{''});
    expect(after(const <String, Object?>{'behaviors': <String>['town:greet']}), isEmpty);
  });

  test('should outline only the touched parts', () {
    final Mesh mesh = MeshBuilder().build();
    FigurePart part(String name) => FigurePart(name, mesh: mesh, texture: 't', matrix: Matrix4.identity());
    final Figure figure = Figure('npc', place: Matrix4.identity(), shadow: .5, pressable: false, parts: <FigurePart>[part('head'), part('equipment:head:trim'), part('equipment:headless')]);
    final Figure marked = markParts(figure, const <String>{'equipment:head'}, 0xFF112233);
    expect(<bool>[for (final FigurePart each in marked.parts) each.outlined], <bool>[false, true, false]);
    expect((marked.glow, marked.shadow, marked.pressable), (0xFF112233, .5, false));
    expect(markParts(figure, const <String>{''}, 1).parts.every((FigurePart each) => each.outlined), isTrue);
  });
}

import '../../frame/editor_scope.dart';

/// The time of day on a stage. The one chosen last holds for every stage that
/// opens after it.
enum StageDay {
  day('Day', 6000),
  dusk('Dusk', 12500),
  night('Night', 18000);

  const StageDay(this.label, this.ticks);

  final String label;
  final double ticks;

  static final Expando<StageDay> _chosen = Expando<StageDay>('time of day');

  static StageDay of(Editor editor) => _chosen[editor] ?? day;

  void choose(Editor editor) => _chosen[editor] = this;
}

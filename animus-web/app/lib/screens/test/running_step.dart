import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';

/// The step of a behavior that a test is at while it plays. One for the whole
/// page, so that the steps beside the test can show it.
final class RunningStep {
  RunningStep._();

  static final Expando<RunningStep> _all = Expando<RunningStep>('running step');

  static RunningStep of(Editor editor) => _all[editor] ??= RunningStep._();

  (String, String)? _now;
  final List<VoidCallback> _listeners = <VoidCallback>[];

  /// The behavior and the path of the step in it.
  (String, String)? get now => _now;
  set now((String, String)? next) {
    if (next == _now) return;
    _now = next;
    for (final VoidCallback each in <VoidCallback>[..._listeners]) {
      each();
    }
  }

  void addListener(VoidCallback listener) => _listeners.add(listener);
  void removeListener(VoidCallback listener) => _listeners.remove(listener);
}

/// Stands at a row while one of its steps runs.
class RunningMark extends StatefulWidget {
  const RunningMark(this.behavior, this.paths, {super.key});

  final String behavior;
  final Set<String> paths;

  @override
  State<RunningMark> createState() => _RunningMarkState();
}

class _RunningMarkState extends State<RunningMark> {
  RunningStep? _running;
  bool _here = false;

  bool get _is => switch (_running?.now) {
    (final String behavior, final String path) => behavior == widget.behavior && widget.paths.contains(path),
    null => false,
  };

  @override
  void didChangeDependencies() {
    final RunningStep running = RunningStep.of(EditorScope.of(context));
    if (identical(running, _running)) return;
    _running?.removeListener(_look);
    _running = running..addListener(_look);
    _here = _is;
  }

  @override
  void didUpdateWidget(RunningMark oldWidget) => _here = _is;

  @override
  void dispose() => _running?.removeListener(_look);

  void _look() {
    if (mounted && _is != _here) setState(() => _here = _is);
  }

  static const BoxStyle _box = BoxStyle(display: BoxDisplay.inlineFlex, shrink: 0);

  @override
  Widget build(BuildContext context) => !_here
      ? const StyledBox()
      : StyledBox(
          title: 'Running',
          semantics: const BoxSemantics(role: BoxRole.img, label: 'Running'),
          styles: <BoxStyle>[
            _box,
            BoxStyle(color: WorkColors.of(context).link),
          ],
          children: <Widget>[ArcaneIcon.play(size: IconSize.xs)],
        );
}

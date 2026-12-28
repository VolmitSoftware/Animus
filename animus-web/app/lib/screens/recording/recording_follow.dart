import 'package:arcane_ui/arcane_ui.dart';

import 'recording_work.dart';

/// Builds again while the playback moves: with every frame, or only when what
/// [read] answers is new.
class RecordingFollow extends StatefulWidget {
  const RecordingFollow(this.work, {required this.builder, this.read, super.key});

  final RecordingWork work;
  final Object Function()? read;
  final Widget Function(BuildContext context) builder;

  @override
  State<RecordingFollow> createState() => _RecordingFollowState();
}

class _RecordingFollowState extends State<RecordingFollow> {
  Object? _seen;

  @override
  void initState() {
    widget.work.follow(_look);
    _seen = widget.read?.call();
  }

  @override
  void didUpdateWidget(RecordingFollow oldWidget) {
    if (identical(oldWidget.work, widget.work)) return;
    oldWidget.work.leave(_look);
    widget.work.follow(_look);
  }

  void _look() {
    if (!mounted) return;
    final Object? now = widget.read?.call();
    if (widget.read != null && now == _seen) return;
    setState(() => _seen = now);
  }

  @override
  void dispose() => widget.work.leave(_look);

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

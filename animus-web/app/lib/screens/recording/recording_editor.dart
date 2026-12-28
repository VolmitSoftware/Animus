import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/page/setting_index.dart';
import 'make_route.dart';
import 'recording_bar.dart';
import 'recording_events.dart';
import 'recording_follow.dart';
import 'recording_form.dart';
import 'recording_map.dart';
import 'recording_stage.dart';
import 'recording_work.dart';

/// A movement that was recorded in the game.
final class RecordingEditor extends FileEditor {
  const RecordingEditor();

  @override
  List<FileTab> tabs(FileContext file) => const <FileTab>[
        FileTab('recording', 'Recording', fills: true),
      ];

  @override
  List<DockTab> dock(FileContext file) => const <DockTab>[
        DockTab('events', 'Events'),
      ];

  @override
  List<SettingEntry> get settings => recordingSettings;

  @override
  List<Widget> headerTools(FileContext file) => <Widget>[MakeRoute(file)];

  @override
  Widget body(FileContext file, String tab) => RecordingBody(file, key: ValueKey<Object>(file.key));

  @override
  Widget dockBody(FileContext file, String dockTab) => RecordingEvents(file, key: ValueKey<Object>(file.key));
}

/// The way from above, the playback and what is known about it.
class RecordingBody extends StatefulWidget {
  const RecordingBody(this.file, {super.key});

  final FileContext file;

  @override
  State<RecordingBody> createState() => _RecordingBodyState();
}

class _RecordingBodyState extends State<RecordingBody> {
  RecordingWork? _work;

  static const BoxStyle _fill = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minWidth: Length.zero, minHeight: Length.zero);

  @override
  void dispose() => _work?.close();

  static Widget _views(RecordingWork work) => WorkChoice<bool>(
        id: 'recording-view',
        label: 'View',
        options: const <WorkOption<bool>>[WorkOption<bool>(false, '3D'), WorkOption<bool>(true, 'Map')],
        value: work.flat,
        onChanged: (bool flat) => work.flat = flat,
      );

  @override
  Widget build(BuildContext context) {
    final FileContext file = widget.file;
    final RecordingWork work = _work = RecordingWork.of(file);
    if (work.recording == null) return const WorkEmpty(title: 'Nothing to draw');
    return WorkSplit(
      label: 'Map',
      rows: true,
      size: 420,
      min: 220,
      max: 900,
      // The arrows also work from the buttons under the picture.
      first: StyledBox(onKey: work.walk, styles: const <BoxStyle>[_fill], children: <Widget>[
        if (work.ticks.isEmpty)
          RecordingMap(work)
        else
          RecordingFollow(
            work,
            read: () => work.flat,
            builder: (BuildContext context) => work.flat ? StyledBox(styles: const <BoxStyle>[_fill], children: <Widget>[WorkBar.header(label: 'View', start: <Widget>[_views(work)]), RecordingMap(work)]) : RecordingStage(file, work, views: _views(work)),
          ),
        PlayBar(work, low: file.phone),
        if (work.ticks.length > 1) TrimBar(work),
      ]),
      second: WorkScroll(id: 'recording-form', maxWidth: 760, child: RecordingForm(file)),
    );
  }
}

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/recording/recording_facts.dart';
import '../../logic/recording/recording_model.dart';
import '../../parts/form/setting_row.dart';
import 'recording_follow.dart';
import 'recording_work.dart';

/// What happens in a recording and when. A press goes there.
class RecordingEvents extends StatefulWidget {
  const RecordingEvents(this.file, {super.key});

  final FileContext file;

  @override
  State<RecordingEvents> createState() => _RecordingEventsState();
}

class _RecordingEventsState extends State<RecordingEvents> {
  final WorkListPlace _place = WorkListPlace();
  int _asked = 0;

  FileContext get _file => widget.file;

  static const BoxStyle _time = BoxStyle(width: Length.px(52), shrink: 0, fontSize: Length.px(12), tabularFigures: true, whiteSpace: WhiteSpace.nowrap);

  /// The event that a problem or a search asks for.
  void _follow(Editor editor) {
    final String? wanted = _file.wanted;
    if (wanted == null || editor.reveal.asked == _asked) return;
    final RegExpMatch? match = RegExp(r'^\$\.events\[(\d+)\]').firstMatch(wanted);
    if (match == null) return;
    _asked = editor.reveal.asked;
    _place.show(_idOf(int.parse(match[1]!)));
  }

  String _idOf(int index) => fieldIdOf(_file, '\$.events[$index]');

  @override
  Widget build(BuildContext context) {
    final RecordingWork work = RecordingWork.of(_file);
    final Recording? recording = work.recording;
    if (recording == null) return const WorkEmpty(title: 'No events');
    final List<Object?> raw = asList(asMap(_file.at(r'$'))['events']);
    // Events that cannot be read have no row, so the places in the file differ.
    final Map<Object?, int> places = Map<Object?, int>.identity()..addAll(<Object?, int>{for (int at = 0; at < raw.length; at++) raw[at]: at});
    final List<int> at = <int>[for (final (int index, RecordingEvent event) in recording.events.indexed) places[event.json] ?? index];
    final Map<int, List<String>> problems = eventProblems(_file.report.problems);
    return Watch<(String?,)>(
      read: (Editor editor) => (_file.wanted,),
      also: Object(),
      builder: (BuildContext context, Editor editor, (String?,) now) {
        _follow(editor);
        return RecordingFollow(
          work,
          read: () => recording.events.where((RecordingEvent each) => each.tick <= work.tick).length,
          builder: (BuildContext context) {
            final WorkColors c = WorkColors.of(context);
            WorkRow row(String id, double tick, String words, {String? note}) => WorkRow(
                  id: id,
                  name: words,
                  leading: StyledBox.text(clockText(tick), styles: <BoxStyle>[_time, BoxStyle(color: tick <= work.tick ? c.ink : c.muted)]),
                  note: note,
                  tone: note == null ? WorkTone.neutral : WorkTone.problem,
                  onTap: () => work.seek(tick),
                );
            return WorkLongList(
              label: 'Events',
              place: _place,
              ids: <String>['event-start', for (final int index in at) _idOf(index)],
              row: (int index) => index == 0
                  ? row('event-start', 0, 'Starts')
                  : row(_idOf(at[index - 1]), recording.events[index - 1].tick.toDouble(), eventText(recording.events[index - 1]), note: problems[at[index - 1]]?.join(' ')),
            );
          },
        );
      },
    );
  }
}

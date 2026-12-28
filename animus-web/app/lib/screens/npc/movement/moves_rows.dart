import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';

import '../../../frame/editor_scope.dart';
import '../../../frame/editor_view.dart' show NewFile;
import '../../../frame/file/file_editor.dart';
import '../../../logic/change_sets.dart' show DraftState;
import '../../../logic/gui/gui_json.dart';
import '../../../logic/npc/route_copy.dart';
import '../../../logic/npc/route_model.dart';
import '../../../logic/npc/route_usage.dart' show routeUserPlace;
import '../../../logic/offline/new_documents.dart' show validDocumentId;
import '../../../logic/recording/recording_facts.dart' show playbackLabels;
import '../../../logic/page/setting_index.dart' show SettingEntry;
import '../../../model/animus_document.dart';
import '../../../model/document_kind.dart';
import '../../../parts/file_icon.dart';
import '../../../parts/form/choice_field.dart';
import '../../../parts/form/module_rows.dart' show modulePath;
import '../../../parts/form/setting_row.dart';
import '../../../parts/pick/file_picker.dart' show FileRow, missingFile;
import '../../../parts/pick/pick_field.dart';
import '../../../state/editor_store.dart';
import '../../../state/library.dart';
import '../../route/route_map.dart';
import '../../route/route_work.dart' show recordingLengths;
import '../npc_values.dart';

final String _path = modulePath(navigationModule);

/// What the value of the route picker is for the NPC's own points.
const String _own = '+own';

enum _Moves { still, route, recording }

/// [module] moved to [source]: what belongs to another source goes, the
/// switch and what the editor does not know stay.
JsonMap movedTo(JsonMap module, NavigationSource source, {(double, double, double)? origin, String id = ''}) {
  final JsonMap next = <String, Object?>{
    for (final MapEntry<String, Object?> each in module.entries)
      if (!routeFields.contains(each.key) && each.key != 'route' && each.key != 'recording' && each.key != 'playback') each.key: each.value,
  };
  next['enabled'] ??= true;
  switch (source) {
    case NavigationSource.points:
      next['points'] = <Object?>[if (origin != null) <String, Object?>{'x': origin.$1.floor(), 'y': origin.$2.floor(), 'z': origin.$3.floor()}];
    case NavigationSource.route:
      next['route'] = id;
    case NavigationSource.recording:
      return setNavigationRecording(next, id);
  }
  return next;
}

/// Changes where the NPC gets its way from. Points that took work to place
/// come back with the toast.
void _move(FileContext form, JsonMap? next, String step) {
  final FileContext file = form.latest;
  final JsonMap before = asMap(file.at(_path));
  file.edit(_path, next, step: step);
  final String who = file.editor.actions.nameOf(file.kind, file.id);
  if (before.isEmpty) return;
  if (asList(before['points']).length > 1) {
    file.editor.toasts.undoable('Took the points off $who');
  } else if (next == null) {
    file.editor.toasts.undoable('Took the ${before.containsKey('recording') ? 'recording' : 'route'} off $who');
  }
}

(double, double, double)? _originOf(FileContext file) => file.kind == DocumentKind.npc ? routeUserPlace(file.latest.document.json).origin : null;

/// Stands still, a route or a recording.
class MovesRow extends StatelessWidget implements SettingPlace {
  const MovesRow(this.file, this.values, {super.key});

  final FileContext file;
  final NpcValues values;

  @override
  Iterable<String> get places => <String>[_path];

  static _Moves _of(Object? module) => module == null
      ? _Moves.still
      : navigationSource(asMap(module)) == NavigationSource.recording
          ? _Moves.recording
          : _Moves.route;

  @override
  Widget build(BuildContext context) {
    final Object? stored = file.at(_path), inherited = values.moduleInherited(navigationModule);
    final String? from = values.moduleFrom(navigationModule);
    return SettingRow(
      file,
      _path,
      own: true,
      from: from,
      onSetHere: () => file.edit(_path, deepCopy(inherited), step: 'set movement here'),
      control: (String id) => ChoiceField<_Moves>(
        id: id,
        label: 'Moves',
        value: _of(stored ?? inherited),
        disabled: from != null,
        options: const <Pick<_Moves>>[Pick<_Moves>(_Moves.still, 'Stands still'), Pick<_Moves>(_Moves.route, 'Route'), Pick<_Moves>(_Moves.recording, 'Recording')],
        onChanged: (_Moves next) => _pick(next),
      ),
    );
  }

  void _pick(_Moves next) {
    final JsonMap module = asMap(file.latest.at(_path));
    switch (next) {
      case _Moves.still:
        _move(file, null, 'stand still');
      case _Moves.route:
        _move(file, movedTo(module, NavigationSource.points, origin: _originOf(file)), 'walk a route');
      case _Moves.recording:
        _move(file, movedTo(module, NavigationSource.recording, id: recordingLengths(file.editor).keys.firstOrNull ?? ''), 'play a recording');
    }
  }
}

/// The rows that belong to [source].
List<Widget> sourceRows(FileContext file, NavigationSource? source) => switch (source) {
      null => const <Widget>[],
      NavigationSource.recording => <Widget>[
          RecordingRow(file),
          ChoiceRow<String>(
            file,
            '$_path.playback',
            standard: '',
            options: <Pick<String>>[const Pick<String>.unset('', "Recording's"), for (final String each in navigationPlaybacks) Pick<String>(each, playbackLabels[each] ?? each)],
            beside: !file.phone,
          ),
        ],
      final NavigationSource source => <Widget>[RouteRow(file, source)],
    };

/// Its own points or a route of the workspace.
class RouteRow extends StatelessWidget implements SettingPlace {
  const RouteRow(this.file, this.source, {super.key});

  final FileContext file;
  final NavigationSource source;

  String get _at => '$_path.route';

  @override
  Iterable<String> get places => <String>[_at];

  void _use(String id) {
    final JsonMap module = asMap(file.latest.at(_path));
    if (id == _own) {
      if (navigationSource(module) != NavigationSource.points) _move(file, movedTo(module, NavigationSource.points, origin: _originOf(file)), 'walk its own points');
    } else if (navigationSource(module) == NavigationSource.route) {
      file.latest.edit(_at, id, step: 'change route');
    } else {
      _move(file, movedTo(module, NavigationSource.route, id: id), 'walk a saved route');
    }
  }

  void _copy(AnimusDocument route) {
    final FileContext now = file.latest;
    final RouteCopy copy = copyRouteFor(now.document, route, now.store.workspace?.documents ?? const <AnimusDocument>[]);
    unawaited(now.store.commit(documents: copy.changes, label: 'copy route ${route.id} to ${copy.id}'));
  }

  @override
  Widget build(BuildContext context) {
    final Editor editor = file.editor;
    final String? id = source == NavigationSource.points ? null : asString(file.at(_at)) ?? '';
    final AnimusDocument? route = id == null ? null : editor.store.document(DocumentKind.route, id);
    final LibraryEntry? entry = id == null ? null : editor.store.libraryEntry(DocumentKind.route, id);
    final String copyLabel = file.kind == DocumentKind.group ? 'Copy for this trait group' : 'Copy for this NPC';
    return SettingRow(
      file,
      _at,
      warning: missingFile(editor, const <DocumentKind>[DocumentKind.route], id),
      tools: <Widget>[
        if (entry != null) IconButton(icon: ArcaneIcon.arrowUpRight(size: IconSize.sm), tooltip: 'Open ${entry.name}', size: ButtonSize.iconSm, onPressed: () => file.open(DocumentKind.route, entry.id)),
        if (route != null)
          // The words would leave the name of the route no room.
          file.phone
              ? IconButton(icon: ArcaneIcon.copy(size: IconSize.sm), tooltip: copyLabel, size: ButtonSize.iconSm, onPressed: () => _copy(route))
              : Button.outline(label: copyLabel, size: ButtonSize.sm, onPressed: () => _copy(route)),
      ],
      control: (String control) => PickField<String>(
        id: control,
        label: 'Route',
        value: id ?? _own,
        shown: id == null ? 'Its own points' : (id.isEmpty ? null : editor.actions.nameOf(DocumentKind.route, id)),
        placeholder: 'Choose',
        leading: id == null || id.isEmpty ? null : const FileIcon(DocumentKind.route),
        picks: () => <Pick<String>>[
          const Pick<String>(_own, 'Its own points'),
          for (final LibraryEntry each in editor.store.library(DocumentKind.route))
            if (each.draft != DraftState.deleted) Pick<String>(each.id, each.name, leading: const FileIcon(DocumentKind.route), detail: file.advanced ? each.id : null, words: <String>[each.id]),
        ],
        typed: file.advanced ? (String text) => validDocumentId(DocumentKind.route, text) ? text : null : null,
        onPicked: _use,
        acts: (String query) => <PickAct>[
          PickAct(
            query.isEmpty ? 'New route' : 'New route "$query"',
            ArcaneIcon.plus,
            () => editor.actions.newFile(NewFile(kind: DocumentKind.route, name: query.isEmpty ? null : query, onCreated: (DocumentKind _, String made) => _use(made))),
          ),
        ],
      ),
    );
  }
}

/// The recording that it plays.
class RecordingRow extends StatelessWidget implements SettingPlace {
  const RecordingRow(this.file, {super.key});

  final FileContext file;

  @override
  Iterable<String> get places => <String>['$_path.recording'];

  @override
  Widget build(BuildContext context) {
    final Map<String, int?> all = recordingLengths(file.editor);
    final String id = asString(file.at('$_path.recording')) ?? '';
    final int? ticks = all[id];
    return FileRow(
      file,
      '$_path.recording',
      kind: DocumentKind.recording,
      required: true,
      placeholder: all.isEmpty ? 'No recordings yet' : 'Choose',
      note: ticks == null ? null : '${(ticks / 20).toStringAsFixed(1)} s',
    );
  }
}

/// The route of another file, to look at.
class SavedRoute extends StatelessWidget {
  const SavedRoute(this.file, {super.key});

  final FileContext file;

  static const BoxStyle _map = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, height: Length.px(260), shrink: 0);

  @override
  Widget build(BuildContext context) {
    final String id = asString(file.at('$_path.route')) ?? '';
    return Watch<(AnimusDocument?,)>(
      read: (Editor editor) => (editor.store.shown(DocumentKind.route, id),),
      also: (file.key, id, file.phone, file.part(r'$.position')),
      builder: (BuildContext context, Editor editor, (AnimusDocument?,) now) => switch (now.$1) {
        null => const StyledBox(),
        final AnimusDocument route => StyledBox(styles: const <BoxStyle>[
              _map
            ], children: <Widget>[
              RouteMap(
                FileContext(editor: editor, document: route, report: editor.reports.of(route), settings: const <SettingEntry>[], advanced: file.advanced, phone: file.phone),
                readOnly: true,
                user: file,
                key: ValueKey<String>(id),
              ),
            ]),
      },
    );
  }
}

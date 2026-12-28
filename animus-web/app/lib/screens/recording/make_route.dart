import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/offline/new_documents.dart';
import '../../logic/recording/recording_model.dart';
import '../../logic/recording/recording_route.dart';
import '../../model/document_kind.dart';
import '../../state/editor_store.dart';

/// Makes a route along the recorded way, which NPCs walk by themselves.
class MakeRoute extends StatefulWidget {
  const MakeRoute(this.file, {super.key});

  final FileContext file;

  @override
  State<MakeRoute> createState() => _MakeRouteState();
}

class _MakeRouteState extends State<MakeRoute> {
  bool _open = false, _busy = false;
  String _id = '';
  String? _fault;

  void _ask() => setState(() {
        _open = true;
        _busy = false;
        _id = widget.file.id;
        _fault = null;
      });

  void _close() => setState(() => _open = false);

  Future<void> _make(Editor editor) async {
    final String id = _id.trim();
    final Recording? recording = Recording.parse(widget.file.document.json);
    final JsonMap? route = recording == null ? null : recordingRoute(recording);
    final String? fault = editor.actions.idProblem(DocumentKind.route, id) ?? (route == null ? 'The recording needs two frames to make a route.' : null);
    if (fault != null) return setState(() => _fault = fault);
    setState(() => _busy = true);
    await editor.store.commit(documents: <DocumentChange>[DocumentChange(DocumentKind.route, id, prettyJson(route), path: newDocumentPath(DocumentKind.route, id))], label: 'make a route of ${editor.actions.nameOf(DocumentKind.recording, widget.file.id)}');
    if (!mounted) return;
    _close();
    editor.actions.created(DocumentKind.route, id);
  }

  @override
  Widget build(BuildContext context) {
    final Editor editor = EditorScope.of(context);
    return StyledBox(children: <Widget>[
      if (widget.file.phone)
        IconButton(icon: ArcaneIcon.route(size: IconSize.sm), tooltip: 'Make route', size: ButtonSize.iconSm, onPressed: _ask)
      else
        Button.outline(label: 'Make route', icon: ArcaneIcon.route(size: IconSize.sm), size: ButtonSize.sm, onPressed: _ask),
      if (_open)
        ArcaneDialog(
          id: 'make-route',
          isOpen: true,
          title: 'Make route',
          maxWidth: 420,
          onClose: _close,
          actions: <Widget>[
            Button.outline(label: 'Cancel', size: ButtonSize.sm, onPressed: _close),
            Button(label: 'Make route', loadingLabel: 'Making the route', size: ButtonSize.sm, loading: _busy, onPressed: () => _make(editor)),
          ],
          child: WorkProperties(children: <Widget>[
            WorkProperty(
              label: 'Name',
              controlId: 'make-route-name',
              problem: _fault,
              control: WorkText(
                id: 'make-route-name',
                value: _id,
                code: true,
                autofocus: true,
                onChanged: (String next) => setState(() {
                  _id = next;
                  _fault = null;
                }),
                onSubmitted: (String _) => _make(editor),
              ),
            ),
          ]),
        ),
    ]);
  }
}

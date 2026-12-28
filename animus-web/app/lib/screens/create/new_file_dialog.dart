import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/editor_view.dart' show NewFile;
import '../../logic/offline/new_documents.dart';
import '../../logic/page/editor_mode.dart';
import '../../logic/page/new_file_kinds.dart';
import '../../logic/words.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/face.dart';
import '../../parts/file_icon.dart';
import '../../state/editor_store.dart' show StoreLibrary;
import '../../state/live_session.dart';
import '../pair/pair_link.dart' show CommandLine;
import '../server/fact_row.dart';
import '../skin/skin_chooser.dart';
import 'new_file_draft.dart';
import 'new_file_fields.dart';

/// Makes a file. The frame shows it for `EditorActions.newFile` and for the
/// address of a new file, and opens what [onCreated] hands over.
class NewFileDialog extends StatefulWidget {
  const NewFileDialog({this.kind, this.conversation = false, this.folder, this.name, this.copyOf, required this.onCreated, required this.onClose, super.key});

  /// Null lets the person pick one.
  final DocumentKind? kind;
  final bool conversation;
  final String? folder, name;

  /// The file that is duplicated.
  final AnimusDocument? copyOf;

  /// The file is in the store now.
  final void Function(DocumentKind kind, String id) onCreated;
  final void Function() onClose;

  @override
  State<NewFileDialog> createState() => _NewFileDialogState();
}

/// A kind the dialog makes, or the conversation, which is a behavior.
typedef _Kind = ({DocumentKind kind, bool conversation});

class _NewFileDialogState extends State<NewFileDialog> {
  /// What was filled in before another file had to be made first, and the
  /// dialog that a new file leads back to.
  static final Expando<NewFileDraft> _kept = Expando<NewFileDraft>('new file draft');
  static final Expando<NewFile> _back = Expando<NewFile>('new file back');

  static const BoxStyle _body = BoxStyle(display: BoxDisplay.flex, columnGap: Length.px(12), align: BoxAlign.start, minWidth: Length.zero);
  static const BoxStyle _fields = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, basis: Length.zero, minWidth: Length.zero);
  static const BoxStyle _figure = BoxStyle(shrink: 0, corners: BoxCorners.all(Length.px(6)), padding: Insets.all(Length.px(8)), margin: Insets.only(top: Length.px(4)));
  static const BoxStyle _space = BoxStyle(grow: 1);

  final CaretControl _name = CaretControl();
  late final Editor _editor;
  bool _ready = false, _busy = false;

  /// The dialog in the frame that this one stands for, if a button opened it.
  NewFile? _start;
  NewFileDraft? _draft;
  _Kind? _kind;
  NotMade? _fault;

  @override
  void didChangeDependencies() {
    if (_ready) return;
    _ready = true;
    _editor = EditorScope.of(context);
    _start = _editor.view.newFile;
    if (_start != null && _kept[_start!] != null) {
      _draft = _kept[_start!];
      _kind = (kind: _draft!.kind, conversation: _draft!.conversation);
      return;
    }
    if (widget.copyOf?.kind ?? widget.kind case final DocumentKind kind) _pick((kind: kind, conversation: widget.conversation));
  }

  void _pick(_Kind kind) {
    _kind = kind;
    _fault = null;
    final NewFileDraft draft = _draft = NewFileDraft(_editor, kind.kind, conversation: kind.conversation, folder: widget.folder, name: widget.name, copyOf: widget.copyOf);
    if (kind.kind == DocumentKind.route && draft.copyOf == null) unawaited(_standAtPlayer(draft));
    // A copy starts with its name chosen, so that typing gives it another.
    if (draft.copyOf != null) _editor.window.afterBuild(() => _name.select(0, caret: draft.name.length));
  }

  /// A route starts where the paired player stands, unless somebody was
  /// quicker with a place.
  Future<void> _standAtPlayer(NewFileDraft draft) async {
    final LiveSession? session = _editor.session;
    final NpcSpot? spot = session == null || !session.online ? null : await session.adminSpot();
    if (!mounted || spot == null || draft.startSet) return;
    setState(() => draft.start = <double?>[spot.x.floorToDouble(), spot.y.floorToDouble(), spot.z.floorToDouble()]);
  }

  void _write(void Function() edit) => setState(() {
        edit();
        _fault = null;
      });

  Future<void> _create() async {
    final NewFileDraft draft = _draft!;
    if (_busy) return;
    if (draft.exists) return widget.onCreated(draft.kind, draft.only!);
    setState(() {
      _busy = true;
      _fault = null;
    });
    try {
      final String id = await draft.make();
      if (mounted) widget.onCreated(draft.kind, id);
    } on NotMade catch (refused) {
      if (mounted) setState(() => _fault = refused);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Closes, or goes back to the file that this one was made for.
  void _close() {
    final NewFile? start = _start, back = start == null ? null : _back[start];
    back == null ? widget.onClose() : _editor.actions.newFile(back);
  }

  /// Makes a file of [kind] that this one needs, then comes back to what was
  /// filled in.
  void _first(DocumentKind kind, void Function(String id) take) {
    final NewFileDraft draft = _draft!;
    final NewFile back = NewFile(kind: draft.kind, conversation: draft.conversation, onCreated: _start?.onCreated);
    _kept[back] = draft;
    if (_start != null) _back[back] = _back[_start!];
    final NewFile first = NewFile(
      kind: kind,
      folder: draft.kind == DocumentKind.behavior ? draft.folder : null,
      onCreated: (DocumentKind _, String id) {
        take(id);
        _editor.actions.newFile(back);
      },
    );
    _back[first] = back;
    _editor.actions.newFile(first);
  }

  Future<void> _importModel() async {
    final Object? before = _editor.file;
    await _editor.actions.importModel();
    if (mounted && _editor.file != before) widget.onClose();
  }

  @override
  Widget build(BuildContext context) => Watch<(bool, int, Object, bool)>(
        read: (Editor editor) => (editor.advanced, editor.store.libraryRevision, editor.names.sources, editor.phone),
        // A State draws again for each of its own changes.
        also: Object(),
        builder: (BuildContext context, Editor editor, (bool, int, Object, bool) now) => switch (_kind) {
          null => _kinds(editor),
          final _Kind kind => _form(editor, kind, phone: now.$4),
        },
      );

  Widget _dialog(String title, Widget child, List<Widget> actions) => ArcaneDialog(
        id: 'new-file',
        isOpen: true,
        title: title,
        maxWidth: 560,
        fillsPhone: true,
        onClose: _close,
        actions: actions,
        child: child,
      );

  Widget _kinds(Editor editor) {
    final List<_Kind> kinds = <_Kind>[
      for (final DocumentKind each in newPageKinds(editor.advanced ? EditorMode.advanced : EditorMode.simple)) ...<_Kind>[
        (kind: each, conversation: false),
        if (each == DocumentKind.npc) (kind: DocumentKind.behavior, conversation: true),
      ],
      (kind: DocumentKind.recording, conversation: false),
    ];
    return _dialog(
      'New file',
      WorkList(label: 'Kinds', children: <Widget>[
        for (final _Kind each in kinds)
          WorkRow(
            id: 'new-kind-${each.conversation ? 'conversation' : each.kind.wireName}',
            name: capital(newFileNoun(each.kind, conversation: each.conversation)),
            leading: RowPicture(FileIcon(each.kind, conversation: each.conversation)),
            onTap: () => setState(() => _pick(each)),
          ),
      ]),
      <Widget>[Button.outline(label: 'Cancel', size: ButtonSize.sm, onPressed: _close)],
    );
  }

  Widget _form(Editor editor, _Kind kind, {required bool phone}) {
    final NewFileDraft draft = _draft!;
    final bool copies = draft.copyOf != null;
    final String noun = newFileNoun(kind.kind, conversation: kind.conversation);
    final List<Widget> way = <Widget>[
      if (widget.kind == null && !copies && _start?.kind == null) ...<Widget>[
        Button.ghost(label: 'All kinds', icon: ArcaneIcon.chevronLeft(size: IconSize.sm), size: ButtonSize.sm, disabled: _busy, onPressed: () => setState(() => _kind = null)),
        const StyledBox(styles: <BoxStyle>[_space]),
      ],
    ];
    if (kind.kind == DocumentKind.skin && !copies) {
      return SkinDialog(id: 'new-file', title: 'New skin', lead: way.take(1).toList(), saved: false, act: 'Add', onClose: _close, onPicked: (String id) => widget.onCreated(DocumentKind.skin, id));
    }
    if (kind.kind == DocumentKind.recording) return _dialog('Record in game', _record(draft), <Widget>[...way, Button.outline(label: 'Close', size: ButtonSize.sm, onPressed: _close)]);
    final NewFileFields fields = NewFileFields(editor, draft, fault: _fault, onChanged: _write, onSubmitted: () => unawaited(_create()), onFirst: _first, name: _name);
    final List<Widget> rows = fields.rows();
    final bool shows = draft.exists;
    return _dialog(
      copies ? 'Duplicate ${editor.actions.nameOf(kind.kind, draft.copyOf!.id)}' : 'New $noun',
      StyledBox(styles: const <BoxStyle>[
        _body
      ], children: <Widget>[
        StyledBox(styles: const <BoxStyle>[
          _fields
        ], children: <Widget>[
          if (shows) Fact('The $noun exists already') else if (rows.isNotEmpty) WorkProperties(children: rows),
          if (_fault case final NotMade fault when fault.field == 'id' && draft.only != null) StyledBox(semantics: const BoxSemantics(role: BoxRole.alert), children: <Widget>[Fact(fault.words, tone: WorkTone.problem)]),
        ]),
        if (kind.kind == DocumentKind.npc && !copies && !phone)
          StyledBox(styles: <BoxStyle>[_figure, BoxStyle(background: WorkColors.of(context).inset)], children: <Widget>[Face(body: draft.body, uuid: draft.uuid, size: 96)]),
      ]),
      <Widget>[
        ...way,
        if (kind.kind == DocumentKind.rig && !copies && _start?.onCreated == null) ...<Widget>[
          Button.ghost(label: 'Import .bbmodel', icon: ArcaneIcon.fileInput(size: IconSize.sm), size: ButtonSize.sm, disabled: _busy, onPressed: () => unawaited(_importModel())),
          if (way.isEmpty) const StyledBox(styles: <BoxStyle>[_space]),
        ],
        Button.outline(label: 'Cancel', size: ButtonSize.sm, onPressed: _close),
        Button.primary(id: 'new-create', label: shows ? 'Open' : (copies ? 'Duplicate' : 'Create $noun'), loadingLabel: 'Creating', loading: _busy, size: ButtonSize.sm, onPressed: () => unawaited(_create())),
      ],
    );
  }

  Widget _record(NewFileDraft draft) => WorkProperties(children: <Widget>[
        WorkProperty(label: 'Name', controlId: 'new-name', control: WorkText(id: 'new-name', value: draft.name, autofocus: true, onChanged: (String next) => setState(() => draft.name = next))),
        WorkProperty(label: 'Command', tip: 'Run it where the recording starts, then walk.', wide: true, control: CommandLine('/animus record start ${slug(draft.name, fallback: 'my-recording')}')),
      ]);
}

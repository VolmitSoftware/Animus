import 'dart:async';
import 'dart:math' as math;

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart';
import '../../frame/editor_scope.dart';
import '../../frame/library/file_list.dart' show plainRows;
import '../../host/picked_file.dart';
import '../../logic/change_sets.dart' show DraftState;
import '../../logic/npc/placeholder_skins.dart';
import '../../logic/npc/skin_edits.dart';
import '../../logic/npc/skin_finds.dart';
import '../../mc/npc/npc_skin_failure.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/face.dart';
import '../../parts/form/json_field.dart' show FaultLine;
import '../../parts/form/value_rows.dart' show MutedLine;
import '../../parts/row_fact.dart';
import '../../services/skin_images.dart' show LoadedSkin;
import '../../state/editor_store.dart';
import '../../state/library.dart';
import '../../state/skin_signing.dart';
import '../preview/skin_preview.dart';
import 'skin_work.dart';

/// Where a skin comes from: the workspace, the editor's own ones, a player,
/// MineSkin or a picture. The figure beside the list wears the row that has
/// the focus, and only [act] or Enter takes it.
class SkinDialog extends StatefulWidget {
  const SkinDialog({
    required this.onPicked,
    required this.onClose,
    this.title = 'Choose a skin',
    this.lead = const <Widget>[],
    this.worn,
    this.saved = true,
    this.slim = false,
    this.id,
    this.wearer,
    this.without = const <String>{},
    this.act = 'Wear',
    super.key,
  });

  /// Gets the id of a skin that the workspace has by then. The caller closes
  /// the dialog.
  final ValueChanged<String> onPicked;
  final VoidCallback onClose;
  final String title;

  /// Buttons before the others, for a dialog that follows another one.
  final List<Widget> lead;

  /// The skin that is worn now.
  final String? worn;

  /// Lists the skins of the workspace.
  final bool saved;

  /// The arms that a skin made here starts with.
  final bool slim;

  final String? id;

  /// Who gets a skin that is made here, in the same step of Undo and also
  /// when the dialog is gone before the server has signed it.
  final SkinTarget? wearer;

  /// Skins that are not offered, such as those a group has already.
  final Set<String> without;

  /// What the button that takes the skin says.
  final String act;

  @override
  State<SkinDialog> createState() => _SkinDialogState();
}

/// A skin of the list, on the figure while it is tried.
sealed class _Offer {
  const _Offer(this.name, {required this.slim});

  final String name;
  final bool slim;

  /// What `SkinImages` keeps its picture under.
  String get picture;
}

final class _Saved extends _Offer {
  _Saved(this.entry, {required super.slim, this.note}) : super(entry.name);

  final LibraryEntry entry;
  final String? note;

  @override
  String get picture => entry.id;
}

final class _BuiltIn extends _Offer {
  _BuiltIn(this.skin) : super(skin.label, slim: skin.slim);

  final PlaceholderSkin skin;

  @override
  String get picture => skin.textureId;
}

/// A picture from this computer or an address.
final class _Picture extends _Offer {
  const _Picture(super.name, this.loaded, this.picture, {required super.slim, this.url});

  final LoadedSkin loaded;
  final String? url;

  @override
  final String picture;

  _Picture withArms({required bool slim}) => _Picture(name, loaded, picture, slim: slim, url: url);
}

final RegExp _hash = RegExp(r'^[a-f0-9]{64}$');
int _pictures = 0;

class _SkinDialogState extends State<SkinDialog> {
  bool? _own;

  /// The arms of the skins that are made here.
  late bool _slim = widget.slim;
  String _query = '', _player = '', _mineSkin = '', _address = '', _skinId = '';
  String? _tried, _fault;

  /// What runs now, or null.
  String? _busy;
  final List<_Picture> _loaded = <_Picture>[];
  final WorkListPlace _place = WorkListPlace();
  late Editor _editor;

  // The dialog fills a phone, and the list takes what the rest leaves of it.
  static const BoxWhen _phone = BoxWhen.atMost(ArcaneDialog.phoneWidth);
  static const BoxStyle _all = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(12), minWidth: Length.zero, on: <BoxOn>[
    BoxOn(_phone, BoxStyle(minHeight: Length.percent(100))),
  ]);
  static const BoxStyle _halves = BoxStyle(display: BoxDisplay.flex, columnGap: Length.px(16), minWidth: Length.zero, on: <BoxOn>[
    BoxOn(BoxWhen.atMost(WorkSize.narrow), BoxStyle(direction: FlexDirection.columnReverse, rowGap: Length.px(12))),
    BoxOn(_phone, BoxStyle(grow: 1)),
  ]);
  static const BoxStyle _left = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(8), grow: 1, basis: Length.zero, minWidth: Length.zero, on: <BoxOn>[
    BoxOn(BoxWhen.atMost(WorkSize.narrow), BoxStyle(basis: Length.auto)),
  ]);
  static const BoxStyle _figure = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, width: Length.px(220), shrink: 0, corners: BoxCorners.all(Length.px(6)), overflowX: BoxOverflow.hidden, overflowY: BoxOverflow.hidden, on: <BoxOn>[
    BoxOn(BoxWhen.atMost(WorkSize.narrow), BoxStyle(width: Length.auto, height: Length.px(160))),
  ]);
  static const BoxStyle _top = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, wrap: true, columnGap: Length.px(8), rowGap: Length.px(8));
  static const BoxStyle _kinds = BoxStyle(shrink: 0);
  static const BoxStyle _search = BoxStyle(grow: 1, basis: Length.px(140), minWidth: Length.zero);
  static const BoxStyle _list = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, height: Length.px(236), minHeight: Length.zero, on: <BoxOn>[
    BoxOn(_phone, BoxStyle(height: Length.px(132), grow: 1)),
  ]);
  static const BoxStyle _push = BoxStyle(grow: 1);
  static const BoxStyle _runs = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(6));

  @override
  void didChangeDependencies() => _editor = EditorScope.of(context);

  /// Whether the list shows the skins of the workspace.
  bool _showsSaved(bool any) => widget.saved && (_own ?? (any || widget.worn != null));

  List<_Saved> _savedOnes(Editor editor) {
    final Map<String, List<String>> wearers = skinWearersOf(editor.store.workspace?.documents ?? const <AnimusDocument>[]);
    return <_Saved>[
      for (final LibraryEntry each in editor.store.library(DocumentKind.skin))
        if (each.draft != DraftState.deleted && !widget.without.contains(each.id))
          _Saved(each, slim: _slimOf(editor, each.id), note: each.id == widget.worn ? 'Worn now' : _wornNote(each, wearers[each.id])),
    ];
  }

  /// A skin without a label goes by who wears it already.
  static String? _wornNote(LibraryEntry entry, List<String>? names) {
    final String? line = names == null ? null : wornByLine(names);
    return line == null || entry.name.startsWith('Worn by') ? null : line;
  }

  static bool _slimOf(Editor editor, String id) {
    final AnimusDocument? skin = editor.store.document(DocumentKind.skin, id);
    return skin != null && (skinInfoOf(skin)?.slim ?? false);
  }

  List<_Offer> _offers(Editor editor, {required bool saved}) {
    final String asked = _query.trim().toLowerCase();
    final List<_Offer> all = <_Offer>[
      ..._loaded,
      if (saved) ..._savedOnes(editor) else for (final PlaceholderLook look in placeholderLooks) _BuiltIn(placeholderSkinFor(look, slim: _slim)),
    ];
    if (asked.isEmpty) return all;
    return <_Offer>[
      for (final _Offer each in all)
        if ('${each.name} ${each is _Saved ? '${each.note ?? ''} ${each.entry.id}' : ''}'.toLowerCase().contains(asked)) each,
    ];
  }

  void _readBuiltIns() {
    for (final PlaceholderLook look in placeholderLooks) {
      final PlaceholderSkin skin = placeholderSkinFor(look, slim: _slim);
      if (_editor.skins.forKey(skin.textureId) != null) continue;
      unawaited(_editor.skins.builtIn(skin.textureId, skin).then<void>((LoadedSkin _) {}, onError: (Object _) {}));
    }
  }

  /// The skin on the figure: the one that was tried, else the worn one, else
  /// the first of the list.
  _Offer? _on(List<_Offer> offers) =>
      offers.where((_Offer each) => each.picture == _tried).firstOrNull ?? (_tried == null ? offers.where((_Offer each) => each.picture == widget.worn).firstOrNull : null) ?? offers.firstOrNull;

  void _try(_Offer offer) {
    if (_tried != offer.picture) setState(() => _tried = offer.picture);
  }

  void _arms(_Offer? on, bool slim) => setState(() {
        _slim = slim;
        for (int at = 0; at < _loaded.length; at++) {
          _loaded[at] = _loaded[at].withArms(slim: slim);
        }
        // A built-in skin has a picture of its own for each.
        if (on case _BuiltIn(:final PlaceholderSkin skin)) _tried = placeholderSkins.firstWhere((PlaceholderSkin each) => each.look == skin.look && each.slim == slim).textureId;
      });

  void _take(_Offer? offer) {
    if (offer == null || _busy != null) return;
    final SkinWork work = SkinWork(_editor);
    switch (offer) {
      case _Saved(:final LibraryEntry entry):
        widget.onPicked(entry.id);
      case _BuiltIn(:final PlaceholderSkin skin):
        unawaited(_run(offer.name, _signs, () async {
          final LoadedSkin picture = _editor.skins.forKey(skin.textureId) ?? await _editor.skins.builtIn(skin.textureId, skin);
          return work.make(picture, slim: skin.slim, label: skin.label, wearer: widget.wearer);
        }));
      case _Picture(:final LoadedSkin loaded, :final String? url):
        unawaited(_run(offer.name, _signs, () => work.make(loaded, slim: offer.slim, url: url, label: _labelOf(offer.name), wearer: widget.wearer)));
    }
  }

  static String _labelOf(String file) => file.replaceFirst(RegExp(r'\.png$', caseSensitive: false), '');

  String get _signs => _editor.session == null ? 'Storing the skin' : 'Signing, up to two minutes';

  void _find({String? player, String? mineSkin}) {
    if (_busy != null) return;
    final SkinWork work = SkinWork(_editor);
    unawaited(_run(player == null ? 'The MineSkin skin' : 'The skin of $player', player == null ? 'Reading the MineSkin skin' : 'Looking up $player', () => work.find(player: player, mineSkin: mineSkin, wearer: widget.wearer)));
  }

  /// Runs [make] and hands over what it made. It ends in the background when
  /// the chooser is gone, and a toast says so.
  Future<void> _run(String name, String words, Future<String> Function() make) async {
    final Editor editor = _editor;
    final SkinTarget? wearer = widget.wearer;
    setState(() {
      _busy = words;
      _fault = null;
    });
    String? fault;
    try {
      final String id = await make();
      if (mounted) {
        setState(() => _busy = null);
        widget.onPicked(id);
        return;
      }
      if (wearer == null) {
        editor.toasts.say('$name is in the workspace', act: 'Open', onAct: () => editor.actions.open(DocumentKind.skin, id));
      } else {
        editor.toasts.undoable('${editor.actions.nameOf(wearer.kind, wearer.id)} wears a new skin');
      }
    } on SkinLost {
      return;
    } on Object catch (failure) {
      fault = failure is FormatException || failure is StateError ? skinFailureText(failure) : signFailureText(failure);
    }
    if (fault == null) return;
    if (!mounted) {
      editor.toasts.say(fault, tone: WorkTone.problem);
      return;
    }
    setState(() {
      _busy = null;
      _fault = fault;
    });
  }

  Future<void> _load(String name, Future<LoadedSkin> Function(String key) read, {String? url}) async {
    final String key = 'picture:${_pictures++}';
    setState(() {
      _busy = 'Reading the picture';
      _fault = null;
    });
    String? fault;
    try {
      final LoadedSkin loaded = await read(key);
      _loaded.insert(0, _Picture(name, loaded, key, slim: _slim, url: url));
      _query = '';
      _tried = key;
    } on Object catch (failure) {
      fault = skinFailureText(failure);
    }
    if (!mounted) return;
    setState(() {
      _busy = null;
      _fault = fault;
    });
  }

  Future<void> _upload() async {
    final PageFile? file = (await _editor.computer.pick(accept: const <String>['.png', 'image/png'])).value?.firstOrNull;
    if (file == null || !mounted) return;
    await _load(file.name, (String key) async => _editor.skins.keep(key, await file.content(), file.name));
  }

  void _fetch() {
    final String address = _address.trim();
    if (_busy != null || address.isEmpty) return;
    final String name = Uri.tryParse(address)?.pathSegments.lastOrNull ?? address;
    unawaited(_load(name.isEmpty ? address : name, (String key) => _editor.skins.fetchUrl(key, address), url: address));
  }

  @override
  Widget build(BuildContext context) => Watch<(int, int, bool, Object?, bool)>(
        read: (Editor editor) => (
          editor.store.libraryRevisionOf(DocumentKind.skin),
          editor.store.libraryRevisionOf(DocumentKind.npc),
          editor.advanced,
          editor.session?.connection.capabilities,
          editor.session != null,
        ),
        // What the person does here changes the state and not the editor.
        also: Object(),
        builder: (BuildContext context, Editor editor, (int, int, bool, Object?, bool) now) => _dialog(editor, advanced: now.$3),
      );

  Widget _dialog(Editor editor, {required bool advanced}) {
    final bool any = widget.saved && editor.store.library(DocumentKind.skin).isNotEmpty;
    final bool saved = _showsSaved(any);
    if (!saved) _readBuiltIns();
    final List<_Offer> offers = _offers(editor, saved: saved);
    final _Offer? on = _on(offers);
    return ArcaneDialog(
      id: widget.id,
      isOpen: true,
      title: widget.title,
      maxWidth: 680,
      fillsPhone: true,
      animate: widget.lead.isEmpty ? null : false,
      onClose: widget.onClose,
      actions: <Widget>[
        ...widget.lead,
        Button.outline(label: 'Upload PNG', icon: ArcaneIcon.upload(size: IconSize.sm), size: ButtonSize.sm, disabled: _busy != null, onPressed: () => unawaited(_upload())),
        const StyledBox(styles: <BoxStyle>[_push]),
        Button.outline(label: _busy == null || _busy == 'Reading the picture' ? 'Cancel' : 'Continue in background', size: ButtonSize.sm, onPressed: widget.onClose),
        Button(label: widget.act, size: ButtonSize.sm, disabled: on == null || _busy != null, onPressed: () => _take(on)),
      ],
      child: _chooser(editor, offers, on, saved: saved, advanced: advanced),
    );
  }

  Widget _chooser(Editor editor, List<_Offer> offers, _Offer? on, {required bool saved, required bool advanced}) => StyledBox(styles: const <BoxStyle>[
      _all
    ], children: <Widget>[
      StyledBox(styles: const <BoxStyle>[
        _halves
      ], children: <Widget>[
        StyledBox(styles: const <BoxStyle>[
          _left
        ], children: <Widget>[
          StyledBox(styles: const <BoxStyle>[
            _top
          ], children: <Widget>[
            if (widget.saved)
              StyledBox(styles: const <BoxStyle>[
                _kinds
              ], children: <Widget>[
                WorkChoice<bool>(
                  label: 'Skins',
                  options: const <WorkOption<bool>>[WorkOption<bool>(true, 'Saved'), WorkOption<bool>(false, 'Built-in')],
                  value: saved,
                  onChanged: (bool next) => setState(() {
                    _own = next;
                    _tried = null;
                  }),
                ),
              ]),
            StyledBox(styles: const <BoxStyle>[
              _search
            ], children: <Widget>[
              WorkSearch(
                label: 'Search skins',
                value: _query,
                autofocus: true,
                matches: _query.trim().isEmpty ? null : offers.length,
                onChanged: (String text) => setState(() => _query = text),
                onSubmitted: () => _take(on),
                onKey: (KeyPress press) => _walk(press, offers, on),
              ),
            ]),
          ]),
          _rows(offers, on, saved: saved),
          _sources(editor, on, advanced: advanced),
        ]),
        StyledBox(semantics: BoxSemantics(role: BoxRole.group, label: on == null ? 'Preview' : 'Preview of ${on.name}'), styles: <BoxStyle>[
          _figure,
          BoxStyle(background: WorkColors.of(context).inset),
        ], children: <Widget>[
          if (on != null) SkinPreview(skinId: on.picture, slim: on.slim),
        ]),
      ]),
      if (_busy case final String words)
        StyledBox(semantics: const BoxSemantics(role: BoxRole.status), styles: const <BoxStyle>[_runs], children: <Widget>[MutedLine(words), WorkProgress(words)])
      else if (_fault case final String fault)
        StyledBox(semantics: const BoxSemantics(role: BoxRole.alert), children: <Widget>[FaultLine(fault)]),
    ]);

  /// The arrows of the search go through the list, and the figure follows.
  bool _walk(KeyPress press, List<_Offer> offers, _Offer? on) {
    final int by = switch (press.key) {
      BoxKey.arrowDown => 1,
      BoxKey.arrowUp => -1,
      _ => 0,
    };
    if (by == 0 || offers.isEmpty) return false;
    final int at = on == null ? -1 : offers.indexOf(on);
    final _Offer next = offers[math.max(0, math.min(offers.length - 1, at + by))];
    _try(next);
    _place.show(_rowId(next));
    if (offers.length <= plainRows) _editor.window.reveal(_rowId(next), nearest: true);
    return true;
  }

  static String _rowId(_Offer offer) => 'skin-row-${offer.picture}';

  Widget _rows(List<_Offer> offers, _Offer? on, {required bool saved}) {
    final String label = saved ? 'Saved skins' : 'Built-in skins';
    if (offers.isEmpty) {
      return StyledBox(styles: const <BoxStyle>[_list], children: <Widget>[WorkEmpty(title: _query.trim().isEmpty ? 'No saved skins yet' : 'No skin is called "${_query.trim()}"')]);
    }
    void focused(String? id) {
      final _Offer? to = offers.where((_Offer each) => _rowId(each) == id).firstOrNull;
      if (to != null) _try(to);
    }

    bool keyed(KeyPress press, String id) {
      if (press.key != BoxKey.enter) return false;
      _take(offers.where((_Offer each) => _rowId(each) == id).firstOrNull);
      return true;
    }

    return StyledBox(styles: const <BoxStyle>[
      _list
    ], children: <Widget>[
      if (offers.length > plainRows)
        WorkLongList(label: label, place: _place, ids: <String>[for (final _Offer each in offers) _rowId(each)], onFocused: focused, onKey: keyed, row: (int index) => _row(offers[index], on))
      else
        WorkScroll(child: WorkList(label: label, onFocused: focused, onKey: keyed, children: <Widget>[for (final _Offer each in offers) _row(each, on)])),
    ]);
  }

  WorkRow _row(_Offer offer, _Offer? on) => WorkRow(
        id: _rowId(offer),
        name: offer.name,
        leading: switch (offer) {
          _Saved(:final LibraryEntry entry) => FileFace(entry),
          _ => Face.skin(offer.picture),
        },
        active: offer.picture == on?.picture,
        marks: <Widget>[
          if (offer case _Saved(:final String note)) RowFact(note),
          if (offer is _Picture) const RowFact('Uploaded'),
        ],
        onTap: () => _try(offer),
      );

  Widget _sources(Editor editor, _Offer? on, {required bool advanced}) {
    final String? absence = skinFindAbsence(paired: editor.session != null, capabilities: editor.session?.connection.capabilities);
    final String player = _player.trim(), mineSkin = _mineSkin.trim(), skinId = _skinId.trim().toLowerCase();
    return WorkProperties(children: <Widget>[
      WorkProperty(
        label: 'Arms',
        control: WorkChoice<bool>(
          label: 'Arms',
          options: const <WorkOption<bool>>[WorkOption<bool>(false, 'Classic'), WorkOption<bool>(true, 'Slim')],
          value: on?.slim ?? _slim,
          // Those of a saved skin are a setting of the skin.
          disabled: on is _Saved || _busy != null,
          onChanged: (bool slim) => _arms(on, slim),
        ),
      ),
      _source(
        'Player name',
        id: 'skin-player',
        value: _player,
        placeholder: 'Notch',
        tip: absence ?? 'The skin of a Minecraft account, read by the server.',
        docs: Docs.npcSkins,
        disabled: absence != null,
        onChanged: (String text) => _player = text,
        act: widget.act,
        onAct: player.isEmpty ? null : () => _find(player: player),
      ),
      _source(
        'MineSkin',
        id: 'skin-mineskin',
        value: _mineSkin,
        placeholder: 'Link or id',
        tip: absence ?? 'The link or the id of a skin on mineskin.org.',
        docs: Docs.npcSkins,
        disabled: absence != null,
        onChanged: (String text) => _mineSkin = text,
        act: widget.act,
        onAct: mineSkin.isEmpty ? null : () => _find(mineSkin: mineSkin),
      ),
      if (advanced)
        _source(
          'PNG address',
          id: 'skin-address',
          value: _address,
          placeholder: 'https://...',
          tip: 'A picture of 64 by 64 pixels on a site that lets other pages read it.',
          onChanged: (String text) => _address = text,
          act: 'Load',
          onAct: _address.trim().isEmpty ? null : _fetch,
        ),
      if (advanced && widget.saved)
        _source(
          'Skin id',
          id: 'skin-id',
          value: _skinId,
          placeholder: '64 characters',
          tip: 'For a skin that the server has and this workspace does not.',
          warning: skinId.isEmpty || _hash.hasMatch(skinId) ? null : 'A skin id has 64 characters from 0 to 9 and a to f',
          onChanged: (String text) => _skinId = text,
          act: widget.act,
          onAct: _hash.hasMatch(skinId) ? () => widget.onPicked(skinId) : null,
        ),
    ]);
  }

  Widget _source(
    String label, {
    required String id,
    required String value,
    required String placeholder,
    required String tip,
    required void Function(String text) onChanged,
    required String act,
    required VoidCallback? onAct,
    DocLink? docs,
    String? warning,
    bool disabled = false,
  }) {
    final VoidCallback? run = disabled || _busy != null ? null : onAct;
    return WorkProperty(
      label: label,
      controlId: id,
      tip: tip,
      tipHref: docs?.url,
      warning: warning,
      tools: <Widget>[Button.outline(label: act, semanticLabel: '$act, $label', size: ButtonSize.sm, disabled: run == null, onPressed: run)],
      control: WorkText(id: id, value: value, label: label, placeholder: placeholder, code: true, disabled: disabled, onChanged: (String text) => setState(() => onChanged(text)), onSubmitted: (String _) => run?.call()),
    );
  }
}

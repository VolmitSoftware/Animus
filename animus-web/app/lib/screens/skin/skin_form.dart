import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../host/picked_file.dart';
import '../../logic/npc/skin_edits.dart';
import '../../logic/offline/new_documents.dart' show skinImagePath;
import '../../mc/npc/npc_skin.dart';
import '../../mc/npc/npc_skin_failure.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/json_field.dart' show FaultLine, refusedText;
import '../../parts/form/setting_row.dart';
import '../../parts/form/value_rows.dart' show MutedLine;
import '../../parts/pick/pick_field.dart';
import '../../services/skin_images.dart' show LoadedSkin;
import '../../services/skin_textures.dart' show SkinTextureStatus;
import '../../state/skin_signing.dart';
import '../../state/workspace_route.dart';
import '../npc/loose_rows.dart';
import 'skin_work.dart';

const String skinLabelPath = r'$.label', skinArmsPath = r'$.textureRaw', skinSignaturePath = r'$.signature';

/// How many letters the server takes for the label of a skin.
const int skinLabelLimit = 64;

/// The name, the arms and the signature of a skin. The id of a skin is made
/// from its text, so each of them leaves a new file, which everyone who wears
/// the skin moves to and which opens in place of this one.
class SkinForm extends StatefulWidget {
  const SkinForm(this.file, {super.key});

  final FileContext file;

  @override
  State<SkinForm> createState() => _SkinFormState();
}

class _SkinFormState extends State<SkinForm> {
  /// The label as it is typed, until it is written.
  String? _typed;

  /// What runs now: `label`, `arms`, `sign`, `picture`, or null.
  String? _busy;
  String _address = '';
  String? _fault;
  Editor? _editor;

  FileContext get _file => widget.file;
  AnimusDocument get _skin => _file.latest.document;

  @override
  void didChangeDependencies() {
    if (_editor != null) return;
    _editor = EditorScope.of(context);
    _editor!.skins.addListener(_look);
  }

  @override
  void dispose() => _editor?.skins.removeListener(_look);

  void _look() {
    if (mounted) setState(() {});
  }

  /// Runs [act], which leaves the skin under another id, and opens it there.
  Future<void> _change(String name, Future<String?> Function(SkinWork work) act, {required String Function(int wearers) done}) async {
    if (_busy != null) return;
    final Editor editor = _editor!;
    final String id = _file.id;
    setState(() => _busy = name);
    try {
      final String? next = await act(SkinWork(editor));
      if (next != null && next != id) {
        if (editor.openAs(DocumentKind.skin, id) case final DocumentRoute open) editor.dropFile(DocumentRoute(open.workspaceId, open.kind, next, open.view, open.tab));
        editor.toasts.undoable(done(skinWearers(editor.store.workspace?.documents ?? const <AnimusDocument>[], next).length));
      }
    } on SkinLost {
      return;
    } on Object catch (failure) {
      editor.toasts.say(signFailureText(failure), tone: WorkTone.problem);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  String? get _labelFault {
    final String text = (_typed ?? '').trim();
    return text.length > skinLabelLimit ? 'At most $skinLabelLimit letters, this has ${text.length}' : null;
  }

  void _writeLabel() {
    final String? typed = _typed;
    if (typed == null || _labelFault != null) return;
    final String text = typed.trim();
    final AnimusDocument skin = _skin;
    _typed = null;
    if (text == (skinDocumentLabel(skin.json) ?? '')) return _look();
    unawaited(_change('label', (SkinWork work) => work.label(skin, text.isEmpty ? null : text), done: (int _) => text.isEmpty ? 'The skin has no label now' : 'Named the skin $text'));
  }

  void _arms(bool slim) => unawaited(_change('arms', (SkinWork work) => work.arms(_skin, slim: slim), done: (int wearers) => wearers == 0 ? 'Changed the arms' : 'Changed the arms of ${wearersCounted(skinWearers(_editor!.store.workspace?.documents ?? const <AnimusDocument>[], _editor!.file!.documentId))}'));

  void _sign() => unawaited(_change('sign', (SkinWork work) => work.sign(_skin), done: (int _) => 'Skin signed'));

  Future<void> _picture(Future<LoadedSkin> Function(String key) read) async {
    final String id = _file.id;
    setState(() {
      _busy = 'picture';
      _fault = null;
    });
    String? fault;
    try {
      await read(id);
    } on Object catch (failure) {
      fault = skinFailureText(failure);
    }
    if (!mounted) return;
    setState(() {
      _busy = null;
      _fault = fault;
    });
  }

  Future<void> _loadFile() async {
    final PageFile? file = (await _editor!.computer.pick(accept: const <String>['.png', 'image/png'])).value?.firstOrNull;
    if (file == null || !mounted) return;
    await _picture((String key) async => _editor!.skins.keep(key, await file.content(), file.name));
  }

  void _loadAddress() {
    final String address = _address.trim();
    if (address.isEmpty || _busy != null) return;
    unawaited(_picture((String key) => _editor!.skins.fetchUrl(key, address)));
  }

  @override
  Widget build(BuildContext context) => LooseRows(
        _file,
        group: 'Skin',
        paths: const <String>[skinLabelPath, skinArmsPath, skinSignaturePath],
        // The rows show what runs here and pictures that arrive, which are no
        // part of the file.
        also: Object(),
        rows: _rows,
      );

  List<Widget> _rows() {
    final AnimusDocument skin = _file.document;
    final Editor editor = _editor!;
    final NpcSkinInfo? info = skinInfoOf(skin);
    final String? block = skinEditBlock(skin.json);
    final bool unsigned = skinUnsigned(skin.json), canSign = SkinWork(editor).canSign(skin);
    final bool here = editor.skins.forKey(skin.id) != null || editor.store.workspace?.resources[skinImagePath(skin.id)] != null;
    final bool absent = !here && (info?.textureUrl == null || editor.skins.textures.stateOf(skin.id)?.status == SkinTextureStatus.failed);
    return <Widget>[
      SettingRow(
        _file,
        skinLabelPath,
        fault: _labelFault,
        control: (String id) => WorkText(
          id: id,
          label: 'Label',
          value: _typed ?? skinDocumentLabel(skin.json) ?? '',
          placeholder: 'None',
          disabled: _busy != null,
          onChanged: (String text) => setState(() => _typed = text),
          onSubmitted: (String _) => _writeLabel(),
          onFocus: (bool inside) {
            if (!inside) _writeLabel();
          },
        ),
      ),
      SettingRow(
        _file,
        skinArmsPath,
        own: true,
        note: unsigned ? null : 'Part of the signed skin',
        warning: info == null ? block : null,
        control: (String id) => ChoiceField<bool>(
          id: id,
          label: 'Arms',
          value: info?.slim,
          disabled: block != null || _busy != null,
          options: const <Pick<bool>>[Pick<bool>(false, 'Classic'), Pick<bool>(true, 'Slim')],
          onChanged: _arms,
        ),
      ),
      SettingRow(
        _file,
        skinSignaturePath,
        named: false,
        note: unsigned && !canSign ? (editor.session == null ? 'Signed once a server applies it' : 'Without its picture it cannot be signed here') : null,
        control: (String _) => _Line(<Widget>[
          StyledBox.text(unsigned ? 'Not signed' : 'Signed by Mojang', tag: BoxTag.span),
          if (canSign) Button.outline(label: 'Sign', loadingLabel: 'Signing', semanticLabel: 'Sign the skin', size: ButtonSize.sm, loading: _busy == 'sign', disabled: _busy != null, onPressed: _sign),
        ]),
      ),
      if (absent)
        SettingPart(
          places: const <String>[],
          child: WorkProperty(
            label: 'Picture',
            controlId: 'skin-picture',
            tip: 'For the figure only. It stays in this browser.',
            control: StyledBox(children: <Widget>[
              _Line(<Widget>[
                Button.outline(id: 'skin-picture', label: 'Load file', icon: ArcaneIcon.upload(size: IconSize.sm), size: ButtonSize.sm, disabled: _busy != null, onPressed: () => unawaited(_loadFile())),
                StyledBox(styles: const <BoxStyle>[_Line.grows], children: <Widget>[
                  WorkText(label: 'Address of the picture', value: _address, placeholder: 'https://...', code: true, semantics: refusedText(_fault != null), onChanged: (String text) => setState(() => _address = text), onSubmitted: (String _) => _loadAddress()),
                ]),
                Button.outline(label: 'Load address', size: ButtonSize.sm, disabled: _busy != null || _address.trim().isEmpty, onPressed: _loadAddress),
              ]),
              if (_busy == 'picture') const MutedLine('Reading the picture') else if (_fault case final String fault) FaultLine(fault),
            ]),
          ),
        ),
    ];
  }
}

class _Line extends StatelessWidget {
  const _Line(this.children);

  final List<Widget> children;

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, columnGap: Length.px(8), rowGap: Length.px(6), minHeight: Length.px(28), minWidth: Length.zero);
  static const BoxStyle grows = BoxStyle(grow: 1, basis: Length.px(180), minWidth: Length.zero);

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[_line], children: children);
}

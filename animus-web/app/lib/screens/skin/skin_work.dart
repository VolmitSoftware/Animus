import 'dart:typed_data';

import '../../frame/editor_scope.dart';
import '../../logic/npc/skin_edits.dart';
import '../../logic/offline/new_documents.dart';
import '../../logic/plural.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../services/skin_images.dart' show LoadedSkin;
import '../../services/skin_lookup.dart';
import '../../state/editor_store.dart';
import '../../state/document_loader.dart' show LoadResult;
import '../../state/library.dart';
import '../../state/live_session.dart';
import '../../state/skin_signing.dart';
import '../../state/workspace_repository.dart' show WorkspaceSnapshot;

/// The workspace is another one by now, so nothing was written.
final class SkinLost implements Exception {
  const SkinLost();
}

/// Makes, signs and moves skins of one workspace. Each act is one step of
/// Undo, and a slow one ends even when the part of the page that asked is
/// gone.
final class SkinWork {
  SkinWork(this.editor) : _workspaceId = editor.store.workspace?.id;

  final Editor editor;
  final String? _workspaceId;

  Future<WorkspaceSnapshot> _workspace() async {
    final WorkspaceSnapshot? workspace = await editor.store.settledWorkspace();
    if (workspace == null || workspace.id != _workspaceId) throw const SkinLost();
    return workspace;
  }

  /// Null without a paired server: a new skin is signed once it is applied.
  SkinSigner? get _signer => serverSigner(editor.session);

  Future<void> _write(SkinChange change) => editor.store.commit(documents: change.documents, resources: change.resources, label: change.label);

  /// Stores [picture] as a skin, signed by a paired server, and gives it to
  /// [wearer]. Answers with its id.
  Future<String> make(LoadedSkin picture, {required bool slim, SkinTarget? wearer, String? url, String? label}) async {
    final SkinSigner? sign = _signer;
    if (sign != null) {
      final SignedSkin signed = await sign(png: picture.png, slim: slim, label: label);
      editor.skins.alias(signed.id, picture);
      return _keep(signed, wearer, picture.png);
    }
    final WorkspaceSnapshot workspace = await _workspace();
    if (wearer != null) {
      final SkinChange change = skinFromPng(documents: workspace.documents, png: picture.png, slim: slim, target: wearer, url: url, label: label);
      editor.skins.alias(change.skin!, picture);
      await _write(change);
      return change.skin!;
    }
    final ({String id, String source}) made = newSkin(slim: slim, url: url != null && isMojangSkinUrl(url) ? url.trim() : null, image: picture.png, label: label);
    editor.skins.alias(made.id, picture);
    await _store(made, picture.png);
    return made.id;
  }

  /// Looks up the skin of a player or of a MineSkin link: through the paired
  /// server, or from here without one.
  Future<String> find({String? player, String? mineSkin, SkinTarget? wearer}) async {
    final SkinSigner? server = findsSkins(editor.session?.connection.capabilities) ? _signer : null;
    final SkinLookup here = SkinLookup(editor.host.fetchSkin);
    final SignedSkin signed = await (server != null ? server(player: player, mineskin: mineSkin, slim: false) : (player != null ? here.player(player) : here.mineSkin(mineSkin!)));
    return _keep(signed, wearer, null);
  }

  Future<String> _keep(SignedSkin signed, SkinTarget? wearer, Uint8List? png) async {
    final WorkspaceSnapshot workspace = await _workspace();
    // Whoever should wear it may have been deleted while the server signed.
    if (wearer != null && workspace.document(wearer.kind, wearer.id) != null) {
      await _write(skinFromSigned(documents: workspace.documents, signed: signed, target: wearer, png: png));
    } else {
      await _store((id: signed.id, source: signed.source), png);
    }
    return signed.id;
  }

  Future<void> _store(({String id, String source}) made, Uint8List? png) async {
    if ((await _workspace()).document(DocumentKind.skin, made.id) != null) return;
    await editor.store.commit(
      documents: <DocumentChange>[DocumentChange(DocumentKind.skin, made.id, made.source, path: newDocumentPath(DocumentKind.skin, made.id))],
      resources: <String, Uint8List?>{skinImagePath(made.id): ?png},
      label: 'new skin',
    );
  }

  /// Reads everyone who wears [hash] and is not here yet, or they would keep
  /// the id of a skin that is gone.
  Future<void> _readWearers(String hash) async {
    final LiveSession? session = editor.session;
    if (session == null) return;
    final List<DocumentRef> missing = <DocumentRef>[
      for (final LibraryEntry each in editor.store.library(DocumentKind.npc))
        if (!each.loaded && each.summary.skin == hash) DocumentRef(each.kind, each.id),
      for (final LibraryEntry each in editor.store.library(DocumentKind.group))
        if (!each.loaded) DocumentRef(each.kind, each.id),
    ];
    if (missing.isEmpty) return;
    final LoadResult read = await session.ensureLoaded(missing);
    if (!read.complete) throw SkinSignFailure(read.reason?.text ?? 'Not everyone who wears it could be read.');
  }

  /// The picture that [skin] was made from, or null when it is not here.
  Uint8List? pictureOf(AnimusDocument skin) => editor.store.workspace?.resources[skinImagePath(skin.id)];

  /// Whether the server can sign [skin] from here.
  bool canSign(AnimusDocument skin) => _signer != null && skinUnsigned(skin.json) && pictureOf(skin) != null;

  /// Signs [skin] through the server and moves everyone who wears it to the
  /// signed one. Answers with its id.
  Future<String> sign(AnimusDocument skin) async {
    final Uint8List png = pictureOf(skin)!;
    await _readWearers(skin.id);
    final SignedSkin signed = await _signer!(png: png, slim: skinInfoOf(skin)?.slim ?? false, label: skinDocumentLabel(skin.json));
    final WorkspaceSnapshot workspace = await _workspace();
    if (editor.skins.forKeyOrWorkspace(skin.id, png) case final LoadedSkin shown) editor.skins.alias(signed.id, shown);
    final SkinChange? change = signedInPlace(documents: workspace.documents, resources: workspace.resources, hash: skin.id, signed: signed);
    if (change != null) await _write(change);
    return signed.id;
  }

  /// Calls [skin] [label], or nothing. Answers with the id it has then.
  Future<String?> label(AnimusDocument skin, String? label) async {
    await _readWearers(skin.id);
    final WorkspaceSnapshot workspace = await _workspace();
    final SkinChange? change = labelSkin(documents: workspace.documents, resources: workspace.resources, hash: skin.id, label: label);
    if (change == null) return null;
    if (editor.skins.forKey(skin.id) case final LoadedSkin shown) editor.skins.alias(change.skin!, shown);
    await _write(change);
    return change.skin;
  }

  /// Gives [skin] thin or wide arms, for [only] one or for everyone who wears
  /// it. Answers with the id it has then.
  Future<String?> arms(AnimusDocument skin, {required bool slim, SkinTarget? only}) async {
    if (only == null) await _readWearers(skin.id);
    final WorkspaceSnapshot workspace = await _workspace();
    final SkinChange? change = setSkinModel(documents: workspace.documents, resources: workspace.resources, hash: skin.id, slim: slim, only: only);
    if (change == null) return null;
    if (editor.skins.forKey(skin.id) case final LoadedSkin shown) editor.skins.alias(change.skin!, shown);
    await _write(change);
    return change.skin;
  }
}

/// How many NPCs and trait groups [documents] are, in words.
String wearersCounted(List<AnimusDocument> documents) {
  final int npcs = documents.where((AnimusDocument each) => each.kind == DocumentKind.npc).length;
  final int groups = documents.length - npcs;
  return <String>[
    if (npcs > 0 || groups == 0) countOf(npcs, 'NPC'),
    if (groups > 0) countOf(groups, 'trait group'),
  ].join(' and ');
}

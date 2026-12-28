import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../frame/editor_scope.dart';
import '../../logic/gui/gui_text.dart' show guiPlainText;
import '../../logic/npc/default_skins.dart';
import '../../logic/offline/new_documents.dart' show skinImagePath;
import '../../mc/npc/npc_skin.dart';
import '../../model/document_kind.dart';
import '../../model/document_summary.dart';
import '../../services/skin_images.dart';
import '../../services/skin_textures.dart';
import '../../state/editor_store.dart' show StoreLibrary;
import '../../state/skin_signing.dart';
import 'npc_subject.dart';

final RegExp _accountName = RegExp(r'^[A-Za-z0-9_]{1,16}$');

/// The skins of accounts that a server has looked up, by lowercase name. Each
/// is asked for once.
final class _Accounts {
  static final Expando<_Accounts> _all = Expando<_Accounts>('accounts');

  static _Accounts of(SkinImages skins) => _all[skins] ??= _Accounts();

  final Map<String, NpcSkinInfo?> answers = <String, NpcSkinInfo?>{};
  final Set<String> asked = <String>{};
}

/// The skin a figure wears: the one its file names, that of the account in
/// its name, or the default one players see. It starts what has to be read;
/// `Editor.skins` tells its listeners when a picture has arrived.
final class WornSkin {
  WornSkin(this._editor, this._changed);

  final Editor _editor;
  final void Function() _changed;

  SkinImages get _skins => _editor.skins;

  String? _signature;

  NpcSkinInfo? _info(NpcSubject npc) {
    final String? id = npc.look.skin;
    if (id == null) return null;
    if (npc.skin != null) return NpcSkinInfo.fromDocument(npc.skin!.json);
    // The catalog of a server knows where the picture is before the file is read.
    return switch (_editor.store.libraryEntry(DocumentKind.skin, id)?.summary) {
      null => null,
      final DocumentSummary summary => NpcSkinInfo(slim: summary.slim, textureUrl: summary.texture),
    };
  }

  Uint8List? _png(NpcSubject npc) => npc.look.skin == null ? null : npc.files?.resources[skinImagePath(npc.look.skin!)];

  LoadedSkin? _loaded(NpcSubject npc) => npc.look.skin == null ? null : _skins.forKeyOrWorkspace(npc.look.skin!, _png(npc));

  /// The account whose skin the server gives it, by its plain name.
  String? _account(NpcSubject npc) {
    if (npc.look.skin != null || !npc.look.isPlayer || !npc.skinFromName) return null;
    final String name = guiPlainText(npc.json['name'] is String ? npc.json['name']! as String : '').trim();
    return _accountName.hasMatch(name) ? name : null;
  }

  String? _cape(NpcSkinInfo? info) => info?.capeUrl == null ? null : _skins.cape(info!.capeUrl!)?.textureId;

  NpcSkinChoice choose(NpcSubject npc) {
    if (npc.mirrors.skin && npc.look.isPlayer) return NpcSkinChoice.steve;
    final NpcSkinInfo? info = _info(npc);
    final String? id = npc.look.skin;
    if (_loaded(npc) case final LoadedSkin skin) return NpcSkinChoice(textureId: skin.textureId, slim: info?.slim ?? false, cape: _cape(info));
    if (id != null && info != null && _png(npc) == null && _skins.textures.stateOf(id) == null) _settle(_skins.textures.load(id, info.textureUrl));
    if (_account(npc)?.toLowerCase() case final String key) {
      final _Accounts accounts = _Accounts.of(_skins);
      if (_skins.forKey('name:$key') case final LoadedSkin skin) return NpcSkinChoice(textureId: skin.textureId, slim: accounts.answers[key]?.slim ?? false, cape: _cape(accounts.answers[key]));
      _lookUp(accounts, key, _account(npc)!);
    }
    return npcDefaultSkinChoice(npc.uuid);
  }

  void _settle(Future<void> work) => unawaited(work.then((void _) => _changed()));

  void _lookUp(_Accounts accounts, String key, String account) {
    final SkinSigner? sign = serverSigner(_editor.session);
    if (sign == null || !accounts.asked.add(key)) return;
    _settle(sign(player: account, slim: false).then((SignedSkin signed) => NpcSkinInfo.fromDocument(jsonDecode(signed.source))).then((NpcSkinInfo? info) async {
      accounts.answers[key] = info;
      if (info != null) await _skins.textures.load('name:$key', info.textureUrl);
    }, onError: (Object _) {
      accounts.answers[key] = null;
    }));
  }

  /// The picture of the skin did not arrive.
  bool failed(NpcSubject npc) =>
      npc.look.skin != null && _info(npc)?.textureUrl != null && _loaded(npc) == null && _skins.textures.stateOf(npc.look.skin!)?.status == SkinTextureStatus.failed;

  void retry(NpcSubject npc) {
    if (_info(npc) case final NpcSkinInfo info) _settle(_skins.textures.retry(npc.look.skin!, info.textureUrl));
    _changed();
  }

  /// What it wears, for the words behind the (i).
  String words(NpcSubject npc) {
    if (npc.mirrors.skin) return 'that of the player who looks';
    final NpcSkinInfo? info = _info(npc);
    if (_loaded(npc) case final LoadedSkin skin) return '${skin.source}, ${info?.slim ?? false ? 'slim' : 'classic'} arms';
    final DefaultSkin standard = vanillaDefaultSkin(npc.uuid);
    final String instead = 'the default skin, ${standard.label} with ${standard.slim ? 'slim' : 'classic'} arms';
    if (_account(npc) case final String account) {
      final String key = account.toLowerCase();
      if (_skins.forKey('name:$key') != null) return "$account's, from the name";
      if (_editor.session == null) return "$account's, from the name, once a server is paired. Here it is $instead";
      return _Accounts.of(_skins).answers.containsKey(key) ? "$account's, from the name, did not load. Here it is $instead" : "$account's, from the name, is on its way";
    }
    if (npc.look.skin == null) return 'none, so players see $instead';
    if (info == null) return 'not in this workspace. Here it is $instead';
    if (info.textureUrl == null) return 'without a picture in this workspace. Here it is $instead';
    final SkinTextureState? state = _skins.textures.stateOf(npc.look.skin!);
    return state?.status == SkinTextureStatus.failed ? 'did not load (${state!.message}). Here it is $instead' : 'on its way';
  }

  /// Whether the picture has changed since the last call.
  bool moved(NpcSubject npc) {
    final NpcSkinChoice now = choose(npc);
    final String signature = '${npc.id}|${now.textureId}|${now.slim}|${now.cape}|${failed(npc)}';
    if (signature == _signature) return false;
    _signature = signature;
    return true;
  }
}

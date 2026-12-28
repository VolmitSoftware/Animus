import 'dart:async';
import 'dart:convert';

import '../../frame/editor_scope.dart';
import '../../logic/inspect/behavior_facts.dart' show samplePlayerName;
import '../../mc/npc/npc_skin.dart';
import '../../services/skin_images.dart';
import '../../state/skin_signing.dart';

/// The skins of the accounts that player heads name. The server that is paired
/// looks each of them up once.
final class HeadSkins {
  HeadSkins(this._skins, this._signer);

  factory HeadSkins.of(Editor editor) => _all[editor.skins] ??= HeadSkins(editor.skins, () => serverSigner(editor.session));

  static final Expando<HeadSkins> _all = Expando<HeadSkins>('head skins');
  static final RegExp _account = RegExp(r'^[A-Za-z0-9_]{1,16}$');

  /// Who looks at the preview; the picture of the client is theirs already.
  static const String _sample = samplePlayerName;

  /// How long a name has to stay, so that no half typed one is asked for.
  static const Duration _rest = Duration(milliseconds: 600);

  final SkinImages _skins;
  final SkinSigner? Function() _signer;
  final Set<String> _asked = <String>{};

  /// The names of the last picture that was drawn.
  final Set<String> _drawn = <String>{};
  bool _over = false;
  Timer? _wait;

  /// Hears when a skin has arrived.
  void addListener(void Function() listener) => _skins.addListener(listener);

  void removeListener(void Function() listener) => _skins.removeListener(listener);

  static String _key(String player) => 'name:${player.toLowerCase()}';

  /// The skin of [player] where the page has it.
  LoadedSkin? known(String player) => _skins.forKey(_key(player));

  /// The same, and looks it up otherwise.
  LoadedSkin? of(String player) {
    final LoadedSkin? skin = known(player);
    if (skin == null && player != _sample && _account.hasMatch(player)) _want(player);
    return skin;
  }

  void _want(String player) {
    final bool other = !_drawn.contains(player);
    if (_over) _drawn.clear();
    _over = false;
    scheduleMicrotask(() => _over = true);
    _drawn.add(player);
    if (!other && _wait != null || _asked.contains(_key(player))) return;
    _wait?.cancel();
    _wait = Timer(_rest, _ask);
  }

  void _ask() {
    _wait = null;
    final SkinSigner? sign = _signer();
    if (sign == null) return;
    for (final String player in _drawn) {
      if (_asked.add(_key(player))) unawaited(_lookUp(sign, player));
    }
  }

  Future<void> _lookUp(SkinSigner sign, String player) async {
    try {
      final SignedSkin signed = await sign(player: player, slim: false);
      final String? address = NpcSkinInfo.fromDocument(jsonDecode(signed.source))?.textureUrl;
      if (address != null) await _skins.textures.load(_key(player), address);
    } on Object {
      // The head keeps the skin of the client.
    }
  }
}

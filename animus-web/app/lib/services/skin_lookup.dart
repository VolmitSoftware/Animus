/// The signed skin of a Minecraft account or of a MineSkin link, read by the
/// page itself. playerdb.co passes on what Mojang answers, which no page may
/// ask, and both sites let every page read them.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../logic/gui/gui_json.dart';
import '../state/skin_signing.dart' show SignedSkin, SkinSignFailure;
import 'skin_textures.dart' show SkinTextureRefused;

final class SkinLookup {
  const SkinLookup(this._read);

  final Future<Uint8List> Function(Uri address) _read;

  static final RegExp _name = RegExp(r'^[A-Za-z0-9_]{1,16}$');
  static final RegExp _link = RegExp(r'^(?:https?://)?(?:www\.)?(?:mineskin\.org|minesk\.in)/(?:skins/)?([A-Za-z0-9-]{1,40})/?(?:[?#]\S*)?$', caseSensitive: false);
  static final RegExp _uuid = RegExp(r'^(?:[0-9a-f]{32}|[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12})$', caseSensitive: false);
  static final RegExp _short = RegExp(r'^[A-Za-z0-9]{6,16}$');

  /// The skin that the account [typed] wears now. The document names the
  /// account, which Follow player looks up again.
  Future<SignedSkin> player(String typed) async {
    final String name = typed.trim();
    if (!_name.hasMatch(name)) throw const SkinSignFailure('A player name has up to 16 letters, digits and underscores.');
    final JsonMap player = asMap(asMap((await _ask(Uri.https('playerdb.co', '/api/player/minecraft/$name'), none: 'No Minecraft account called "$name" was found.'))['data'])['player']);
    final JsonMap skin = asList(player['properties']).map(asMap).where((JsonMap each) => each['name'] == 'textures').firstOrNull ?? const <String, Object?>{};
    return _signed(skin, player: asString(player['username']) ?? name, none: '"$name" has no skin of its own.');
  }

  /// The skin of a mineskin.org or minesk.in link, or of the id in one.
  Future<SignedSkin> mineSkin(String typed) async {
    final String text = typed.trim(), id = _link.firstMatch(text)?.group(1) ?? text;
    final String? asked = _uuid.hasMatch(id) ? id.replaceAll('-', '').toLowerCase() : (_short.hasMatch(id) ? id : null);
    if (asked == null) throw const SkinSignFailure('This is not a MineSkin link or id.');
    final JsonMap skin = asMap((await _ask(Uri.https('api.mineskin.org', '/v2/skins/$asked'), none: 'MineSkin has no skin with this id.'))['skin']);
    return _signed(asMap(asMap(skin['texture'])['data']), none: 'MineSkin has not signed this skin.');
  }

  /// What [address] answers. A site that knows nothing of it says so with
  /// [none], and playerdb.co with 500 for a name that Mojang does not know.
  Future<JsonMap> _ask(Uri address, {required String none}) async {
    try {
      return asMap(jsonDecode(utf8.decode(await _read(address))));
    } on SkinTextureRefused catch (refused) {
      throw SkinSignFailure(refused.status == 429 ? '${address.host} is busy. Try again in a minute.' : none);
    } on FormatException {
      throw SkinSignFailure('${address.host} gave an answer that cannot be read.');
    } on Object {
      throw SkinSignFailure('${address.host} cannot be reached.');
    }
  }

  static SignedSkin _signed(JsonMap texture, {String? player, required String none}) {
    final String? value = asString(texture['value']), signature = asString(texture['signature']);
    if (value == null || signature == null || !_showsSkin(value)) throw SkinSignFailure(none);
    final String source = prettyJson(<String, Object?>{'textureRaw': value, 'signature': signature, 'player': ?player});
    return SignedSkin(sha256.convert(utf8.encode(source)).toString(), source);
  }

  /// An account that never chose a skin has textures without one.
  static bool _showsSkin(String value) {
    try {
      return asMap(asMap(jsonDecode(utf8.decode(base64.decode(base64.normalize(value)))))['textures'])['SKIN'] is JsonMap;
    } on FormatException {
      return false;
    }
  }
}

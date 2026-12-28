/// What a sentinel hits with.
part of 'sentinel.dart';

extension _Attacks on _Converter {
  void _attacks() {
    final JObject melee = _section('melee');
    final JObject ranged = _section('ranged');
    final double damage = source.has('damage') ? _number('damage', -1, -1, 100) : -1;
    melee.addDouble('reach', _number('reach', 3, .5, 6));
    melee.addInt('cooldownTicks', _ticks('attackRate', 30, 1, 1200));
    if (damage > 0) {
      melee.addDouble('damage', damage);
      ranged.addDouble('damage', damage);
    } else if (damage < 0) {
      melee.addBool('fromEquipment', true);
      ranged.addBool('fromEquipment', true);
    } else {
      melee.addBool('enabled', false);
    }
    _weaponDamage(melee);
    final JObject weapons = _section('weapons');
    final bool switching = _flag('autoswitch', false);
    weapons.addBool('autoswitch', switching);
    final JObject redirects = _redirects();
    if (redirects.isNotEmpty) weapons.add('redirects', redirects);
    final String? weapon = _heldWeapon(redirects);
    ranged.addBool('enabled', weapon != null || switching);
    if (weapon != null) ranged.addString('weapon', weapon);
    if (weapon == 'potion') _heldPotion(ranged, redirects);
    ranged.addInt('cooldownTicks', _ticks('attackRateRanged', 30, 1, 1200));
    ranged.addDouble('range', _number('projectileRange', 100, 1, 256));
    ranged.addDouble('inaccuracy', _number('accuracy', 0, 0, 16));
    ranged.addBool('safeShot', _flag('safeShot', true));
    ranged.addBool('useAmmo', _flag('needsAmmo', false));
  }

  void _weaponDamage(JObject melee) {
    final JElement? map = source.get('weapon_damage_map');
    if (map == null || map.isNull) return;
    if (map is! JObject || map.length > 64) {
      _keep('weapon_damage_map', 'not a map of at most 64 items');
      return;
    }
    final JObject converted = JObject();
    for (final MapEntry<String, JElement> entry in map.entries) {
      final String item = 'minecraft:${javaLower(entry.key).replaceAll('minecraft:', '')}';
      final JElement value = entry.value;
      if (!RegExp(r'^[a-z0-9_.-]+:[a-z0-9_./-]+$').hasMatch(item) ||
          value is! JNumber ||
          !value.asDouble.isFinite ||
          value.asDouble < 0 ||
          value.asDouble > 100) {
        _keep('weapon_damage_map', 'an entry is not an item with damage 0..100');
        return;
      }
      converted.addDouble(item, value.asDouble);
    }
    if (converted.isNotEmpty) melee.add('weaponDamage', converted);
  }

  /// Sentinel's `weapon_redirect_map` as item ids: the held item on the left fights as the one on the right.
  JObject _redirects() {
    final JObject converted = JObject();
    final JElement? map = source.get('weapon_redirect_map');
    if (map == null || map.isNull) return converted;
    if (map is! JObject || map.length > 64) {
      _keep('weapon_redirect_map', 'not a map of at most 64 items');
      return converted;
    }
    for (final MapEntry<String, JElement> entry in map.entries) {
      final String? from = _itemId(entry.key);
      final String? target = _text(entry.value);
      final String? into = target == null ? null : _itemId(target);
      if (from == null || into == null) {
        _keep('weapon_redirect_map', 'an entry is not an item mapped to an item');
        return JObject();
      }
      converted.addString(from, into);
    }
    return converted;
  }

  static String? _itemId(String material) {
    final String id = 'minecraft:${javaLower(material).replaceAll('minecraft:', '')}';
    return RegExp(r'^[a-z0-9_.-]+:[a-z0-9_./-]+$').hasMatch(id) ? id : null;
  }

  /// The imported held item's id, or null.
  String? _heldType() {
    final JElement? gear = equipment;
    if (gear is! JObject) return null;
    final JElement? hand = gear.get('hand');
    if (hand is! JObject) return null;
    final String? type = _text(hand.get('type')) ?? _text(hand.get('id'));
    return type == null ? null : _itemId(type);
  }

  /// The ranged weapon the imported held item fires after its redirect, as Sentinel chooses it.
  String? _heldWeapon(JObject redirects) {
    final String? held = _heldType();
    if (held == null) return null;
    final String type = redirects.has(held) ? redirects.get(held)!.asPrimitive.asString : held;
    return _heldWeapons[type.replaceAll('minecraft:', '')];
  }

  /// A held splash or lingering potion throws its own effect; one Animus cannot read is kept, and the NPC throws nothing.
  void _heldPotion(JObject ranged, JObject redirects) {
    final String type = _heldType()!;
    final String effective = redirects.has(type) ? redirects.get(type)!.asPrimitive.asString : type;
    final JObject hand = (equipment! as JObject).get('hand')! as JObject;
    final PotionEffect? effect = _potionEffect(_itemMeta(hand.get('meta')));
    if (effect == null) {
      ranged.addBool('enabled', false);
      ranged.remove('weapon');
      notes.add("hand: the held potion's effect could not be read, so the NPC throws nothing");
      return;
    }
    final JObject applied = JObject();
    applied.addString('id', effect.id);
    applied.addInt('amplifier', effect.amplifier);
    applied.addInt('durationTicks', effect.durationTicks);
    ranged.add('effect', applied);
    if (effective == 'minecraft:lingering_potion') ranged.addBool('lingering', true);
  }

  /// A saved item's meta as a map. Citizens' ItemStorage writes it as base64 of Bukkit's object stream, on `meta` itself
  /// or, in older saves, under `meta.encoded-meta`; a plain map is read as it is.
  static JObject _itemMeta(JElement? meta) {
    if (meta == null) return JObject();
    final String? encoded = encodedItemMeta(meta);
    if (encoded == null) return meta is JObject ? meta : JObject();
    final JElement? decoded = decodeJavaSerialized(encoded);
    return decoded is JObject ? decoded : JObject();
  }

  /// The potion's own effect, else its first custom effect at its level and length.
  static PotionEffect? _potionEffect(JObject meta) {
    final String? potion = _text(meta.get('potion-type'));
    if (potion != null) return potionEffect(potion.contains(':') ? javaLower(potion) : 'minecraft:${javaLower(potion)}');
    final JElement? custom = meta.get('custom-effects');
    if (custom is! JArray || custom.isEmpty) return null;
    final JElement first = custom.elements.first;
    if (first is! JObject) return null;
    final String? id = _text(first.get('effect'));
    final String? effect = id == null ? null : (id.contains(':') ? javaLower(id) : 'minecraft:${javaLower(id)}');
    if (effect == null || !RegExp(r'^[a-z0-9_.-]+:[a-z0-9_./-]+$').hasMatch(effect)) return null;
    final JElement? ticks = first.get('duration'), level = first.get('amplifier');
    final int duration = ticks is JNumber ? ticks.asInt : 0;
    final int amplifier = level is JNumber ? level.asInt : 0;
    if (duration < 1 || amplifier < 0) return null;
    return (id: effect, amplifier: amplifier < 9 ? amplifier : 9, durationTicks: duration < 72000 ? duration : 72000);
  }
}

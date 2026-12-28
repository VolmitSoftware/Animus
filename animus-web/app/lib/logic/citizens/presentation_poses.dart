/// Poses, sleep and armor stands.
part of 'presentation.dart';

extension _Poses on _Presentation {
  void pose() {
    final bool player = type == 'minecraft:player';
    final JObject? sneak = objectOf(traits.get('sneak'));
    final JObject? extension = objectOf(traits.get('sneaking'));
    final String? sneakPath = sneak != null && _bool(sneak.get('sneaking')) == true
        ? '/traits/sneak/sneaking'
        : (extension != null && _bool(extension.get('sneaking')) == true ? '/traits/sneaking/sneaking' : null);
    bool sneaking = sneakPath != null;
    for (final String path in const <String>['/traits/sneak/sneaking', '/traits/sneaking/sneaking']) {
      final JObject? owner = objectOf(traits.get(path.split('/')[2]));
      if (owner != null && _bool(owner.get('sneaking')) == false) converted.add(path);
    }
    final JObject? sit = objectOf(traits.get('sittrait'));
    bool sitting = sit != null && sit.get('sittingAt') != null && !sit.get('sittingAt')!.isNull;
    if (sneaking && !player) {
      notes[sneakPath] = const FieldNote(unsupportedPreserved, 'sneaking shows only on player bodies');
      sneaking = false;
    }
    // Citizens sits a body other than a player on a hidden armor stand, as Animus seats every living body; a mounted NPC
    // keeps the pose too, and sits on its own seat whenever it has no vehicle.
    if (sitting && !poseAvailable('sitting', type)) {
      warnings.add('/traits/sittrait: sitting shows only on living bodies; kept for review');
      sitting = false;
    }
    if (sneaking && sitting) notes[sneakPath!] = const FieldNote(unsupportedPreserved, 'the NPC sits, which is shown instead of sneaking');
    if (sitting) {
      fields.addString('pose', 'sitting');
      converted.add('/traits/sittrait/sittingAt');
      final JObject? at = objectOf(sit!.get('sittingAt'));
      // Java dereferences this without a check, so a non-mapping sittingAt fails the conversion there too.
      if (at == null) throw StateError('sittingAt is not a mapping');
      for (final String key in at.keys) {
        converted.add('/traits/sittrait/sittingAt/$key');
      }
    } else if (sneaking) {
      fields.addString('pose', 'sneaking');
      converted.add(sneakPath!);
    }
  }

  /// Citizens' entity pose and sleep traits, on a player body that neither sits nor sneaks.
  void sleep() {
    final bool player = type == 'minecraft:player';
    final JObject? sleep = objectOf(traits.get('sleeptrait'));
    if (sleep != null && sleep.has('at') && !sleep.get('at')!.isNull) {
      if (!player) {
        notes['/traits/sleeptrait'] = const FieldNote(unsupportedPreserved, 'sleeping shows only on player bodies');
      } else if (fields.has('pose')) {
        notes['/traits/sleeptrait'] = const FieldNote(unsupportedPreserved, 'the NPC already sits or sneaks');
      } else {
        fields.addString('pose', 'sleeping');
        notes['/traits/sleeptrait/at'] = const FieldNote(statusConverted, 'the NPC sleeps where it stands');
      }
    }
    final JObject? entity = objectOf(traits.get('entitypose'));
    if (entity == null || !entity.has('pose')) return;
    const String path = '/traits/entitypose/pose';
    final String pose = (scalarText(entity.get('pose')) ?? '').toLowerCase();
    final String? shown = switch (pose) {
      'crouching' || 'sneaking' => 'sneaking',
      'sleeping' => 'sleeping',
      'swimming' => 'swimming',
      'sitting' => 'sitting',
      'spin_attack' => 'spinning',
      'standing' => 'standing',
      _ => null,
    };
    if (shown == null) {
      notes[path] = FieldNote(unsupportedPreserved, 'pose $pose has no Animus equivalent');
      return;
    }
    if (shown == 'standing') {
      converted.add(path);
      return;
    }
    // A vanilla pose other than standing shows only on a player; a mob's own sitting comes from its body settings.
    if (!player) {
      notes[path] = const FieldNote(unsupportedPreserved, 'poses other than standing show only on player bodies');
      return;
    }
    if (fields.has('pose')) {
      notes[path] = const FieldNote(unsupportedPreserved, 'another trait already sets the pose');
      return;
    }
    fields.addString('pose', shown);
    converted.add(path);
  }

  void armorStand() {
    final JObject? stand = objectOf(traits.get('armorstandtrait'));
    if (stand == null) return;
    if (type != 'minecraft:armor_stand') {
      warnings.add('/traits/armorstandtrait: applies only to armor stand bodies; kept for review');
      return;
    }
    final JObject look = JObject();
    look.addBool('small', _flag(stand, 'small', false));
    look.addBool('arms', _flag(stand, 'hasarms', true));
    look.addBool('basePlate', _flag(stand, 'hasbaseplate', true));
    look.addBool('invisible', !_flag(stand, 'visible', true));
    for (final String key in const <String>['small', 'hasarms', 'hasbaseplate', 'visible']) {
      if (_bool(stand.get(key)) != null) converted.add('/traits/armorstandtrait/$key');
    }
    for (final String part in _standParts) {
      if (!stand.has(part) || stand.get(part)!.isNull) continue;
      final JObject? angle = objectOf(stand.get(part));
      final String path = '/traits/armorstandtrait/$part';
      final double? x = angle == null ? null : _number(angle.get('x'));
      final double? y = angle == null ? null : _number(angle.get('y'));
      final double? z = angle == null ? null : _number(angle.get('z'));
      if (x == null || y == null || z == null) {
        warnings.add('$path: angle not readable; kept for review');
        continue;
      }
      final JArray degrees = JArray();
      for (final double radians in <double>[x, y, z]) {
        degrees.addDouble(_degrees(radians));
      }
      look.add(part, degrees);
      for (final String axis in const <String>['x', 'y', 'z']) {
        converted.add('$path/$axis');
      }
    }
    final bool? gravity = _bool(stand.get('gravity'));
    if (gravity != null) {
      if (!gravity) fields.addBool('gravity', false);
      converted.add('/traits/armorstandtrait/gravity');
    }
    final bool? marker = _bool(stand.get('marker'));
    if (marker != null) {
      if (marker) look.addBool('marker', true);
      converted.add('/traits/armorstandtrait/marker');
    }
    fields.add('armorStand', look);
  }

  void facingFromPoses() {
    final JObject? poses = objectOf(traits.get('poses'));
    if (poses == null || scalarText(poses.get('defaultPose')) == null) return;
    final String wanted = javaLower(scalarText(poses.get('defaultPose'))!);
    final List<JElement> list = <JElement>[];
    final JElement? declared = poses.get('list');
    if (declared is JArray) {
      list.addAll(declared.elements);
    } else if (declared is JObject) {
      list.addAll(declared.members.values);
    }
    for (final JElement entry in list) {
      final List<String> parts = javaSplit(scalarText(entry) ?? '', ';');
      if (parts.length < 3 || javaLower(parts[0]) != wanted) continue;
      final double yaw;
      final double pitch;
      try {
        yaw = javaParseDouble(parts[1]);
        pitch = javaParseDouble(parts[2]);
      } on FormatException {
        break;
      }
      if (!yaw.isFinite || !pitch.isFinite) break;
      facing = Facing(yaw, pitch > 90 ? 90 : (pitch < -90 ? -90 : pitch));
      converted.add('/traits/poses/defaultPose');
      return;
    }
    warnings.add('/traits/poses: default pose $wanted is not in the list; kept for review');
  }
}

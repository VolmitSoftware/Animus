/// The NPC or the mob behind a shop.
part of 'shopkeepers_converter.dart';

JObject _binding(int number, String shopId, JObject object, bool checked, Map<String, String> ids, Map<String, List<String>> uuids, _Report report) {
  final JObject binding = JObject();
  binding.addInt('shopkeeper', number);
  binding.addString('shop', shopId);
  final JElement? npcId = object.get('npcId');
  final String? uuid = npcId is JPrimitive && canonicalUuid(npcId.asString) ? npcId.asString : null;
  final int? numeric = npcId is JNumber ? shopkeepersInteger(npcId) : null;
  String? key;
  if (uuid != null) {
    binding.addString('citizensUuid', uuid);
    final List<String> matches = uuids[uuid] ?? const <String>[];
    if (matches.length == 1) key = matches.first;
  } else if (numeric != null && numeric >= 0) {
    binding.addInt('citizensId', numeric);
    if (ids.containsKey('$numeric')) key = '$numeric';
  } else {
    binding.addString('status', 'no-npc');
    report.field('/object/npcId', _preserved, 'the shopkeeper names no Citizens NPC; the shop opens only by command');
    return binding;
  }
  report.field('/object/npcId', _converted);
  if (!checked) {
    binding.addString('status', 'unchecked');
    return binding;
  }
  if (key == null) {
    binding.addString('status', 'not-in-citizens-save');
    report.note('the Citizens NPC is not in the Citizens save given; the binding waits for an NPC with that identity');
    return binding;
  }
  binding.addString('status', 'in-citizens-save');
  if (!binding.has('citizensId')) {
    final int parsed = int.parse(key);
    // Java's Integer.parseInt throws here; Citizens itself refuses such ids.
    if (parsed > 2147483647) throw ShopkeepersImportException('Citizens NPC id $key exceeds integer range');
    binding.addInt('citizensId', parsed);
  }
  if (!binding.has('citizensUuid')) binding.addString('citizensUuid', ids[key]!);
  binding.addString('npc', 'citizens-$key');
  return binding;
}

JObject? _mob(String importId, int number, String shopId, String objectType, JObject record, JObject object, _Report report, JArray issues) {
  final String entity = 'minecraft:${objectType.replaceAll('-', '_')}';
  if (!_entity.hasMatch(entity)) {
    issues.addString('$number: object type $objectType is not an entity; the shop has no NPC');
    return null;
  }
  final String? world = _nonBlank(_string(record, 'world'));
  final int? x = shopkeepersInteger(record.get('x'));
  final int? y = shopkeepersInteger(record.get('y'));
  final int? z = shopkeepersInteger(record.get('z'));
  if (world == null || x == null || y == null || z == null || !_within(x, 30000000) || !_within(y, 30000000) || !_within(z, 30000000)) {
    issues.addString('$number: the shopkeeper has no usable location; no NPC was created');
    return null;
  }
  final JObject definition = JObject();
  definition.addInt('schemaVersion', npcSchemaVersion);
  definition.addInt('revision', 1);
  final String? unique = _string(record, 'uniqueId');
  definition.addString('uuid', unique != null && canonicalUuid(unique) ? unique : nameUuid('animus:shopkeepers:$number'));
  definition.addString('id', 'shopkeeper-$number');
  definition.addString('group', _namespace);
  final String? rawName = _string(record, 'name');
  final String? stripped = rawName == null ? null : javaStrip(rawName);
  final bool usable = stripped != null && stripped.isNotEmpty && stripped.length <= 256 && !stripped.runes.any(javaIsIsoControl);
  definition.addString('name', usable ? stripped : 'Shopkeeper $number');
  definition.addString('type', entity);
  definition.addBool('spawned', true);
  final JObject position = JObject();
  position.addString('world', world);
  position.addDouble('x', x + 0.5);
  position.addInt('y', y);
  position.addDouble('z', z + 0.5);
  final JElement? yaw = record.get('yaw');
  final bool finite = yaw is JNumber && yaw.asDouble.isFinite && yaw.asDouble.abs() <= 30000000;
  position.add('yaw', finite ? yaw.deepCopy() : JInt.of(0));
  position.addInt('pitch', 0);
  definition.add('position', position);
  definition.add(
      'migration',
      JObject()
        ..addString('importId', importId)
        ..addString('source', 'Shopkeepers')
        ..addInt('shopkeeper', number));
  final JObject modules = JObject();
  final JObject review = object.deepCopy();
  review.remove('type');
  final JObject? villager = entity == 'minecraft:villager' ? _villager(review, report) : null;
  modules.add(_shopModule, _module(number, shopId, villager));
  if (review.isNotEmpty) {
    modules.add('shopkeepers:review', review);
    for (final String field in review.keys) {
      report.field('/object/${pointerKey(field)}', _review, "mob settings are kept in the NPC's shopkeepers:review section");
    }
  }
  definition.add('modules', modules);
  report.note("a new $entity NPC stands at the shopkeeper's place");
  return definition;
}

final RegExp _profession = RegExp(r'^[a-z0-9_.-]+:[a-z0-9_/.-]+$');

/// `ShopkeepersImporter.villager`: a villager shopkeeper's profession and level, taken out of the review section.
JObject? _villager(JObject review, _Report report) {
  final JObject villager = JObject();
  final String? raw = _string(review, 'profession');
  if (raw != null) {
    final String lowered = javaLower(javaTrim(raw));
    final String profession = lowered.contains(':') ? lowered : 'minecraft:$lowered';
    if (_profession.hasMatch(profession)) {
      villager.addString('profession', profession);
      review.remove('profession');
      report.field('/object/profession', _converted);
    }
  }
  final int? level = shopkeepersInteger(review.get('villagerLevel'));
  if (level != null && level >= 1 && level <= 5) {
    villager.addInt('level', level);
    review.remove('villagerLevel');
    report.field('/object/villagerLevel', _converted);
  }
  return villager.isEmpty ? null : villager;
}

/// `ShopkeepersImporter.module`: the `animus:shop` section an imported binding writes.
JObject _module(int number, String shopId, [JObject? villager]) {
  final JObject module = JObject()
    ..addString('shop', shopId)
    ..addString('openOn', 'right');
  if (villager != null) module.add('villager', villager);
  return module
    ..add(
        'imported',
        JObject()
          ..addString('source', 'Shopkeepers')
          ..addInt('shopkeeper', number));
}

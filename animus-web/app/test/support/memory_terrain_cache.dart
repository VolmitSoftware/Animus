import 'package:animus_editor/services/terrain/terrain_client.dart';

/// A cache that lasts as long as the test.
final class MemoryTerrainCache implements TerrainCache {
  final Map<String, String> entries = <String, String>{};

  @override
  Future<String?> read(String key) async => entries[key];

  @override
  Future<void> write(String key, String text) async => entries[key] = text;
}

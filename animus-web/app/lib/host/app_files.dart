import 'dart:convert';
import 'dart:typed_data';

/// The files that ship with the editor, by their path below the page. Every
/// call throws an [AppFileFailure] when the file could not be read.
abstract class AppFiles {
  const AppFiles();

  Future<Uint8List> read(String path);

  Future<String> text(String path) async => utf8.decode(await read(path));

  Future<Object?> json(String path) async => jsonDecode(await text(path));
}

/// Why a file of the editor could not be read.
final class AppFileFailure implements Exception {
  const AppFileFailure(this.path, {required this.missing});

  final String path;

  /// True when the site does not have the file, false when it did not arrive.
  final bool missing;

  @override
  String toString() => missing ? 'Missing from this site: $path' : 'Did not download: $path';
}

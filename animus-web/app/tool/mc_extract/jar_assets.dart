/// Reads the client jar as a plain zip. Classes are never loaded.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:animus_editor/logic/zip.dart';

final class JarAssets {
  JarAssets._(this._byPath);

  factory JarAssets.fromBytes(Uint8List bytes) => JarAssets._(readZip(bytes));

  factory JarAssets.fromFile(File file) =>
      JarAssets.fromBytes(file.readAsBytesSync());

  final Map<String, Uint8List> _byPath;

  Uint8List? bytes(String path) => _byPath[path];

  String? text(String path) {
    final Uint8List? raw = bytes(path);
    return raw == null ? null : utf8.decode(raw);
  }

  /// Every entry path starting with [prefix] and ending with [suffix], sorted.
  Iterable<String> paths(String prefix, String suffix) {
    final List<String> found = <String>[
      for (final String path in _byPath.keys)
        if (path.startsWith(prefix) && path.endsWith(suffix)) path,
    ]..sort();
    return found;
  }
}

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:arcane_ui/arcane_ui.dart' show PageFile;

/// A picked file that cannot be read any more: it was moved or changed after
/// it was picked, or another program holds it.
final class FileUnreadable implements Exception {
  const FileUnreadable(this.name, this.cause);

  final String name;
  final Object cause;

  @override
  String toString() => '$name could not be read (${'$cause'.split(':').first}). Pick it again.';
}

extension PickedContent on PageFile {
  /// Everything in the file. Throws [FileUnreadable].
  Future<Uint8List> content() async {
    try {
      return await read();
    } on Object catch (cause) {
      throw FileUnreadable(name, cause);
    }
  }

  /// The file as text. Throws [FileUnreadable].
  Future<String> text() async => utf8.decode(await content(), allowMalformed: true);
}

/// How many files are read at once.
const int _together = 32;

/// A folder that somebody picked or dropped.
final class PickedFolder {
  const PickedFolder(this.name, this.files, this.skipped);

  /// Reads what an Animus folder needs of [files]. [onRead] hears how many
  /// were read so far.
  static Future<PickedFolder> read(List<PageFile> files, {void Function(int read)? onRead}) async {
    final Map<String, Uint8List> contents = <String, Uint8List>{};
    final List<PageFile> wanted = <PageFile>[for (final PageFile file in files) if (folderFileIsRead(file.path)) file];
    for (int start = 0; start < wanted.length; start += _together) {
      final List<PageFile> part = wanted.sublist(start, min(start + _together, wanted.length));
      final List<Uint8List> read = await Future.wait(<Future<Uint8List>>[for (final PageFile file in part) file.content()]);
      for (int index = 0; index < part.length; index++) {
        contents[part[index].path] = read[index];
      }
      onRead?.call(contents.length);
    }
    final String first = files.firstOrNull?.path ?? '';
    return PickedFolder(
      first.contains('/') ? first.substring(0, first.indexOf('/')) : 'Animus',
      contents,
      <String>[for (final PageFile file in files) if (!folderFileIsRead(file.path)) file.path],
    );
  }

  final String name;

  /// The files that were read, by their path from [name] on (`Animus/npcs/baker.json`).
  final Map<String, Uint8List> files;

  /// Paths of the files that no Animus folder needs, which were not read.
  final List<String> skipped;

  /// Every path, the skipped ones without content, so that opening the folder
  /// can say what it left out.
  Map<String, Uint8List> get listing => <String, Uint8List>{...files, for (final String path in skipped) path: Uint8List(0)};
}

/// Whether the file at [path] of a picked folder is read: documents, and the
/// pictures of resource packs and skins. Server folders hold much more.
bool folderFileIsRead(String path) =>
    path.endsWith('.json') || (path.endsWith('.png') && (path.contains('pack/assets/') || path.contains('editor/skins/')));

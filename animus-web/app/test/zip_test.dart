import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:animus_editor/logic/zip.dart';
import 'package:test/test.dart';

/// What the zips in `test/fixtures/zips` hold.
final Map<String, Uint8List> _tree = <String, Uint8List>{
  'Animus/npcs/list.txt': utf8.encode(<String>[for (int i = 0; i < 1500; i++) 'NPC $i stands at ${i * 37 % 1000}\n'].join()),
  'Animus/notes/noise.bin': _noise(2000),
  'Animus/notes/Grüße.txt': utf8.encode('Hallo\n'),
  'Animus/notes/empty.txt': Uint8List(0),
};

Uint8List _noise(int length) {
  int now = 1;
  return Uint8List.fromList(<int>[for (int i = 0; i < length; i++) (now = (now * 1103515245 + 12345) & 0x7fffffff) >> 16 & 255]);
}

Uint8List _file(String name) => File('test/fixtures/zips/$name').readAsBytesSync();

/// The end of the zip that [writeZip] made, 22 bytes without a comment.
ByteData _end(Uint8List zip) => ByteData.sublistView(zip, zip.length - 22);

void main() {
  for (final String name in const <String>['java.zip', 'java-zip64.zip', 'python.zip', 'macos.zip', 'infozip.zip']) {
    test('should read $name', () {
      final Map<String, Uint8List> files = readZip(_file(name))..removeWhere((String path, Uint8List _) => path.startsWith('__MACOSX/'));
      expect(files, _tree);
    });
  }

  test('should leave out folders and links', () {
    expect(readZip(_file('infozip.zip')).keys, isNot(contains('Animus/npcs/link.txt')));
    expect(readZip(_file('infozip.zip')).keys, everyElement(isNot(endsWith('/'))));
  });

  test('should read what it writes, and so does another program', () async {
    final Uint8List zip = writeZip(_tree, modified: DateTime(2026, 5, 1, 10, 20, 30));
    expect(readZip(zip), _tree);
    final Directory folder = Directory.systemTemp.createTempSync('zip');
    addTearDown(() => folder.deleteSync(recursive: true));
    File('${folder.path}/it.zip').writeAsBytesSync(zip);
    final ProcessResult unzipped = await Process.run('unzip', <String>['-q', 'it.zip', '-d', 'out'], workingDirectory: folder.path);
    expect(unzipped.exitCode, 0, reason: '${unzipped.stderr}');
    final File list = File('${folder.path}/out/Animus/npcs/list.txt');
    expect(list.readAsBytesSync(), _tree['Animus/npcs/list.txt']);
    expect(list.lastModifiedSync(), DateTime(2026, 5, 1, 10, 20, 30));
    expect(list.statSync().modeString(), 'rw-r--r--');
  }, testOn: 'mac-os || linux');

  test('should unpack every kind of block at every level', () {
    final Random random = Random(4);
    for (int round = 0; round < 60; round++) {
      final int letters = 1 + random.nextInt(255), length = random.nextInt(round < 50 ? 4000 : 200000);
      final Uint8List data = Uint8List(length);
      for (int at = 0; at < length; at++) {
        // Runs from further back, for long matches over the whole window.
        data[at] = at > 40000 && random.nextInt(8) > 0 ? data[at - 32768] : random.nextInt(letters);
      }
      for (final int strategy in const <int>[ZLibOption.strategyDefault, ZLibOption.strategyFixed, ZLibOption.strategyHuffmanOnly, ZLibOption.strategyRle]) {
        final List<int> packed = ZLibEncoder(raw: true, level: random.nextInt(10), strategy: strategy).convert(data);
        expect(inflate(Uint8List.fromList(packed), length), data, reason: 'round $round, strategy $strategy');
      }
    }
  });

  test('should refuse what is no zip', () {
    for (final Uint8List bytes in <Uint8List>[Uint8List(0), _noise(3000), utf8.encode('{"schemaVersion": 2}'), _file('java.zip').sublist(0, 9000)]) {
      expect(() => readZip(bytes), throwsFormatException);
    }
  });

  test('should refuse broken files and not hang or run out of memory', () {
    final Uint8List good = _file('java.zip');
    final Random random = Random(7);
    for (int round = 0; round < 3000; round++) {
      final Uint8List broken = Uint8List.fromList(good);
      for (int i = 0; i <= random.nextInt(3); i++) {
        broken[random.nextInt(broken.length)] = random.nextInt(256);
      }
      try {
        expect(readZip(broken).length, lessThanOrEqualTo(7));
      } on FormatException {
        // As it should.
      }
    }
  });

  test('should refuse a file that says it is larger than it can be', () {
    final Uint8List zip = writeZip(<String, Uint8List>{'a.json': utf8.encode('{}')});
    final ByteData list = ByteData.sublistView(zip, _end(zip).getUint32(16, Endian.little));
    list
      ..setUint16(10, 8, Endian.little)
      ..setUint32(24, 0x7fffffff, Endian.little);
    expect(() => readZip(zip), throwsFormatException);
  });

  test('should refuse files that lie on top of each other', () {
    final Uint8List data = _noise(5000), one = writeZip(<String, Uint8List>{'a.bin': data});
    final int from = _end(one).getUint32(16, Endian.little);
    final Uint8List entry = one.sublist(from, one.length - 22);
    final Uint8List zip = Uint8List.fromList(<int>[...one.sublist(0, from), for (int i = 0; i < 100; i++) ...entry, ...one.sublist(one.length - 22)]);
    _end(zip)
      ..setUint16(8, 100, Endian.little)
      ..setUint16(10, 100, Endian.little)
      ..setUint32(12, entry.length * 100, Endian.little);
    expect(() => readZip(zip), throwsFormatException);
  });
}

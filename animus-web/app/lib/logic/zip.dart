/// Reads zips with stored and deflated files, and writes stored ones.
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

const int _file = 0x04034b50, _entry = 0x02014b50, _end = 0x06054b50, _end64 = 0x06064b50, _locator64 = 0x07064b50;
const int _full = 0xffffffff;

/// Deflate cannot make more than this of one byte.
const int _mostOfOne = 1032;

/// The files in the zip [bytes] by their paths, without folders and links.
/// Throws a [FormatException] for one that cannot be read.
Map<String, Uint8List> readZip(Uint8List bytes) {
  final _Bytes zip = _Bytes(bytes);
  final Map<String, Uint8List> files = <String, Uint8List>{};
  final ({int count, int from}) list = _listOf(zip);
  int at = list.from, read = 0;
  for (int i = 0; i < list.count; i++) {
    if (zip.u32(at) != _entry) throw const FormatException('The list of files is broken');
    final int name = zip.u16(at + 28), extra = zip.u16(at + 30), next = at + 46 + name + extra + zip.u16(at + 32);
    final String path = _pathOf(zip.part(at + 46, name));
    final (int packed, int size, int from) = _placeOf(zip, at, at + 46 + name, extra);
    final bool link = zip.u16(at + 4) >> 8 == 3 && zip.u32(at + 38) >>> 28 == 0xa;
    if (!path.endsWith('/') && !link) {
      // Files on top of each other would unpack to far more than the zip holds.
      if ((read += packed) > bytes.length) throw const FormatException('Files share their bytes');
      if (zip.u16(at + 8) & 1 != 0) throw FormatException('$path has a password');
      if (zip.u32(from) != _file) throw FormatException('$path is not where the list says');
      final Uint8List data = zip.part(from + 30 + zip.u16(from + 26) + zip.u16(from + 28), packed);
      final Uint8List content = switch (zip.u16(at + 10)) {
        0 when packed == size => Uint8List.fromList(data),
        8 => inflate(data, size),
        _ => throw FormatException('$path is packed in a way that is not read here'),
      };
      if (_crc(content) != zip.u32(at + 16)) throw FormatException('$path is damaged');
      files[path] = content;
    }
    at = next;
  }
  return files;
}

/// A zip of [files] as they are, in their order, each stamped with [modified].
Uint8List writeZip(Map<String, Uint8List> files, {DateTime? modified}) {
  final DateTime now = modified ?? DateTime.now();
  final int time = now.hour << 11 | now.minute << 5 | now.second >> 1, day = (now.year - 1980) << 9 | now.month << 5 | now.day;
  final List<(Uint8List, Uint8List)> all = <(Uint8List, Uint8List)>[
    for (final MapEntry<String, Uint8List> each in files.entries) (utf8.encode(each.key), each.value),
  ];
  RangeError.checkValueInInterval(all.length, 0, 0xffff, 'files');
  int list = 0, length = 22;
  for (final (Uint8List path, Uint8List content) in all) {
    list += 30 + path.length + content.length;
    length += 76 + 2 * path.length + content.length;
  }
  final Uint8List out = Uint8List(length);
  final ByteData data = ByteData.sublistView(out);
  void u16(int at, int value) => data.setUint16(at, value, Endian.little);
  void u32(int at, int value) => data.setUint32(at, value, Endian.little);
  // What a file and its entry in the list have in common.
  void facts(int at, int path, Uint8List content, int crc) {
    u16(at, 20);
    u16(at + 2, 0x800); // The path is UTF-8.
    u16(at + 6, time);
    u16(at + 8, day);
    u32(at + 10, crc);
    u32(at + 14, content.length);
    u32(at + 18, content.length);
    u16(at + 22, path);
  }

  final int begin = list;
  int at = 0;
  for (final (Uint8List path, Uint8List content) in all) {
    final int crc = _crc(content);
    u32(at, _file);
    facts(at + 4, path.length, content, crc);
    out.setAll(at + 30, path);
    out.setAll(at + 30 + path.length, content);
    u32(list, _entry);
    u16(list + 4, 3 << 8 | 20);
    facts(list + 6, path.length, content, crc);
    u32(list + 38, 0x81a4 << 16); // A file that its owner writes and all read.
    u32(list + 42, at);
    out.setAll(list + 46, path);
    at += 30 + path.length + content.length;
    list += 46 + path.length;
  }
  u32(list, _end);
  u16(list + 8, all.length);
  u16(list + 10, all.length);
  u32(list + 12, list - begin);
  u32(list + 16, begin);
  return out;
}

/// Bytes in the order of a zip, which never reads past its end.
final class _Bytes {
  _Bytes(this.all) : _data = ByteData.sublistView(all);

  final Uint8List all;
  final ByteData _data;

  int get length => all.length;

  int _within(int at, int count) => at >= 0 && count >= 0 && at + count <= length ? at : throw const FormatException('The zip is cut off');

  int u16(int at) => _data.getUint16(_within(at, 2), Endian.little);
  int u32(int at) => _data.getUint32(_within(at, 4), Endian.little);
  int u64(int at) => u32(at) + u32(at + 4) * 0x100000000;
  Uint8List part(int at, int count) => Uint8List.sublistView(all, _within(at, count), at + count);
}

/// Where the list of files begins, and how many it has.
({int count, int from}) _listOf(_Bytes zip) {
  for (int at = zip.length - 22; at >= math.max(0, zip.length - 22 - 0xffff); at--) {
    if (zip.u32(at) != _end) continue;
    final int count = zip.u16(at + 10), size = zip.u32(at + 12), from = zip.u32(at + 16);
    if ((count == 0xffff || size == _full || from == _full) && at >= 20 && zip.u32(at - 20) == _locator64) {
      final int far = zip.u64(at - 12);
      if (zip.u32(far) == _end64) return (count: zip.u64(far + 32), from: zip.u64(far + 48));
    }
    // A comment can hold the same four letters.
    if (from + size <= at && at + 22 + zip.u16(at + 20) <= zip.length) return (count: count, from: from);
  }
  throw const FormatException('Not a zip');
}

/// The packed and the whole size of the file listed at [entry], and where it
/// is. Large ones have them among the [length] bytes at [extra].
(int, int, int) _placeOf(_Bytes zip, int entry, int extra, int length) {
  int packed = zip.u32(entry + 20), size = zip.u32(entry + 24), from = zip.u32(entry + 42);
  for (int at = extra; at + 4 <= extra + length; at += 4 + zip.u16(at + 2)) {
    if (zip.u16(at) != 1) continue;
    int field = at + 4;
    int whole(int value) => value == _full ? zip.u64((field += 8) - 8) : value;
    size = whole(size);
    packed = whole(packed);
    from = whole(from);
    break;
  }
  return (packed, size, from);
}

/// Old programs write paths in the letters of their own country.
String _pathOf(Uint8List path) {
  try {
    return utf8.decode(path);
  } on FormatException {
    return latin1.decode(path);
  }
}

final Uint32List _crcs = () {
  final Uint32List table = Uint32List(256);
  for (int byte = 0; byte < 256; byte++) {
    int value = byte;
    for (int bit = 0; bit < 8; bit++) {
      value = value & 1 == 0 ? value >>> 1 : value >>> 1 ^ 0xedb88320;
    }
    table[byte] = value;
  }
  return table;
}();

int _crc(Uint8List bytes) {
  final Uint32List table = _crcs;
  int crc = _full;
  for (int at = 0; at < bytes.length; at++) {
    crc = table[(crc ^ bytes[at]) & 255] ^ crc >>> 8;
  }
  return crc ^ _full;
}

const List<int> _lengths = <int>[3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258];
const List<int> _distances = <int>[
  1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577, //
];

/// The order in which a block tells the lengths of the codes for its codes.
const List<int> _order = <int>[16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15];

/// Each symbol with its code, by the bits that come next: the symbol times 16
/// plus the length of the code, and 0 where there is none.
final class _Codes {
  _Codes(List<int> lengths) : bits = lengths.fold(0, math.max) {
    final List<int> next = List<int>.filled(17, 0);
    for (final int length in lengths) {
      if (length > 0) next[length + 1]++;
    }
    for (int length = 2; length <= bits + 1; length++) {
      next[length] = next[length] + next[length - 1] << 1;
    }
    if (next[bits + 1] > 2 << bits) throw const FormatException('Too many codes');
    for (int symbol = 0; symbol < lengths.length; symbol++) {
      final int length = lengths[symbol];
      if (length == 0) continue;
      // Codes come with their first bit first, so they are turned around.
      int code = next[length]++, turned = 0;
      for (int bit = 0; bit < length; bit++, code >>= 1) {
        turned = turned << 1 | code & 1;
      }
      for (int at = turned; at < table.length; at += 1 << length) {
        table[at] = symbol << 4 | length;
      }
    }
  }

  final int bits;
  late final Uint16List table = Uint16List(1 << bits);

  static final _Codes fixedSymbols = _Codes(<int>[
    for (int symbol = 0; symbol < 288; symbol++)
      symbol < 144
          ? 8
          : symbol < 256
          ? 9
          : symbol < 280
          ? 7
          : 8,
  ]);
  static final _Codes fixedDistances = _Codes(List<int>.filled(30, 5));
}

/// The [size] bytes that the deflated [packed] holds.
Uint8List inflate(Uint8List packed, int size) {
  if (size > (packed.length + 1) * _mostOfOne) throw const FormatException('Says it is larger than it can be');
  return _Inflate(packed, Uint8List(size)).run();
}

final class _Inflate {
  _Inflate(this._in, this._out);

  final Uint8List _in, _out;
  int _at = 0, _to = 0;

  /// Bits that are read but not used, and how many.
  int _held = 0, _count = 0;

  Uint8List run() {
    // Not do-while: dart2js 3.13 drops the code after one that ends in a switch
    // whose last case throws.
    bool last = false;
    while (!last) {
      last = _bits(1) == 1;
      switch (_bits(2)) {
        case 0:
          _stored();
        case 1:
          _block(_Codes.fixedSymbols, _Codes.fixedDistances);
        case 2:
          final (_Codes symbols, _Codes distances) = _codes();
          _block(symbols, distances);
        case _:
          throw const FormatException('No such block');
      }
    }
    return _to == _out.length ? _out : throw const FormatException('Smaller than it says');
  }

  int _bits(int count) {
    while (_count < count) {
      if (_at >= _in.length) throw const FormatException('Cut off');
      _held |= _in[_at++] << _count;
      _count += 8;
    }
    final int bits = _held & (1 << count) - 1;
    _held >>= count;
    _count -= count;
    return bits;
  }

  int _symbol(_Codes codes) {
    // The last code may have fewer bits after it than the longest one needs.
    while (_count < codes.bits && _at < _in.length) {
      _held |= _in[_at++] << _count;
      _count += 8;
    }
    final int found = codes.table[_held & (1 << codes.bits) - 1], length = found & 15;
    if (length == 0 || length > _count) throw const FormatException('No such code');
    _held >>= length;
    _count -= length;
    return found >> 4;
  }

  void _stored() {
    _held >>= _count & 7;
    _count -= _count & 7;
    final int length = _bits(16);
    if (_bits(16) != length ^ 0xffff) throw const FormatException('A block of no length');
    // Whole bytes that are held already come first.
    _at -= _count >> 3;
    _held = _count = 0;
    if (_at + length > _in.length || _to + length > _out.length) throw const FormatException('Cut off');
    _out.setRange(_to, _to += length, _in, _at);
    _at += length;
  }

  (_Codes, _Codes) _codes() {
    final int symbols = _bits(5) + 257, distances = _bits(5) + 1, told = _bits(4) + 4;
    final List<int> own = List<int>.filled(19, 0);
    for (int i = 0; i < told; i++) {
      own[_order[i]] = _bits(3);
    }
    final _Codes codes = _Codes(own);
    final List<int> lengths = <int>[];
    while (lengths.length < symbols + distances) {
      final int symbol = _symbol(codes);
      if (symbol == 16 && lengths.isEmpty) throw const FormatException('Nothing to repeat');
      final (int length, int times) = switch (symbol) {
        16 => (lengths.last, 3 + _bits(2)),
        17 => (0, 3 + _bits(3)),
        18 => (0, 11 + _bits(7)),
        _ => (symbol, 1),
      };
      for (int i = 0; i < times; i++) {
        lengths.add(length);
      }
    }
    if (lengths.length > symbols + distances) throw const FormatException('Too many codes');
    return (_Codes(lengths.sublist(0, symbols)), _Codes(lengths.sublist(symbols)));
  }

  void _block(_Codes symbols, _Codes distances) {
    while (true) {
      final int symbol = _symbol(symbols);
      if (symbol == 256) return;
      if (symbol < 256) {
        if (_to >= _out.length) throw const FormatException('Larger than it says');
        _out[_to++] = symbol;
        continue;
      }
      if (symbol > 285) throw const FormatException('No such length');
      final int kind = symbol - 257, length = _lengths[kind] + _bits(kind < 8 || kind == 28 ? 0 : (kind >> 2) - 1);
      final int far = _symbol(distances);
      if (far > 29) throw const FormatException('No such distance');
      final int distance = _distances[far] + _bits(far < 4 ? 0 : (far >> 1) - 1);
      if (distance > _to || _to + length > _out.length) throw const FormatException('Repeats what is not there');
      for (int i = 0; i < length; i++, _to++) {
        _out[_to] = _out[_to - distance];
      }
    }
  }
}

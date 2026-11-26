import 'dart:convert';
import 'dart:typed_data';

/// Minimal pure-Dart reader for legacy Excel 97-2003 (.xls, BIFF8) files.
///
/// Supports what exports from the old app use (and a bit more): OLE2
/// container, shared strings (with CONTINUE records), LABELSST, LABEL,
/// NUMBER, RK and MULRK cells. Every cell is returned as a [String].
/// Formulas, styles and dates-as-numbers are not interpreted.
class XlsFormatException implements Exception {
  XlsFormatException(this.message);
  final String message;
  @override
  String toString() => 'XlsFormatException: $message';
}

class XlsSheet {
  XlsSheet(this.name, this.rows);
  final String name;

  /// Dense rows; missing cells are empty strings.
  final List<List<String>> rows;
}

class XlsReader {
  /// Parses [bytes] and returns the sheets in workbook order.
  static List<XlsSheet> read(Uint8List bytes) {
    final workbook = _Ole2(bytes).readStream(const ['Workbook', 'Book']);
    return _Biff(workbook).parse();
  }
}

// ---------------------------------------------------------------------------
// OLE2 compound file
// ---------------------------------------------------------------------------

class _Ole2 {
  _Ole2(this.data) {
    if (data.length < 512 ||
        !_matches(const [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1])) {
      throw XlsFormatException('Not an Excel 97-2003 (.xls) file.');
    }
    _bd = ByteData.sublistView(data);
    _sectorSize = 1 << _bd.getUint16(0x1E, Endian.little);
    _miniSectorSize = 1 << _bd.getUint16(0x20, Endian.little);
    _miniCutoff = _bd.getUint32(0x38, Endian.little);
    _loadFat();
    _loadDirectory();
  }

  final Uint8List data;
  late final ByteData _bd;
  late final int _sectorSize;
  late final int _miniSectorSize;
  late final int _miniCutoff;
  late List<int> _fat;
  List<int> _miniFat = const [];
  final List<_DirEntry> _entries = [];
  Uint8List? _miniStream;

  static const int _endOfChain = 0xFFFFFFFE;

  bool _matches(List<int> sig) {
    for (var i = 0; i < sig.length; i++) {
      if (data[i] != sig[i]) return false;
    }
    return true;
  }

  int _sectorOffset(int id) => (id + 1) * _sectorSize;

  Uint8List _readSector(int id) {
    final start = _sectorOffset(id);
    if (start < 0 || start + _sectorSize > data.length) {
      // Final sector may be short in truncated files; pad with zeros.
      final out = Uint8List(_sectorSize);
      if (start < data.length) {
        out.setRange(0, data.length - start, data, start);
      }
      return out;
    }
    return Uint8List.sublistView(data, start, start + _sectorSize);
  }

  List<int> _chain(int start, List<int> table) {
    final chain = <int>[];
    var id = start;
    while (id != _endOfChain && id < table.length && chain.length <= table.length) {
      chain.add(id);
      id = table[id];
    }
    return chain;
  }

  void _loadFat() {
    final fatSectorIds = <int>[];
    for (var i = 0; i < 109; i++) {
      final id = _bd.getUint32(0x4C + i * 4, Endian.little);
      if (id < 0xFFFFFFFA) fatSectorIds.add(id);
    }
    var difat = _bd.getUint32(0x44, Endian.little);
    final perSector = _sectorSize ~/ 4 - 1;
    var guard = 0;
    while (difat < 0xFFFFFFFA && guard++ < 10000) {
      final s = ByteData.sublistView(_readSector(difat));
      for (var i = 0; i < perSector; i++) {
        final id = s.getUint32(i * 4, Endian.little);
        if (id < 0xFFFFFFFA) fatSectorIds.add(id);
      }
      difat = s.getUint32(perSector * 4, Endian.little);
    }
    _fat = _readIntTable(fatSectorIds);
  }

  List<int> _readIntTable(List<int> sectorIds) {
    final out = <int>[];
    for (final id in sectorIds) {
      final s = ByteData.sublistView(_readSector(id));
      for (var i = 0; i < _sectorSize ~/ 4; i++) {
        out.add(s.getUint32(i * 4, Endian.little));
      }
    }
    return out;
  }

  Uint8List _readChain(int start, {int? size}) {
    final ids = _chain(start, _fat);
    final out = Uint8List(ids.length * _sectorSize);
    for (var i = 0; i < ids.length; i++) {
      out.setRange(i * _sectorSize, (i + 1) * _sectorSize, _readSector(ids[i]));
    }
    if (size != null && size < out.length) {
      return Uint8List.sublistView(out, 0, size);
    }
    return out;
  }

  void _loadDirectory() {
    final dir = _readChain(_bd.getUint32(0x30, Endian.little));
    final d = ByteData.sublistView(dir);
    for (var off = 0; off + 128 <= dir.length; off += 128) {
      final nameLen = d.getUint16(off + 0x40, Endian.little);
      final type = dir[off + 0x42];
      if (type == 0 || nameLen < 2) continue;
      final nameBytes = Uint8List.sublistView(dir, off, off + nameLen - 2);
      final name = String.fromCharCodes(Uint16List.view(
          Uint8List.fromList(nameBytes).buffer, 0, nameBytes.length ~/ 2));
      _entries.add(_DirEntry(
        name: name,
        type: type,
        start: d.getUint32(off + 0x74, Endian.little),
        size: d.getUint32(off + 0x78, Endian.little),
      ));
    }
    final miniFatStart = _bd.getUint32(0x3C, Endian.little);
    if (miniFatStart < 0xFFFFFFFA) {
      _miniFat = _readIntTable(_chain(miniFatStart, _fat));
    }
  }

  Uint8List readStream(List<String> names) {
    final entry = _entries.firstWhere(
      (e) => e.type == 2 && names.contains(e.name),
      orElse: () => throw XlsFormatException(
          'No "Workbook" stream found. Is this really an .xls file?'),
    );
    if (entry.size < _miniCutoff) return _readMini(entry);
    return _readChain(entry.start, size: entry.size);
  }

  Uint8List _readMini(_DirEntry e) {
    if (_miniStream == null) {
      final root = _entries.firstWhere((x) => x.type == 5);
      _miniStream = _readChain(root.start, size: root.size);
    }
    final ids = _chain(e.start, _miniFat);
    final out = BytesBuilder();
    for (final id in ids) {
      final off = id * _miniSectorSize;
      out.add(Uint8List.sublistView(_miniStream!, off, off + _miniSectorSize));
    }
    final all = out.toBytes();
    return Uint8List.sublistView(all, 0, e.size < all.length ? e.size : all.length);
  }
}

class _DirEntry {
  _DirEntry({required this.name, required this.type, required this.start, required this.size});
  final String name;
  final int type;
  final int start;
  final int size;
}

// ---------------------------------------------------------------------------
// BIFF8 records
// ---------------------------------------------------------------------------

class _Record {
  _Record(this.id, this.data);
  final int id;
  final Uint8List data;
}

class _Biff {
  _Biff(this.stream);
  final Uint8List stream;

  static const _bof = 0x0809;
  static const _eof = 0x000A;
  static const _boundSheet = 0x0085;
  static const _sst = 0x00FC;
  static const _continue = 0x003C;
  static const _labelSst = 0x00FD;
  static const _label = 0x0204;
  static const _number = 0x0203;
  static const _rk = 0x027E;
  static const _mulRk = 0x00BD;

  List<_Record> _records() {
    final out = <_Record>[];
    final bd = ByteData.sublistView(stream);
    var pos = 0;
    while (pos + 4 <= stream.length) {
      final id = bd.getUint16(pos, Endian.little);
      final len = bd.getUint16(pos + 2, Endian.little);
      pos += 4;
      if (pos + len > stream.length) break;
      out.add(_Record(id, Uint8List.sublistView(stream, pos, pos + len)));
      pos += len;
    }
    return out;
  }

  List<XlsSheet> parse() {
    final records = _records();
    final sheetNames = <String>[];
    final strings = <String>[];
    final sheetCells = <Map<int, Map<int, String>>>[];

    var inGlobals = true;
    Map<int, Map<int, String>>? current;

    void put(int row, int col, String v) {
      current?.putIfAbsent(row, () => {})[col] = v;
    }

    for (var i = 0; i < records.length; i++) {
      final r = records[i];
      final bd = ByteData.sublistView(r.data);
      switch (r.id) {
        case _bof:
          final type = r.data.length >= 4 ? bd.getUint16(2, Endian.little) : 0;
          if (type == 0x0010) {
            inGlobals = false;
            current = {};
            sheetCells.add(current);
          } else if (type != 0x0005) {
            // Chart / macro sheet: skip its cells.
            inGlobals = false;
            current = null;
          }
          break;
        case _eof:
          if (!inGlobals) current = null;
          break;
        case _boundSheet:
          if (inGlobals) sheetNames.add(_readBoundSheetName(r.data));
          break;
        case _sst:
          if (inGlobals) {
            final chunks = <Uint8List>[r.data];
            while (i + 1 < records.length && records[i + 1].id == _continue) {
              chunks.add(records[++i].data);
            }
            strings.addAll(_readSst(chunks));
          }
          break;
        case _labelSst:
          if (current != null && r.data.length >= 10) {
            final idx = bd.getUint32(6, Endian.little);
            put(bd.getUint16(0, Endian.little), bd.getUint16(2, Endian.little),
                idx < strings.length ? strings[idx] : '');
          }
          break;
        case _label:
          if (current != null && r.data.length >= 8) {
            final len = bd.getUint16(6, Endian.little);
            put(bd.getUint16(0, Endian.little), bd.getUint16(2, Endian.little),
                _readPlainString(r.data, 8, len));
          }
          break;
        case _number:
          if (current != null && r.data.length >= 14) {
            put(bd.getUint16(0, Endian.little), bd.getUint16(2, Endian.little),
                _formatNumber(bd.getFloat64(6, Endian.little)));
          }
          break;
        case _rk:
          if (current != null && r.data.length >= 10) {
            put(bd.getUint16(0, Endian.little), bd.getUint16(2, Endian.little),
                _formatNumber(_decodeRk(bd.getUint32(6, Endian.little))));
          }
          break;
        case _mulRk:
          if (current != null && r.data.length >= 6) {
            final row = bd.getUint16(0, Endian.little);
            final first = bd.getUint16(2, Endian.little);
            final n = (r.data.length - 6) ~/ 6;
            for (var k = 0; k < n; k++) {
              final rk = bd.getUint32(4 + k * 6 + 2, Endian.little);
              put(row, first + k, _formatNumber(_decodeRk(rk)));
            }
          }
          break;
      }
    }

    final sheets = <XlsSheet>[];
    for (var s = 0; s < sheetCells.length; s++) {
      final cells = sheetCells[s];
      var maxRow = -1;
      var maxCol = -1;
      cells.forEach((r, cols) {
        if (r > maxRow) maxRow = r;
        for (final c in cols.keys) {
          if (c > maxCol) maxCol = c;
        }
      });
      final rows = List.generate(
        maxRow + 1,
        (r) => List.generate(maxCol + 1, (c) => cells[r]?[c] ?? ''),
      );
      sheets.add(XlsSheet(s < sheetNames.length ? sheetNames[s] : 'Sheet${s + 1}', rows));
    }
    if (sheets.isEmpty) throw XlsFormatException('The workbook has no sheets.');
    return sheets;
  }

  static String _readBoundSheetName(Uint8List d) {
    // pos(4) state(1) type(1) cch(1) flags(1) chars
    final cch = d[6];
    final wide = (d[7] & 1) != 0;
    return _decode(d, 8, cch, wide);
  }

  static String _readPlainString(Uint8List d, int off, int cch) {
    final wide = (d[off] & 1) != 0;
    return _decode(d, off + 1, cch, wide);
  }

  static String _decode(Uint8List d, int off, int cch, bool wide) {
    final byteLen = wide ? cch * 2 : cch;
    if (off + byteLen > d.length) return '';
    final bytes = Uint8List.sublistView(d, off, off + byteLen);
    if (!wide) return latin1.decode(bytes);
    return String.fromCharCodes(Uint16List.view(Uint8List.fromList(bytes).buffer));
  }

  static double _decodeRk(int rk) {
    final div100 = (rk & 1) != 0;
    final isInt = (rk & 2) != 0;
    double v;
    if (isInt) {
      var n = rk >> 2;
      if (n & 0x20000000 != 0) n -= 0x40000000; // sign-extend 30-bit value
      v = n.toDouble();
    } else {
      final b = ByteData(8)..setUint32(4, rk & 0xFFFFFFFC, Endian.little);
      v = b.getFloat64(0, Endian.little);
    }
    return div100 ? v / 100 : v;
  }

  static String _formatNumber(double v) {
    if (v == v.truncateToDouble() && v.abs() < 1e15) return v.toInt().toString();
    return v.toString();
  }

  /// Reads the shared string table, which may be split over CONTINUE chunks.
  static List<String> _readSst(List<Uint8List> chunks) {
    final r = _ChunkReader(chunks);
    r.skip(4); // total string count
    final unique = r.u32();
    final out = <String>[];
    for (var i = 0; i < unique && !r.atEnd; i++) {
      final cch = r.u16();
      final flags = r.u8();
      final wide = (flags & 1) != 0;
      final hasExt = (flags & 4) != 0;
      final hasRich = (flags & 8) != 0;
      final runs = hasRich ? r.u16() : 0;
      final extLen = hasExt ? r.u32() : 0;
      out.add(r.readChars(cch, wide));
      r.skip(runs * 4 + extLen);
    }
    return out;
  }
}

/// Sequential reader across SST + CONTINUE chunks. When character data spans a
/// chunk boundary, the new chunk starts with a fresh "wide" flag byte.
class _ChunkReader {
  _ChunkReader(this.chunks);
  final List<Uint8List> chunks;
  int _c = 0;
  int _p = 0;

  bool get atEnd {
    _normalize();
    return _c >= chunks.length;
  }

  void _normalize() {
    while (_c < chunks.length && _p >= chunks[_c].length) {
      _c++;
      _p = 0;
    }
  }

  int u8() {
    _normalize();
    if (_c >= chunks.length) return 0;
    return chunks[_c][_p++];
  }

  int u16() => u8() | (u8() << 8);
  int u32() => u16() | (u16() << 16);

  void skip(int n) {
    while (n > 0) {
      _normalize();
      if (_c >= chunks.length) return;
      final take = (chunks[_c].length - _p) < n ? chunks[_c].length - _p : n;
      _p += take;
      n -= take;
    }
  }

  String readChars(int cch, bool wide) {
    final sb = StringBuffer();
    var remaining = cch;
    var isWide = wide;
    while (remaining > 0) {
      if (_c < chunks.length && _p >= chunks[_c].length) {
        // Crossing into a CONTINUE record: first byte is the width flag.
        _c++;
        _p = 0;
        if (_c >= chunks.length) break;
        isWide = (chunks[_c][_p++] & 1) != 0;
      }
      if (_c >= chunks.length) break;
      final chunk = chunks[_c];
      final bytesPer = isWide ? 2 : 1;
      final availChars = (chunk.length - _p) ~/ bytesPer;
      final take = availChars < remaining ? availChars : remaining;
      if (take == 0) {
        _p = chunk.length; // stray byte, force boundary handling
        continue;
      }
      if (isWide) {
        for (var k = 0; k < take; k++) {
          sb.writeCharCode(chunk[_p] | (chunk[_p + 1] << 8));
          _p += 2;
        }
      } else {
        for (var k = 0; k < take; k++) {
          sb.writeCharCode(chunk[_p++]);
        }
      }
      remaining -= take;
    }
    return sb.toString();
  }
}

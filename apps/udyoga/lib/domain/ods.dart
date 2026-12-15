/// Reads the rows of one sheet of an OpenDocument spreadsheet (.ods)
/// without holding it in memory: CQC's monthly HSCA file is a 24 MB zip
/// whose content.xml is over 400 MB once inflated, so the zip entry is
/// inflated and parsed as a stream, a row at a time.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:xml/xml_events.dart';

/// Where content.xml's compressed bytes are in an .ods file.
class _Entry {
  const _Entry(this.start, this.length, this.method);
  final int start, length, method;
}

/// The zip entry [name] in [file], from its central directory.
Future<_Entry> _entry(RandomAccessFile f, String name) async {
  final size = await f.length();
  // The end-of-central-directory record is in the last 64 KiB + 22 bytes.
  final tail = size < 65557 ? size : 65557;
  await f.setPosition(size - tail);
  final end = await f.read(tail);
  var eocd = -1;
  for (var i = end.length - 22; i >= 0; i--) {
    if (end[i] == 0x50 && end[i + 1] == 0x4b && end[i + 2] == 0x05 && end[i + 3] == 0x06) {
      eocd = i;
      break;
    }
  }
  if (eocd < 0) throw const FormatException('not a zip file');
  final e = ByteData.sublistView(end);
  final count = e.getUint16(eocd + 10, Endian.little);
  final cdSize = e.getUint32(eocd + 12, Endian.little);
  final cdStart = e.getUint32(eocd + 16, Endian.little);
  await f.setPosition(cdStart);
  final cd = await f.read(cdSize);
  final d = ByteData.sublistView(cd);
  var at = 0;
  for (var n = 0; n < count && at + 46 <= cd.length; n++) {
    if (d.getUint32(at, Endian.little) != 0x02014b50) break;
    final method = d.getUint16(at + 10, Endian.little);
    final compressed = d.getUint32(at + 20, Endian.little);
    final nameLength = d.getUint16(at + 28, Endian.little);
    final extraLength = d.getUint16(at + 30, Endian.little);
    final commentLength = d.getUint16(at + 32, Endian.little);
    final local = d.getUint32(at + 42, Endian.little);
    final entryName = utf8.decode(cd.sublist(at + 46, at + 46 + nameLength), allowMalformed: true);
    if (entryName == name) {
      await f.setPosition(local);
      final head = await f.read(30);
      final h = ByteData.sublistView(head);
      if (head.length < 30 || h.getUint32(0, Endian.little) != 0x04034b50) {
        throw const FormatException('broken zip entry');
      }
      final start = local + 30 + h.getUint16(26, Endian.little) + h.getUint16(28, Endian.little);
      return _Entry(start, compressed, method);
    }
    at += 46 + nameLength + extraLength + commentLength;
  }
  throw FormatException('no $name in the file');
}

/// The rows of a sheet of the .ods [file], each as its cells' text: the
/// sheet [sheet] names, or the first. Repeated cells are expanded up to
/// [maxColumns]; empty rows are skipped.
Stream<List<String>> odsRows(File file, {bool Function(String name)? sheet, int maxColumns = 512}) async* {
  final f = await file.open();
  final _Entry e;
  try {
    e = await _entry(f, 'content.xml');
  } finally {
    await f.close();
  }
  Stream<List<int>> bytes = file.openRead(e.start, e.start + e.length);
  if (e.method == 8) {
    bytes = bytes.transform(ZLibDecoder(raw: true));
  } else if (e.method != 0) {
    throw FormatException('unsupported zip compression ${e.method}');
  }
  yield* odsRowsFromXml(bytes.transform(utf8.decoder), sheet: sheet, maxColumns: maxColumns);
}

/// The rows of one table in an ODS content.xml stream: the first whose
/// name [sheet] accepts, or the first.
Stream<List<String>> odsRowsFromXml(
  Stream<String> xml, {
  bool Function(String name)? sheet,
  int maxColumns = 512,
}) async* {
  // 0: before the sheet, 1: in it.
  var tables = 0;
  List<String>? row;
  var rowRepeat = 1;
  StringBuffer? cell;
  var cellRepeat = 1;
  var paragraphs = 0;
  // Empty cells waiting for a filled one after them (a row's trailing
  // empty cells are never added).
  var pendingEmpty = 0;

  int repeat(XmlStartElementEvent ev, String name) {
    for (final a in ev.attributes) {
      if (a.name == name) return int.tryParse(a.value) ?? 1;
    }
    return 1;
  }

  void addCell(String text, int times) {
    final r = row;
    if (r == null) return;
    if (text.isEmpty) {
      pendingEmpty += times;
      return;
    }
    for (var i = 0; i < pendingEmpty && r.length < maxColumns; i++) {
      r.add('');
    }
    pendingEmpty = 0;
    for (var i = 0; i < times && r.length < maxColumns; i++) {
      r.add(text);
    }
  }

  await for (final events in xml.transform(XmlEventDecoder())) {
    for (final ev in events) {
      switch (ev) {
        case XmlStartElementEvent(name: 'table:table'):
          final name = ev.attributes.where((a) => a.name == 'table:name').firstOrNull?.value ?? '';
          if (sheet == null || sheet(name)) tables = 1;
        case XmlStartElementEvent(name: 'table:table-row') when tables == 1:
          row = <String>[];
          pendingEmpty = 0;
          rowRepeat = repeat(ev, 'table:number-rows-repeated');
          if (ev.isSelfClosing) row = null;
        case XmlStartElementEvent(name: 'table:table-cell' || 'table:covered-table-cell') when row != null:
          final times = repeat(ev, 'table:number-columns-repeated');
          if (ev.isSelfClosing) {
            addCell('', times);
          } else {
            cell = StringBuffer();
            cellRepeat = times;
            paragraphs = 0;
          }
        case XmlStartElementEvent(name: 'text:p') when cell != null:
          if (paragraphs++ > 0) cell.write('\n');
        case XmlStartElementEvent(name: 'text:s') when cell != null:
          cell.write(' ' * repeat(ev, 'text:c'));
        case XmlStartElementEvent(name: 'text:tab') when cell != null:
          cell.write('\t');
        case XmlStartElementEvent(name: 'text:line-break') when cell != null:
          cell.write('\n');
        case XmlTextEvent() when cell != null:
          cell.write(ev.value);
        case XmlCDATAEvent() when cell != null:
          cell.write(ev.value);
        case XmlEndElementEvent(name: 'table:table-cell' || 'table:covered-table-cell') when cell != null:
          addCell(cell.toString(), cellRepeat);
          cell = null;
        case XmlEndElementEvent(name: 'table:table-row') when row != null:
          final r = row;
          row = null;
          if (r.isNotEmpty) {
            // A repeated row with text is rare; give it at most a few times.
            for (var i = 0; i < (rowRepeat > 1000 ? 1 : rowRepeat); i++) {
              yield r;
            }
          }
        case XmlEndElementEvent(name: 'table:table') when tables == 1:
          return;
        default:
          break;
      }
    }
  }
}

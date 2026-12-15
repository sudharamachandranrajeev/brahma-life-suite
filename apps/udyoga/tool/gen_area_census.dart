// Regenerates assets/area/{ew,sc,ni}.tsv.gz: the census ethnic group counts
// for small areas, local authorities and countries, for the opt-in area
// profile card on job pages (lib/domain/area_profile.dart).
//
//   dart run tool/gen_area_census.dart [--cache DIR]
//
// Sources (all Open Government Licence v3.0 unless noted):
// - ONS Census 2021 TS021 Ethnic group, England and Wales: the Nomis bulk
//   file (MSOAs and countries) and the Nomis API (local authorities as of
//   April 2023, the ones postcodes.io names).
// - House of Commons Library MSOA Names (Open Parliament Licence v3.0).
// - National Records of Scotland, Scotland's Census 2022 UV201 Ethnic group
//   by 2022 data zone. Only that table is read out of the 88 MB zip, with
//   HTTP range requests.
// - Public Health Scotland's Data Zone 2022 lookup (names and council areas).
// - NISRA Census 2021 MS-B01 Ethnic group (13 groups) by Super Data Zone and
//   by Local Government District.
//
// --cache keeps the downloads in DIR so a second run asks nothing again.
// Keep the downloads out of the repo; only the three assets are committed.
//
// Each asset is gzip-compressed, tab-separated UTF-8 text:
//   # comment lines (source, licence)
//   G <tab> label <tab> label ...          the count columns, in order
//   A <tab> code <tab> name <tab> other name <tab> parent <tab> total <tab> counts...
//   L <tab> code <tab> name <tab> total <tab> counts...       local authorities
//   C <tab> code <tab> name <tab> total <tab> counts...       countries
// A is a small area (MSOA, data zone, Super Data Zone); parent is its local
// authority code where the source says it.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:http/http.dart' as http;

const nomisBulk = 'https://www.nomisweb.co.uk/output/census/2021/census2021-ts021.zip';
const nomisLads =
    'https://www.nomisweb.co.uk/api/v01/dataset/NM_2041_1.data.csv?date=latest&geography=TYPE424'
    '&measures=20100&select=geography_code,geography_name,c2021_eth_20,obs_value';
const msoaNames = 'https://houseofcommonslibrary.github.io/msoanames/MSOA-Names-Latest2.csv';
const scotlandPage = 'https://www.scotlandscensus.gov.uk/documents/2022-data-zone-area-data/';
const scotlandMember = 'Table UV201 - Ethnic group.csv';
const phsPackage = 'https://www.opendata.nhs.scot/api/3/action/package_show?id=geography-codes-and-labels';
const niSdz = 'https://build.nisra.gov.uk/en/custom/table.csv?d=PEOPLE&v=SDZ21&v=ETHNIC_GROUP_INTERMEDIATE';
const niLgd = 'https://build.nisra.gov.uk/en/custom/table.csv?d=PEOPLE&v=LGD14&v=ETHNIC_GROUP_INTERMEDIATE';

const agent = {'User-Agent': 'udyoga-tool'};

/// England and Wales: the 19 groups in Nomis code order (c2021_eth_20 1 to
/// 19), each with the end of its bulk-file column name.
const ewGroups = [
  'White: English, Welsh, Scottish, Northern Irish or British',
  'White: Irish',
  'White: Gypsy or Irish Traveller',
  'White: Roma',
  'White: Other White',
  'Mixed or Multiple ethnic groups: White and Black Caribbean',
  'Mixed or Multiple ethnic groups: White and Black African',
  'Mixed or Multiple ethnic groups: White and Asian',
  'Mixed or Multiple ethnic groups: Other Mixed or Multiple ethnic groups',
  'Asian, Asian British or Asian Welsh: Indian',
  'Asian, Asian British or Asian Welsh: Pakistani',
  'Asian, Asian British or Asian Welsh: Bangladeshi',
  'Asian, Asian British or Asian Welsh: Chinese',
  'Asian, Asian British or Asian Welsh: Other Asian',
  'Black, Black British, Black Welsh, Caribbean or African: Caribbean',
  'Black, Black British, Black Welsh, Caribbean or African: African',
  'Black, Black British, Black Welsh, Caribbean or African: Other Black',
  'Other ethnic group: Arab',
  'Other ethnic group: Any other ethnic group',
];

/// Scotland: UV201's 19 groups below the totals, in the table's order.
const scGroups = [
  'White: White Scottish',
  'White: Other White British',
  'White: White Irish',
  'White: Gypsy/ Traveller',
  'White: White Polish',
  'Other White',
  'Mixed or multiple ethnic group',
  'Asian, Asian Scottish or Asian British: Pakistani, Pakistani Scottish or Pakistani British',
  'Asian, Asian Scottish or Asian British: Indian, Indian Scottish or Indian British',
  'Asian, Asian Scottish or Asian British: Bangladeshi, Bangladeshi Scottish or Bangladeshi British',
  'Asian, Asian Scottish or Asian British: Chinese, Chinese Scottish or Chinese British',
  'Asian, Asian Scottish or Asian British: Other Asian',
  'African: African, African Scottish or African British',
  'African: Other African',
  'Caribbean or Black: Caribbean, Caribbean Scottish or Caribbean British',
  'Caribbean or Black: Black, Black Scottish or Black British',
  'Caribbean or Black: Other Caribbean or Black',
  'Other ethnic groups: Arab, Arab Scottish or Arab British',
  'Other ethnic groups: Other ethnic group',
];

/// Northern Ireland: MS-B01's 13 groups, in NISRA's code order (1 to 13).
const niGroups = [
  'White',
  'Irish Traveller',
  'Roma',
  'Indian',
  'Chinese',
  'Filipino',
  'Pakistani',
  'Arab',
  'Other Asian',
  'Black African',
  'Black Other',
  'Mixed',
  'Other ethnicities',
];

/// Districts that became part of a unitary authority on 1 April 2023.
const merged2023 = [
  ('Allerdale', 'Cumberland'),
  ('Carlisle', 'Cumberland'),
  ('Copeland', 'Cumberland'),
  ('Barrow-in-Furness', 'Westmorland and Furness'),
  ('Eden', 'Westmorland and Furness'),
  ('South Lakeland', 'Westmorland and Furness'),
  ('Craven', 'North Yorkshire'),
  ('Hambleton', 'North Yorkshire'),
  ('Harrogate', 'North Yorkshire'),
  ('Richmondshire', 'North Yorkshire'),
  ('Ryedale', 'North Yorkshire'),
  ('Scarborough', 'North Yorkshire'),
  ('Selby', 'North Yorkshire'),
  ('Mendip', 'Somerset'),
  ('Sedgemoor', 'Somerset'),
  ('Somerset West and Taunton', 'Somerset'),
  ('South Somerset', 'Somerset'),
];

late final Directory? cacheDir;
final client = http.Client();

Future<Uint8List> fetch(String url, {String? as}) async {
  final name = as ?? Uri.parse(url).pathSegments.last;
  final cached = cacheDir == null ? null : File('${cacheDir!.path}/$name');
  if (cached != null && cached.existsSync()) return cached.readAsBytes();
  stderr.writeln('GET $url');
  final r = await client.get(Uri.parse(url), headers: agent);
  if (r.statusCode != 200) throw HttpException('$url: HTTP ${r.statusCode}');
  await cached?.writeAsBytes(r.bodyBytes);
  return r.bodyBytes;
}

Future<Uint8List> range(String url, int start, int end) async {
  final r = await client.get(Uri.parse(url), headers: {...agent, 'Range': 'bytes=$start-$end'});
  if (r.statusCode != 206) throw HttpException('$url: HTTP ${r.statusCode} for a range');
  return r.bodyBytes;
}

int u16(Uint8List b, int o) => b[o] | b[o + 1] << 8;
int u32(Uint8List b, int o) => u16(b, o) | u16(b, o + 2) << 16;

/// One member of a remote zip, read with range requests: the central
/// directory from the end of the file, then the member's own bytes.
Future<Uint8List> zipMember(String url, String member) async {
  final cached = cacheDir == null ? null : File('${cacheDir!.path}/${member.replaceAll(' ', '_')}');
  if (cached != null && cached.existsSync()) return cached.readAsBytes();
  stderr.writeln('RANGE $url ($member)');
  final head = await client.head(Uri.parse(url), headers: agent);
  final size = int.parse(head.headers['content-length']!);
  final tailStart = size > 400000 ? size - 400000 : 0;
  final tail = await range(url, tailStart, size - 1);
  var eocd = -1;
  for (var i = tail.length - 22; i >= 0; i--) {
    if (u32(tail, i) == 0x06054b50) {
      eocd = i;
      break;
    }
  }
  if (eocd < 0) throw const FormatException('No end of central directory');
  final dirSize = u32(tail, eocd + 12), dirOffset = u32(tail, eocd + 16);
  final dir = dirOffset >= tailStart
      ? Uint8List.sublistView(tail, dirOffset - tailStart, dirOffset - tailStart + dirSize)
      : await range(url, dirOffset, dirOffset + dirSize - 1);
  var p = 0;
  while (p + 46 <= dir.length && u32(dir, p) == 0x02014b50) {
    final method = u16(dir, p + 10), compressed = u32(dir, p + 20);
    final nameLen = u16(dir, p + 28), extraLen = u16(dir, p + 30), commentLen = u16(dir, p + 32);
    final local = u32(dir, p + 42);
    final name = utf8.decode(dir.sublist(p + 46, p + 46 + nameLen), allowMalformed: true);
    if (name == member) {
      final lh = await range(url, local, local + 29);
      final start = local + 30 + u16(lh, 26) + u16(lh, 28);
      final data = await range(url, start, start + compressed - 1);
      final out = switch (method) {
        0 => data,
        8 => Uint8List.fromList(ZLibCodec(raw: true).decode(data)),
        _ => throw FormatException('Compression method $method'),
      };
      await cached?.writeAsBytes(out);
      return out;
    }
    p += 46 + nameLen + extraLen + commentLen;
  }
  throw FormatException('$member is not in the zip');
}

/// A small CSV reader: quoted fields, doubled quotes, CRLF.
List<List<String>> csvRows(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var quoted = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        field.write(c);
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == ',') {
      row.add(field.toString());
      field.clear();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(field.toString());
      field.clear();
      rows.add(row);
      row = <String>[];
    } else {
      field.write(c);
    }
  }
  if (field.isNotEmpty || row.isNotEmpty) {
    row.add(field.toString());
    rows.add(row);
  }
  return rows;
}

String clean(String s) => s.replaceAll(RegExp(r'[\t\r\n]+'), ' ').trim();

/// A count cell: NRS writes '-' for zero.
int count(String s) => s.trim() == '-' || s.trim().isEmpty ? 0 : int.parse(s.trim());

class Row {
  Row(this.code, this.name, int groups) : counts = List.filled(groups, 0);
  final String code;
  String name;
  String other = '', parent = '';
  int total = 0;
  final List<int> counts;
  void add(Row r) {
    total += r.total;
    for (var i = 0; i < counts.length; i++) {
      counts[i] += r.counts[i];
    }
  }
}

Future<void> write(
  String path,
  List<String> comments,
  List<String> groups,
  List<Row> a,
  List<Row> l,
  List<Row> c,
) async {
  final b = StringBuffer();
  for (final line in comments) {
    b.writeln('# $line');
  }
  b.writeln(['G', ...groups].join('\t'));
  for (final r in a) {
    b.writeln(['A', r.code, clean(r.name), clean(r.other), r.parent, r.total, ...r.counts].join('\t'));
  }
  for (final r in l) {
    b.writeln(['L', r.code, clean(r.name), r.total, ...r.counts].join('\t'));
  }
  for (final r in c) {
    b.writeln(['C', r.code, clean(r.name), r.total, ...r.counts].join('\t'));
  }
  final bytes = GZipCodec(level: 9).encode(utf8.encode(b.toString()));
  await File(path).writeAsBytes(bytes);
  stdout.writeln(
    '$path: ${a.length} areas, ${l.length} authorities, ${c.length} countries, ${bytes.length} bytes',
  );
}

Future<void> englandAndWales() async {
  final zip = ZipDecoder().decodeBytes(await fetch(nomisBulk));
  List<List<String>> member(String level) =>
      csvRows(utf8.decode(zip.findFile('census2021-ts021-$level.csv')!.content as List<int>));

  // The bulk file's columns by name ("Ethnic group: White: Irish").
  List<Row> bulk(String level) {
    final rows = member(level);
    final header = rows.first;
    final total = header.indexWhere((h) => h.endsWith('Total: All usual residents'));
    final cols = [
      for (final g in ewGroups)
        header.indexWhere((h) => h == 'Ethnic group: $g') < 0
            ? throw FormatException('No column for $g')
            : header.indexWhere((h) => h == 'Ethnic group: $g'),
    ];
    return [
      for (final r in rows.skip(1))
        if (r.length > cols.last)
          Row(r[2], r[1], ewGroups.length)
            ..total = int.parse(r[total])
            ..counts.setAll(0, [for (final c in cols) int.parse(r[c])]),
    ];
  }

  final areas = bulk('msoa');
  final countries = bulk('ctry').where((r) => r.code == 'E92000001' || r.code == 'W92000004').toList();

  // Local authorities as of April 2023, from the API (codes 0 total, 1-19).
  final lads = <String, Row>{};
  for (final r in csvRows(utf8.decode(await fetch(nomisLads, as: 'ts021-lad2023.csv'))).skip(1)) {
    if (r.length < 4) continue;
    final row = lads.putIfAbsent(r[0], () => Row(r[0], r[1], ewGroups.length));
    final code = int.parse(r[2]);
    if (code == 0) row.total = int.parse(r[3]);
    if (code >= 1 && code <= 19) row.counts[code - 1] = int.parse(r[3]);
  }
  final ladByName = {for (final l in lads.values) l.name.toLowerCase(): l.code};
  // The names file still uses the districts merged into unitary
  // authorities in April 2023.
  for (final (old, now) in merged2023) {
    if (ladByName[now.toLowerCase()] case final c?) ladByName[old.toLowerCase()] = c;
  }

  // Readable names and each MSOA's local authority.
  final names = csvRows(utf8.decode(await fetch(msoaNames)).replaceFirst('\uFEFF', ''));
  final h = names.first;
  final code = h.indexOf('msoa21cd'), hcl = h.indexOf('msoa21hclnm'), ons = h.indexOf('msoa21nm');
  final la = h.indexOf('localauthorityname');
  final byCode = {
    for (final r in names.skip(1))
      if (r.length > la) r[code]: r,
  };
  var unparented = 0;
  for (final a in areas) {
    final n = byCode[a.code];
    if (n != null) {
      a.name = n[hcl].isNotEmpty ? n[hcl] : n[ons];
      a.other = n[ons];
      a.parent = ladByName[n[la].toLowerCase()] ?? '';
    } else {
      a.other = a.name;
    }
    if (a.parent.isEmpty) unparented++;
  }
  if (unparented > 0) stderr.writeln('England and Wales: $unparented MSOAs without a local authority code');
  for (final r in [...areas, ...lads.values, ...countries]) {
    final sum = r.counts.fold(0, (a, b) => a + b);
    if (sum != r.total) stderr.writeln('${r.code}: groups sum to $sum, total ${r.total}');
  }
  await write(
    'assets/area/ew.tsv.gz',
    [
      'Census 2021 TS021 Ethnic group, England and Wales, usual residents (Census Day 21 March 2021).',
      'Source: Office for National Statistics licensed under the Open Government Licence v3.0.',
      'MSOA names: House of Commons Library MSOA Names, Open Parliament Licence v3.0.',
      'Local authorities as of April 2023. Made by tool/gen_area_census.dart.',
    ],
    ewGroups,
    areas..sort((a, b) => a.code.compareTo(b.code)),
    lads.values.toList()..sort((a, b) => a.code.compareTo(b.code)),
    countries,
  );
}

Future<void> scotland() async {
  final page = utf8.decode(await fetch(scotlandPage, as: 'nrs-dz2022.html'));
  final href = RegExp(r'href="([^"]*Datazone2022\.zip)"').firstMatch(page)?[1];
  if (href == null) throw const FormatException('No Datazone2022.zip link on the NRS page');
  final zipUrl = Uri.parse(scotlandPage).resolve(href).toString();
  final text = latin1.decode(await zipMember(zipUrl, scotlandMember));

  // Data zone names and council areas, from Public Health Scotland.
  final package =
      jsonDecode(utf8.decode(await fetch(phsPackage, as: 'phs-geography.json'))) as Map<String, dynamic>;
  final resource = ((package['result'] as Map)['resources'] as List).cast<Map<String, dynamic>>().firstWhere(
    (r) => r['name'] == 'Data Zone 2022',
  );
  final lookup = csvRows(utf8.decode(await fetch(resource['url'] as String, as: 'dz2022-lookup.csv')));
  final lh = lookup.first;
  final dzCol = lh.indexOf('DataZone'), dzName = lh.indexOf('DataZoneName');
  final caCol = lh.indexOf('CA'), caName = lh.indexOf('CAName');
  final zones = {
    for (final r in lookup.skip(1))
      if (r.length > caName) r[dzCol]: r,
  };

  final areas = <String, Row>{};
  final index = {for (final (i, g) in scGroups.indexed) g: i};
  for (final r in csvRows(text)) {
    if (r.length != 3 || !r[0].startsWith('S01')) continue;
    final row = areas.putIfAbsent(r[0], () => Row(r[0], '', scGroups.length));
    if (r[1] == 'All People') row.total = count(r[2]);
    if (index[r[1]] case final i?) row.counts[i] = count(r[2]);
  }
  final councils = <String, Row>{};
  final country = Row('S92000003', 'Scotland', scGroups.length);
  for (final a in areas.values) {
    final z = zones[a.code];
    if (z == null) {
      stderr.writeln('${a.code}: not in the data zone lookup');
      continue;
    }
    a.name = z[dzName];
    a.parent = z[caCol];
    councils.putIfAbsent(z[caCol], () => Row(z[caCol], z[caName], scGroups.length)).add(a);
    country.add(a);
  }
  await write(
    'assets/area/sc.tsv.gz',
    [
      "Scotland's Census 2022 UV201 Ethnic group, all people, by 2022 data zone.",
      'Source: National Records of Scotland, Open Government Licence v3.0.',
      'Data zone names and council areas: Public Health Scotland, Open Government Licence v3.0.',
      'Council area and Scotland rows are sums of data zones; NRS disclosure control means cells may not',
      'add up exactly to published totals. Made by tool/gen_area_census.dart.',
    ],
    scGroups,
    areas.values.toList()..sort((a, b) => a.code.compareTo(b.code)),
    councils.values.toList()..sort((a, b) => a.code.compareTo(b.code)),
    [country],
  );
}

Future<void> northernIreland() async {
  Map<String, Row> read(List<List<String>> rows) {
    final out = <String, Row>{};
    for (final r in rows.skip(1)) {
      if (r.length < 5) continue;
      final row = out.putIfAbsent(r[0], () => Row(r[0], r[1], niGroups.length));
      final i = int.parse(r[2]) - 1;
      if (niGroups[i] != r[3]) throw FormatException('NISRA group ${r[2]} is ${r[3]}, not ${niGroups[i]}');
      row.counts[i] = int.parse(r[4]);
      row.total += int.parse(r[4]);
    }
    return out;
  }

  final areas = read(csvRows(utf8.decode(await fetch(niSdz, as: 'ni-sdz21.csv'))));
  final lgds = read(csvRows(utf8.decode(await fetch(niLgd, as: 'ni-lgd14.csv'))));
  final country = Row('N92000002', 'Northern Ireland', niGroups.length);
  for (final l in lgds.values) {
    country.add(l);
  }
  await write(
    'assets/area/ni.tsv.gz',
    [
      'NISRA Census 2021 MS-B01 Ethnic group (13 groups), usual residents, by Super Data Zone and',
      'Local Government District. Source: NISRA, Open Government Licence v3.0. Website: www.nisra.gov.uk.',
      'The Northern Ireland row is the sum of the districts. Made by tool/gen_area_census.dart.',
    ],
    niGroups,
    areas.values.toList()..sort((a, b) => a.code.compareTo(b.code)),
    lgds.values.toList()..sort((a, b) => a.code.compareTo(b.code)),
    [country],
  );
}

Future<void> main(List<String> args) async {
  final at = args.indexOf('--cache');
  cacheDir = at >= 0 && at + 1 < args.length ? (Directory(args[at + 1])..createSync(recursive: true)) : null;
  Directory('assets/area').createSync(recursive: true);
  try {
    await englandAndWales();
    await scotland();
    await northernIreland();
  } finally {
    client.close();
  }
}

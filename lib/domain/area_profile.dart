/// The area profile card (sponsorship plan S6): who lives around a job's
/// workplace, by ethnic group, from the census. Opt-in and off by default.
///
/// The figures ship with the app (assets/area/*.tsv.gz, made by
/// tool/gen_area_census.dart), so only the postcode lookup goes online.
///
/// Guard-rails, kept by test/area_profile_test.dart:
/// - never used to rank, filter, score or recommend jobs or areas;
/// - never sent to an AI, never put in a notification or share card;
/// - nothing is asked or guessed about the user;
/// - no colour scale: every group is drawn the same way;
/// - groups in alphabetical order with Other last (GOV.UK style guide).
library;

import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'postcodes.dart';

/// One headline group: its label and the count columns it adds up.
class CensusGroup {
  const CensusGroup(this.label, this.members);
  final String label;
  final List<int> members;
}

/// A census and its groups: England and Wales (ONS 2021), Scotland (NRS
/// 2022) or Northern Ireland (NISRA 2021). Each keeps its own labels.
enum CensusNation {
  englandWales(
    asset: 'assets/area/ew.tsv.gz',
    census: 'Census 2021 (21 March 2021)',
    source: 'Office for National Statistics, Census 2021 (TS021)',
    areaKind: 'neighbourhood (MSOA)',
    grouped: false,
    columns: [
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
    ],
    groups: [
      CensusGroup('Asian, Asian British or Asian Welsh', [9, 10, 11, 12, 13]),
      CensusGroup('Black, Black British, Black Welsh, Caribbean or African', [14, 15, 16]),
      CensusGroup('Mixed or Multiple ethnic groups', [5, 6, 7, 8]),
      CensusGroup('White', [0, 1, 2, 3, 4]),
      CensusGroup('Other ethnic group', [17, 18]),
    ],
  ),
  scotland(
    asset: 'assets/area/sc.tsv.gz',
    census: "Scotland's Census 2022 (20 March 2022)",
    source: "National Records of Scotland, Scotland's Census 2022 (UV201)",
    areaKind: 'data zone',
    grouped: false,
    columns: [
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
    ],
    groups: [
      CensusGroup('African', [12, 13]),
      CensusGroup('Asian, Asian Scottish or Asian British', [7, 8, 9, 10, 11]),
      CensusGroup('Caribbean or Black', [14, 15, 16]),
      CensusGroup('Mixed or multiple ethnic group', [6]),
      CensusGroup('White', [0, 1, 2, 3, 4, 5]),
      CensusGroup('Other ethnic groups', [17, 18]),
    ],
  ),
  northernIreland(
    asset: 'assets/area/ni.tsv.gz',
    census: 'Census 2021 (21 March 2021)',
    source: 'NISRA, Census 2021 (MS-B01)',
    areaKind: 'Super Data Zone',
    // NISRA publishes 13 groups and no headline totals; these five are
    // Udyoga's, and the card says so.
    grouped: true,
    columns: [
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
    ],
    groups: [
      CensusGroup('Asian', [3, 4, 5, 6, 8]),
      CensusGroup('Black', [9, 10]),
      CensusGroup('Mixed', [11]),
      CensusGroup('White', [0, 1, 2]),
      CensusGroup('Other', [7, 12]),
    ],
  );

  const CensusNation({
    required this.asset,
    required this.census,
    required this.source,
    required this.areaKind,
    required this.grouped,
    required this.columns,
    required this.groups,
  });

  final String asset;

  /// Which census, with its day.
  final String census;
  final String source;

  /// What one small area is called.
  final String areaKind;

  /// True when the headline groups are Udyoga's grouping, not the census's.
  final bool grouped;

  /// The count columns, as the asset's G line names them.
  final List<String> columns;

  /// The headline groups: alphabetical, Other last.
  final List<CensusGroup> groups;

  /// The census a small-area code belongs to, or null: E02/W02 (MSOA),
  /// S01 (2022 data zone), N21 (Super Data Zone).
  static CensusNation? ofArea(String code) => switch (code.length >= 3 ? code.substring(0, 3) : '') {
    'E02' || 'W02' => englandWales,
    'S01' => scotland,
    'N21' => northernIreland,
    _ => null,
  };
}

/// One area's counts: a small area, a local authority or a country.
class AreaFigures {
  const AreaFigures({
    required this.code,
    required this.name,
    this.other = '',
    this.parent = '',
    required this.total,
    required this.counts,
  });
  final String code, name;

  /// The official name when [name] is a readable one ("Exampletown 001").
  final String other;

  /// The local authority's code, where the source gives it.
  final String parent;

  /// Usual residents.
  final int total;
  final List<int> counts;

  /// Percent of [total] in the count columns [members].
  double share(List<int> members) {
    if (total <= 0) return 0;
    var n = 0;
    for (final i in members) {
      n += counts[i];
    }
    return n * 100 / total;
  }
}

/// One nation's table, from its asset.
class CensusTable {
  CensusTable(this.nation, {required this.areas, required this.authorities, required this.countries});
  final CensusNation nation;
  final Map<String, AreaFigures> areas, authorities, countries;

  /// Reads the asset's text; throws [FormatException] when its columns are
  /// not the ones [nation] expects.
  factory CensusTable.parse(CensusNation nation, String text) {
    final areas = <String, AreaFigures>{}, las = <String, AreaFigures>{}, countries = <String, AreaFigures>{};
    final n = nation.columns.length;
    List<int> counts(List<String> f, int from) {
      if (f.length != from + n) throw FormatException('${f[1]}: ${f.length - from} counts, expected $n');
      return [for (final s in f.skip(from)) int.parse(s)];
    }

    for (final line in const LineSplitter().convert(text)) {
      if (line.isEmpty || line.startsWith('#')) continue;
      final f = line.split('\t');
      switch (f.first) {
        case 'G':
          if (!listEquals(f.sublist(1), nation.columns)) {
            throw FormatException('${nation.asset}: the groups are not the ones Udyoga knows');
          }
        case 'A':
          areas[f[1]] = AreaFigures(
            code: f[1],
            name: f[2],
            other: f[3],
            parent: f[4],
            total: int.parse(f[5]),
            counts: counts(f, 6),
          );
        case 'L' || 'C':
          final a = AreaFigures(code: f[1], name: f[2], total: int.parse(f[3]), counts: counts(f, 4));
          (f.first == 'L' ? las : countries)[a.code] = a;
      }
    }
    return CensusTable(nation, areas: areas, authorities: las, countries: countries);
  }

  /// The country an area is in: England or Wales by the code's first
  /// letter; otherwise the table's only country.
  AreaFigures? countryOf(String code) => switch (code.isEmpty ? '' : code[0]) {
    'E' => countries['E92000001'],
    'W' => countries['W92000004'],
    _ => countries.values.firstOrNull,
  };

  /// The profile of small area [code], compared with local authority
  /// [district] (else the area's own parent) and its country. Null when
  /// the area is not in the table.
  AreaProfile? profile(String code, {String district = ''}) {
    final area = areas[code];
    if (area == null) return null;
    return AreaProfile(
      nation: nation,
      area: area,
      authority: authorities[district] ?? authorities[area.parent],
      country: countryOf(code),
    );
  }
}

/// A gzipped asset's table (for [compute]).
CensusTable _fromGzip((CensusNation, Uint8List) a) =>
    CensusTable.parse(a.$1, utf8.decode(GZipDecoder().decodeBytes(a.$2)));

final _tables = <CensusNation, Future<CensusTable>>{};

/// Loads [nation]'s table once. [bundle] is for tests.
Future<CensusTable> loadCensusTable(CensusNation nation, {AssetBundle? bundle}) =>
    _tables[nation] ??= () async {
      try {
        final data = await (bundle ?? rootBundle).load(nation.asset);
        return await compute(_fromGzip, (
          nation,
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        ));
      } catch (_) {
        _tables.remove(nation);
        rethrow;
      }
    }();

/// Uses [table] for its nation (tests), or with null forgets every loaded
/// table.
@visibleForTesting
void useCensusTable(CensusTable? table) {
  if (table == null) {
    _tables.clear();
  } else {
    _tables[table.nation] = Future.value(table);
  }
}

/// One row of the card: the group's share here, in the local authority
/// and in the country (null where there is no comparison).
typedef ShareRow = ({String label, double here, double? authority, double? country});

/// What the card shows for one small area.
class AreaProfile {
  const AreaProfile({required this.nation, required this.area, this.authority, this.country});
  final CensusNation nation;
  final AreaFigures area;
  final AreaFigures? authority, country;

  ShareRow _row(String label, List<int> members) => (
    label: label,
    here: area.share(members),
    authority: authority?.share(members),
    country: country?.share(members),
  );

  /// The headline groups, in [CensusNation.groups] order.
  List<ShareRow> get headline => [for (final g in nation.groups) _row(g.label, g.members)];

  /// Every count column under its headline group, in the census's order.
  List<({String group, List<ShareRow> rows})> get detail => [
    for (final g in nation.groups)
      (
        group: g.label,
        rows: [
          for (final i in g.members) _row(_detailLabel(nation.columns[i], g.label), [i]),
        ],
      ),
  ];

  /// "Exampletown 001" style title: the readable name, then the official one.
  String get title =>
      area.other.isEmpty || area.other == area.name ? area.name : '${area.name} (${area.other})';

  static String _detailLabel(String column, String group) {
    final prefix = column.indexOf(': ');
    return prefix < 0 ? column : column.substring(prefix + 2);
  }
}

/// "9.7%", or "<0.5%" for a small share above nothing: small-area counts
/// carry the census's deliberate noise, so tenths there mean little.
String censusPercent(double v) {
  if (v <= 0) return '0%';
  if (v < 0.5) return '<0.5%';
  return '${v.toStringAsFixed(1)}%';
}

/// The first full UK postcode in [text] ("ZZ1 1ZZ"), or ''.
String findUkPostcode(String text) {
  for (final m in RegExp(
    r'\b([A-Z]{1,2}[0-9][A-Z0-9]?)\s?([0-9][A-Z]{2})\b',
    caseSensitive: false,
  ).allMatches(text)) {
    final p = normalisePostcode('${m[1]}${m[2]}');
    if (p.isNotEmpty) return p;
  }
  return '';
}

/// The workplace postcode a job gives: the first in its location, else in
/// its advert. '' when there is none, or the job is outside the UK.
String jobWorkplacePostcode({required String location, required String description, String country = ''}) {
  if (country.isNotEmpty && country != 'GB') return '';
  final here = findUkPostcode(location);
  return here.isNotEmpty ? here : findUkPostcode(description);
}

/// The area profile for [postcode]: its census small area from postcodes.io
/// (asked once, then kept), and that area's figures from the shipped
/// tables. Null when postcodes.io knows no census area for it. Throws when
/// the lookup is needed and fails (offline, say).
Future<AreaProfile?> areaProfileFor(Postcodes codes, String postcode, {AssetBundle? bundle}) async {
  final p = normalisePostcode(postcode);
  if (p.isEmpty) return null;
  final row = (await codes.areas([p]))[p];
  final code = row?.censusArea ?? '';
  final nation = CensusNation.ofArea(code);
  if (nation == null) return null;
  final table = await loadCensusTable(nation, bundle: bundle);
  return table.profile(code, district: row?.districtCode ?? '');
}

/// The line under the card's title, about whose figures these are.
const areaProfileWho = 'People who live here (not the staff), from the census.';

/// Why the card is there, and what Udyoga never does with it.
const areaProfilePurpose =
    'To help you get to know the area. Udyoga never uses these figures to rank, filter or score jobs, never '
    'sends them to an AI, and asks nothing about you.';

/// Companies House facts about an employer, with the person's own free
/// API key (kept in the system keychain): when the company was
/// incorporated, whether it is active, and its SIC codes. Off without a
/// key. Answers are kept on this device for 30 days.
library;

import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' show SecretStore;
import 'package:http/http.dart' as http;

import '../db/database.dart';
import 'feeds.dart';
import 'json.dart';

const companiesHouseApi = 'https://api.company-information.service.gov.uk';

/// Where to get a free key.
const companiesHouseKeyPage = 'https://developer.company-information.service.gov.uk/';

/// The keychain entry for the key.
const companiesHouseSecret = 'udyoga.companieshouse.key';

/// What Companies House says about one company.
class CompanyFacts {
  const CompanyFacts({
    required this.number,
    this.name = '',
    this.created = '',
    this.status = '',
    this.sicCodes = const [],
  });
  final String number, name;

  /// The day it was incorporated (yyyy-MM-dd), or ''.
  final String created;

  /// "active", "dissolved", "liquidation"...
  final String status;
  final List<String> sicCodes;

  bool get active => status == 'active';

  /// SIC 87xxx (residential care) or 88xxx (social work without
  /// accommodation, which includes home care).
  bool get careSic => sicCodes.any((c) => c.startsWith('87') || c.startsWith('88'));

  factory CompanyFacts.fromJson(Json j) => CompanyFacts(
    number: str(j['company_number']),
    name: str(j['company_name']),
    created: str(j['date_of_creation']),
    status: str(j['company_status']),
    sicCodes: strs(j['sic_codes']),
  );

  Json toJson() => {
    'company_number': number,
    'company_name': name,
    'date_of_creation': created,
    'company_status': status,
    'sic_codes': sicCodes,
  };
}

/// The Companies House API with one key.
class CompaniesHouse {
  CompaniesHouse(this.client, this.key, this.db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;
  final http.Client client;
  final String key;
  final AppDatabase db;
  final DateTime Function() _clock;

  static const keepFor = Duration(days: 30);

  /// The client for the key in [store], or null without one.
  static Future<CompaniesHouse?> from(SecretStore? store, http.Client client, AppDatabase db) async {
    final key = (await store?.read(companiesHouseSecret) ?? '').trim();
    return key.isEmpty ? null : CompaniesHouse(client, key, db);
  }

  /// Saves [key] in [store]; an empty one switches Companies House off.
  static Future<void> saveKey(SecretStore store, String key) =>
      key.trim().isEmpty ? store.delete(companiesHouseSecret) : store.write(companiesHouseSecret, key.trim());

  Future<Json> _get(String path, [Map<String, String>? query]) async {
    final uri = Uri.parse('$companiesHouseApi$path').replace(queryParameters: query);
    final r = await client
        .get(uri, headers: {'authorization': 'Basic ${base64.encode(utf8.encode('$key:'))}'})
        .timeout(const Duration(seconds: 30));
    if (r.statusCode == 401) throw FeedException('Companies House did not accept the key');
    if (r.statusCode == 404) return const {};
    if (r.statusCode == 429) throw FeedException('Companies House asks to slow down; try later');
    if (r.statusCode != 200) throw FeedException('Companies House answered ${r.statusCode}');
    return decodeObject(utf8.decode(r.bodyBytes));
  }

  String _cacheKey(String what) => 'udyoga.companieshouse.${what.toLowerCase()}';

  Future<Json?> _cached(String what) async {
    final j = decodeObject(await db.localSetting(_cacheKey(what)) ?? '');
    final at = DateTime.tryParse(str(j['at']));
    if (at == null || _clock().difference(at) > keepFor) return null;
    return obj(j['value']);
  }

  Future<void> _keep(String what, Json value) =>
      db.setLocalSetting(_cacheKey(what), jsonEncode({'at': _clock().toIso8601String(), 'value': value}));

  Future<Json> _fetchAndKeep(String what, String path, [Map<String, String>? query]) async {
    final j = await _get(path, query);
    await _keep(what, j);
    return j;
  }

  /// The company with [number], or null when there is none.
  Future<CompanyFacts?> company(String number) async {
    final n = number.trim().toUpperCase();
    if (n.isEmpty) return null;
    final j = await _cached('company.$n') ?? await _fetchAndKeep('company.$n', '/company/$n');
    return str(j['company_number']).isEmpty ? null : CompanyFacts.fromJson(j);
  }

  /// The company whose name best matches [name], or null. Only an exact
  /// match on the reduced name counts.
  Future<CompanyFacts?> find(String name, {required String Function(String) reduce}) async {
    final want = reduce(name);
    if (want.isEmpty) return null;
    final j =
        await _cached('search.$want') ??
        await _fetchAndKeep('search.$want', '/search/companies', {'q': name, 'items_per_page': '10'});
    for (final item in objs(j['items'])) {
      if (reduce(str(item['title'])) == want) return company(str(item['company_number']));
    }
    return null;
  }
}

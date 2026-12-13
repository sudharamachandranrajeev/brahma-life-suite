/// The politeness layer every background page read goes through: robots.txt
/// (kept for a week), a minimum gap between requests to one site, a daily
/// cap per use, and a record of pages already read so they are not read
/// again. The employer watch and the site recipes both use it.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../db/database.dart';
import 'ats.dart';
import 'feeds.dart';
import 'json.dart';
import 'recipes.dart' show isFetchDenied;

/// Thrown when robots.txt asks programs not to read a page.
class RobotsRefused extends FeedException {
  RobotsRefused(String path) : super('its robots.txt asks programs not to read $path');
}

/// Thrown for a site Udyoga never reads (recipes.dart fetchDenied).
class FetchDenied extends FeedException {
  FetchDenied(String host) : super('Udyoga never reads $host');
}

/// Thrown when a use has made its requests for the day.
class DailyCapReached extends FeedException {
  DailyCapReached(int cap) : super('the daily cap of $cap is reached; it carries on tomorrow');
}

/// Device-only keys for the politeness layer.
abstract final class PoliteKeys {
  /// When a site was last asked (ISO time).
  static String last(String host) => 'udyoga.polite.last.$host';

  /// {"day": "yyyy-MM-dd", "n": int} for one use (a recipe, say).
  static String count(String use) => 'udyoga.polite.count.$use';

  /// {url: ISO time} of pages a use has read, pruned after [PoliteFetcher.seenFor].
  static String seen(String use) => 'udyoga.polite.seen.$use';
}

/// Conditional requests: remembers each answer's ETag and Last-Modified,
/// per [scope] and URL, and sends them back as If-None-Match and
/// If-Modified-Since, so a site with nothing new answers 304 with no body.
/// Only GETs; never to a site Udyoga does not read ([isFetchDenied]). The
/// remembered validators last [keepFor], so a full read happens at least
/// daily whatever the site says. Kept on this device.
class ConditionalClient extends http.BaseClient {
  ConditionalClient(this.inner, this.db, {this.scope = '', DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;
  final http.Client inner;
  final AppDatabase db;

  /// Keeps two searches that send the same request apart (two plans asking
  /// the same site), so one's 304 never hides the jobs from the other.
  final String scope;
  final DateTime Function() _clock;

  static const key = 'udyoga.polite.validators';
  static const keepFor = Duration(days: 1);

  /// The most validators kept; the oldest go first.
  static const most = 400;

  static String _id(String scope, Uri uri) => _fnv('$scope|$uri');

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (isFetchDenied(request.url.host)) throw FetchDenied(request.url.host);
    if (request.method != 'GET') return inner.send(request);
    final id = _id(scope, request.url);
    final had = obj(decodeObject(await db.localSetting(key) ?? '')[id]);
    final at = DateTime.tryParse(str(had['at']));
    if (at != null && _clock().difference(at) < keepFor) {
      if (str(had['etag']).isNotEmpty) request.headers['if-none-match'] = str(had['etag']);
      if (str(had['modified']).isNotEmpty) request.headers['if-modified-since'] = str(had['modified']);
    }
    final r = await inner.send(request);
    if (r.statusCode == 200) {
      final etag = r.headers['etag'] ?? '';
      final modified = r.headers['last-modified'] ?? '';
      if (etag.isNotEmpty || modified.isNotEmpty) {
        await _remember(id, {'etag': etag, 'modified': modified, 'at': _clock().toIso8601String()});
      }
    }
    return r;
  }

  Future<void> _remember(String id, Json v) async {
    final all = {...decodeObject(await db.localSetting(key) ?? '')}..remove(id);
    final kept = all.entries.toList()
      ..sort((a, b) => str(obj(a.value)['at']).compareTo(str(obj(b.value)['at'])));
    final out = <String, Object?>{
      for (final e in kept.skip(kept.length >= most ? kept.length - most + 1 : 0)) e.key: e.value,
      id: v,
    };
    await db.setLocalSetting(key, jsonEncode(out));
  }

  /// The inner client belongs to the caller.
  @override
  void close() {}
}

String _fnv(String s) {
  var h = 0x811c9dc5;
  for (final c in utf8.encode(s)) {
    h ^= c;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h.toRadixString(16).padLeft(8, '0');
}

/// How many times [use] ran on [day], and records one more. Kept on this
/// device; the day is local.
class DailyCounter {
  DailyCounter(this.db, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;
  final AppDatabase db;
  final DateTime Function() _clock;

  String get _today => _clock().toIso8601String().substring(0, 10);

  Future<int> used(String use) async {
    final j = decodeObject(await db.localSetting(PoliteKeys.count(use)) ?? '');
    return str(j['day']) == _today ? (intOf(j['n']) ?? 0) : 0;
  }

  Future<void> add(String use) async {
    final n = await used(use);
    await db.setLocalSetting(PoliteKeys.count(use), jsonEncode({'day': _today, 'n': n + 1}));
  }

  /// Raises today's count for [use] to [n] (a count from another device);
  /// a lower [n] changes nothing.
  Future<void> raiseTo(String use, int n) async {
    if (n <= await used(use)) return;
    await db.setLocalSetting(PoliteKeys.count(use), jsonEncode({'day': _today, 'n': n}));
  }
}

/// Reads web pages politely. Every request names Udyoga ([politeAgent]),
/// checks robots.txt first, waits [gap] after the last request to the same
/// site, and counts against [dailyCap] for its use.
class PoliteFetcher {
  PoliteFetcher(this.db, this.client, {DateTime Function()? clock, Future<void> Function(Duration)? sleep})
    : _clock = clock ?? DateTime.now,
      _sleep = sleep ?? Future<void>.delayed;
  final AppDatabase db;
  final http.Client client;
  final DateTime Function() _clock;
  final Future<void> Function(Duration) _sleep;

  static const robotsEvery = Duration(days: 7);

  /// A page read for a use is not read again for this long.
  static const seenFor = Duration(days: 7);

  /// The page at [uri] as text. Throws [RobotsRefused], [DailyCapReached]
  /// or a [FeedException] for a refusal or an error. [onAnswer] runs once
  /// the site has answered, whatever it said.
  Future<String> get(
    Uri uri, {
    Duration gap = Duration.zero,
    String? use,
    int? dailyCap,
    String accept = 'text/html',
    FutureOr<void> Function()? onAnswer,
  }) async {
    await checkRobots(uri);
    final counter = DailyCounter(db, clock: _clock);
    if (use != null && dailyCap != null && await counter.used(use) >= dailyCap) {
      throw DailyCapReached(dailyCap);
    }
    await _wait(uri.host, gap);
    final r = await client
        .get(uri, headers: {'user-agent': politeAgent, 'accept': accept})
        .timeout(const Duration(seconds: 30));
    await db.setLocalSetting(PoliteKeys.last(uri.host), _clock().toIso8601String());
    if (use != null) await counter.add(use);
    await onAnswer?.call();
    if (r.statusCode == 403 || r.statusCode == 429) throw FeedException('the site turned Udyoga away');
    if (r.statusCode != 200) throw FeedException('error ${r.statusCode}');
    return utf8.decode(r.bodyBytes, allowMalformed: true);
  }

  /// POSTs [body] as JSON to [uri] and returns the answer as text, with the
  /// same robots.txt check, gap and daily cap as [get]. For lookup services
  /// that take many keys at once (postcodes.io).
  Future<String> postJson(
    Uri uri,
    Object body, {
    Duration gap = Duration.zero,
    String? use,
    int? dailyCap,
  }) async {
    await checkRobots(uri);
    final counter = DailyCounter(db, clock: _clock);
    if (use != null && dailyCap != null && await counter.used(use) >= dailyCap) {
      throw DailyCapReached(dailyCap);
    }
    await _wait(uri.host, gap);
    final r = await client
        .post(
          uri,
          headers: {
            'user-agent': politeAgent,
            'accept': 'application/json',
            'content-type': 'application/json',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 30));
    await db.setLocalSetting(PoliteKeys.last(uri.host), _clock().toIso8601String());
    if (use != null) await counter.add(use);
    if (r.statusCode == 403 || r.statusCode == 429) throw FeedException('the site turned Udyoga away');
    if (r.statusCode != 200) throw FeedException('error ${r.statusCode}');
    return utf8.decode(r.bodyBytes, allowMalformed: true);
  }

  /// The size of the file at [uri] in bytes, from a HEAD request, or null
  /// when the server does not say (or does not answer).
  Future<int?> size(Uri uri) async {
    await checkRobots(uri);
    try {
      final r = await client
          .head(uri, headers: {'user-agent': politeAgent})
          .timeout(const Duration(seconds: 30));
      if (r.statusCode != 200) return null;
      return int.tryParse(r.headers['content-length'] ?? '');
    } on Object {
      return null;
    }
  }

  /// Downloads the file at [uri] to [to], streamed, through a ".part" file
  /// so a broken download never leaves half a file. Checks robots.txt and
  /// waits [gap] like [get]. [onProgress] gets the bytes so far and the
  /// total when the server gives one.
  Future<void> download(
    Uri uri,
    File to, {
    Duration gap = Duration.zero,
    void Function(int got, int? total)? onProgress,
  }) async {
    await checkRobots(uri);
    await _wait(uri.host, gap);
    final request = http.Request('GET', uri)..headers['user-agent'] = politeAgent;
    final r = await client.send(request).timeout(const Duration(seconds: 60));
    await db.setLocalSetting(PoliteKeys.last(uri.host), _clock().toIso8601String());
    if (r.statusCode == 403 || r.statusCode == 429) throw FeedException('the site turned Udyoga away');
    if (r.statusCode != 200) throw FeedException('error ${r.statusCode}');
    final part = File('${to.path}.part');
    final sink = part.openWrite();
    var got = 0;
    try {
      await for (final chunk in r.stream.timeout(const Duration(seconds: 60))) {
        sink.add(chunk);
        got += chunk.length;
        onProgress?.call(got, r.contentLength);
      }
      await sink.close();
    } on Object {
      await sink.close();
      if (await part.exists()) await part.delete();
      rethrow;
    }
    if (r.contentLength != null && got != r.contentLength) {
      await part.delete();
      throw FeedException('the download stopped early');
    }
    await part.rename(to.path);
  }

  /// Throws [FetchDenied] for a site Udyoga never reads, and
  /// [RobotsRefused] when robots.txt asks programs not to read [uri].
  Future<void> checkRobots(Uri uri) async {
    if (isFetchDenied(uri.host)) throw FetchDenied(uri.host);
    final path = uri.path.isEmpty ? '/' : uri.path;
    if (!robotsAllows(await robots(uri), path)) throw RobotsRefused(path);
  }

  /// Waits until [gap] has passed since the last request to [host].
  Future<void> _wait(String host, Duration gap) async {
    if (gap <= Duration.zero) return;
    final last = DateTime.tryParse(await db.localSetting(PoliteKeys.last(host)) ?? '');
    if (last == null) return;
    final left = gap - _clock().difference(last);
    if (left > Duration.zero) await _sleep(left);
  }

  /// The site's robots.txt, from the week's copy when there is one. No
  /// robots.txt (404) allows everything; any other failure means "not now".
  Future<String> robots(Uri page) async {
    final key = WatchKeys.robots(page.host);
    final cached = decodeObject(await db.localSetting(key) ?? '');
    final at = DateTime.tryParse(str(cached['at']));
    if (at != null && _clock().difference(at) < robotsEvery) return str(cached['text']);
    final r = await client
        .get(
          Uri(scheme: page.scheme, host: page.host, port: page.port, path: '/robots.txt'),
          headers: {'user-agent': politeAgent},
        )
        .timeout(const Duration(seconds: 30));
    if (r.statusCode != 200 && r.statusCode != 404) {
      throw FeedException('robots.txt answered ${r.statusCode}');
    }
    final text = r.statusCode == 200 ? utf8.decode(r.bodyBytes, allowMalformed: true) : '';
    await db.setLocalSetting(key, jsonEncode({'at': _clock().toIso8601String(), 'text': text}));
    return text;
  }

  /// True when [use] read [url] within [seenFor].
  Future<bool> seen(String use, String url) async {
    final at = DateTime.tryParse(str(decodeObject(await db.localSetting(PoliteKeys.seen(use)) ?? '')[url]));
    return at != null && _clock().difference(at) < seenFor;
  }

  /// Records that [use] read [url], dropping entries past [seenFor].
  Future<void> markSeen(String use, String url) async {
    final now = _clock();
    final all = decodeObject(await db.localSetting(PoliteKeys.seen(use)) ?? '');
    final kept = <String, Object?>{
      for (final e in all.entries)
        if (DateTime.tryParse(str(e.value)) case final at? when now.difference(at) < seenFor) e.key: e.value,
      url: now.toIso8601String(),
    };
    await db.setLocalSetting(PoliteKeys.seen(use), jsonEncode(kept));
  }
}

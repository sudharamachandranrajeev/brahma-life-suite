/// Social adverts from a helper app (docs/handoff.md, "Social adverts"): a
/// care job advert the person saw on a social network, passed on with its
/// words and, when there is one, a screenshot. Udyoga runs its own advert
/// check on the words, keeps the helper's view beside it, and saves the
/// advert as a social lead. Nothing here goes online.
library;

import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart' show today;

import 'book.dart';
import 'json.dart';
import 'social_advert.dart';

/// The record kind.
const socialAdvertKind = 'social_advert';

/// Screenshot types copied as evidence, and the largest copied.
const evidenceTypes = {'.png', '.jpg', '.jpeg', '.webp'};
const evidenceMaxBytes = 10 * 1024 * 1024;

/// One social advert from a helper.
class SocialAdvertRecord {
  const SocialAdvertRecord({
    required this.id,
    this.platform = 'other',
    this.url = '',
    this.text = '',
    this.image = '',
    this.helper = const {},
  });
  final String id, platform, url, text;

  /// The screenshot's path inside the hand-off folder, or ''.
  final String image;

  /// The helper's own view (verdict and signs), kept as it came.
  final Json helper;

  /// Reads one line; a [FormatException] says why it cannot be read.
  factory SocialAdvertRecord.fromJson(Json j) {
    final id = str(j['id']).trim();
    if (id.isEmpty) throw const FormatException('no "id"');
    final text = str(j['text']).trim();
    final image = str(j['image']).trim();
    if (text.isEmpty && image.isEmpty) throw const FormatException('neither "text" nor "image"');
    if (image.isNotEmpty) {
      final parts = image.split(RegExp(r'[/\\]'));
      if (image.startsWith('/') || image.contains(':') || parts.contains('..')) {
        throw const FormatException('"image" must be a path inside the hand-off folder');
      }
      if (!evidenceTypes.any(image.toLowerCase().endsWith)) {
        throw const FormatException('"image" must be a .png, .jpg or .webp file');
      }
    }
    final url = str(j['url']).trim();
    final source = str(j['source']).trim();
    return SocialAdvertRecord(
      id: id,
      platform: source.isNotEmpty ? source : platformOf(url),
      url: url,
      text: text,
      image: image,
      helper: obj(j['helper']),
    );
  }
}

extension SocialAdvertImport on CareerBook {
  /// Checks and saves each advert as a social lead. A screenshot is copied
  /// from [folder] into [evidence]; an advert with no words keeps only the
  /// screenshot until the person reads it into the check. Returns
  /// (imported, skipped).
  Future<({int imported, int skipped})> importSocialAdverts(
    List<SocialAdvertRecord> records, {
    required String folder,
    String? evidence,
    String? day,
  }) async {
    var imported = 0, skipped = 0;
    for (final r in records) {
      var image = '';
      if (r.image.isNotEmpty && evidence != null) {
        image = await _copyEvidence(folder, r.image, evidence, r.id) ?? '';
      }
      if (r.text.isEmpty && image.isEmpty) {
        skipped++;
        continue;
      }
      final check = r.text.isEmpty ? null : checkAdvert(r.text, today: day ?? today());
      await saveSocialLead(
        SocialLead(
          platform: r.platform,
          url: r.url,
          text: r.text,
          imageFile: image,
          employer: check?.employer ?? '',
          verdict: check?.verdict.name ?? '',
          evidence: jsonEncode({...?check?.toJson(), if (r.helper.isNotEmpty) 'helper': r.helper}),
        ),
      );
      imported++;
    }
    return (imported: imported, skipped: skipped);
  }
}

Future<String?> _copyEvidence(String folder, String rel, String evidence, String id) async {
  final src = File([folder, ...rel.split(RegExp(r'[/\\]'))].join(Platform.pathSeparator));
  try {
    if (!await src.exists() || await src.length() > evidenceMaxBytes) return null;
    await Directory(evidence).create(recursive: true);
    final ext = rel.substring(rel.lastIndexOf('.')).toLowerCase();
    final safe = id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final out = [evidence, 'social-$safe$ext'].join(Platform.pathSeparator);
    await src.copy(out);
    return out;
  } on FileSystemException {
    return null;
  }
}

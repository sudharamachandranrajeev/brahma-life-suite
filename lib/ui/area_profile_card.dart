import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../db/database.dart';
import '../domain/area_profile.dart';
import '../domain/book.dart' show LocalKeys;
import '../domain/json.dart';
import '../domain/postcodes.dart';
import 'common.dart';

// The area profile's providers live here, beside the card, so nothing that
// ranks, filters, scores or prompts can reach the figures (see the guard
// test in test/area_profile_test.dart).

/// Whether this device shows the area profile on jobs (off by default).
final areaProfileOnProvider = FutureProvider<bool>(
  (ref) async => await ref.watch(sessionProvider).db.localSetting(LocalKeys.areaProfile) == 'on',
);

/// Workplace postcodes typed for jobs whose advert gives none.
final areaPostcodesProvider = FutureProvider<Map<String, String>>((ref) async {
  final j = decodeObject(await ref.watch(sessionProvider).db.localSetting(LocalKeys.areaPostcodes) ?? '');
  return {for (final e in j.entries) e.key: str(e.value)};
});

/// The area profile for a postcode (null: no census area for it).
final areaProfileProvider = FutureProvider.family<AreaProfile?, String>(
  (ref, postcode) => areaProfileFor(ref.watch(postcodesProvider), postcode),
);

/// Turns the area profile on or off on this device.
Future<void> setAreaProfileOn(WidgetRef ref, bool on) async {
  await ref.read(sessionProvider).db.setLocalSetting(LocalKeys.areaProfile, on ? 'on' : 'off');
  ref.invalidate(areaProfileOnProvider);
}

/// On a UK job page, when turned on in Settings: the census figures for
/// the people who live around the workplace.
class AreaProfileCard extends ConsumerWidget {
  const AreaProfileCard(this.job, {super.key});
  final Job job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!(ref.watch(areaProfileOnProvider).value ?? false)) return const SizedBox.shrink();
    if (job.country.isNotEmpty && job.country != 'GB') return const SizedBox.shrink();
    final typed = ref.watch(areaPostcodesProvider).value?[job.id] ?? '';
    final found = jobWorkplacePostcode(location: job.location, description: job.description);
    final postcode = typed.isNotEmpty ? typed : found;
    return SectionCard(
      key: const ValueKey('area-profile'),
      title: 'People living near this workplace',
      trailing: TextButton(
        onPressed: () => _enter(context, ref, postcode),
        child: Text(postcode.isEmpty ? 'Add postcode' : 'Change'),
      ),
      child: postcode.isEmpty
          ? const Text(
              'This advert gives no workplace postcode. Add one to see census figures for the people who live '
              'around it.',
            )
          : AreaProfileView(postcode, typed: typed.isNotEmpty),
    );
  }

  Future<void> _enter(BuildContext context, WidgetRef ref, String now) {
    final text = TextEditingController(text: now);
    return showFormDialog(
      context,
      title: 'Workplace postcode',
      fields: (_) => [
        Field(
          text,
          'Postcode',
          hint: 'ZZ1 1ZZ',
          helper: 'Only the postcode is sent, to postcodes.io, to find its census area.',
          autofocus: true,
        ),
      ],
      onSave: () async {
        final p = normalisePostcode(text.text);
        if (text.text.trim().isNotEmpty && p.isEmpty) return 'Type a full UK postcode, such as ZZ1 1ZZ.';
        final db = ref.read(sessionProvider).db;
        final all = decodeObject(await db.localSetting(LocalKeys.areaPostcodes) ?? '');
        if (p.isEmpty) {
          all.remove(job.id);
        } else {
          all[job.id] = p;
        }
        await db.setLocalSetting(LocalKeys.areaPostcodes, jsonEncode(all));
        ref.invalidate(areaPostcodesProvider);
        return null;
      },
    );
  }
}

/// The figures for one postcode, in a bottom sheet (the employer finder).
Future<void> showAreaProfileSheet(BuildContext context, String postcode, {String title = ''}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title.isEmpty ? 'People living near $postcode' : 'People living near $title',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              AreaProfileView(postcode),
            ],
          ),
        ),
      ),
    );

/// The census figures around [postcode]: the headline groups with the
/// local authority and the country beside them, and every group below.
/// Every group is drawn the same way: no colour says more or less.
class AreaProfileView extends ConsumerWidget {
  const AreaProfileView(this.postcode, {super.key, this.typed = false});
  final String postcode;

  /// True when the person typed the postcode (not read from the advert).
  final bool typed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final from = typed ? 'the postcode you added' : 'the advert';
    return ref
        .watch(areaProfileProvider(postcode))
        .when(
          loading: () =>
              const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: LinearProgressIndicator()),
          error: (_, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Area figures need one online lookup for $postcode. Try again when you are online.'),
              TextButton(
                onPressed: () => ref.invalidate(areaProfileProvider(postcode)),
                child: const Text('Try again'),
              ),
            ],
          ),
          data: (p) {
            if (p == null) {
              return Text(
                'postcodes.io names no census area for $postcode, so there are no figures to show.',
              );
            }
            final n = p.nation;
            final la = p.authority?.name ?? '';
            final country = p.country?.name ?? '';
            String compare(ShareRow r) => [
              if (r.authority != null && la.isNotEmpty) '$la ${censusPercent(r.authority!)}',
              if (r.country != null && country.isNotEmpty) '$country ${censusPercent(r.country!)}',
            ].join(' · ');
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${n.census}: $areaProfileWho',
                  style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  '${p.title}${la.isEmpty ? '' : ', $la'}: ${_thousands(p.area.total)} residents in this '
                  '${n.areaKind}, around $postcode (from $from).',
                  style: t.bodySmall,
                ),
                const SizedBox(height: 8),
                for (final r in p.headline) _ShareLine(r, compare: compare(r)),
                if (n.grouped)
                  Text(
                    'These five groups are grouped by Udyoga from NISRA\'s 13; the full list is below.',
                    style: t.bodySmall?.copyWith(color: muted),
                  ),
                ExpansionTile(
                  key: const ValueKey('area-profile-all'),
                  tilePadding: EdgeInsets.zero,
                  title: Text('Show all ${n.columns.length} groups'),
                  children: [
                    for (final g in p.detail) ...[
                      Subhead(g.group),
                      for (final r in g.rows)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: Text(r.label)),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(censusPercent(r.here)),
                                  if (compare(r).isNotEmpty)
                                    Text(compare(r), style: t.bodySmall?.copyWith(color: muted)),
                                ],
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    areaProfilePurpose,
                    'The census counts the people who live here, not the people who work here. Figures for '
                        'small areas include small deliberate changes that protect privacy.',
                    if (n == CensusNation.scotland)
                      'Council and Scotland figures are sums of data zones, so they can differ slightly from '
                          'published totals.',
                    'Source: ${n.source}, Open Government Licence v3.0. All credits: Settings → Data sources.',
                  ].join(' '),
                  style: t.bodySmall?.copyWith(color: muted),
                ),
              ],
            );
          },
        );
  }

  static String _thousands(int n) =>
      n.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
}

/// One headline group: its name, a bar of its share in one colour for
/// every group, the share here and the comparison underneath.
class _ShareLine extends StatelessWidget {
  const _ShareLine(this.r, {required this.compare});
  final ShareRow r;
  final String compare;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(r.label)),
              const SizedBox(width: 8),
              Text(censusPercent(r.here), style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 2),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: (r.here / 100).clamp(0.0, 1.0),
              minHeight: 6,
              color: cs.primary,
              backgroundColor: cs.surfaceContainerHighest,
            ),
          ),
          if (compare.isNotEmpty) Text(compare, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ],
      ),
    );
  }
}

/// Settings: the switch for the area profile.
class AreaProfileSettingsCard extends ConsumerWidget {
  const AreaProfileSettingsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SectionCard(
    title: 'Area profile on jobs (UK)',
    child: SwitchListTile(
      key: const ValueKey('settings.areaProfile'),
      contentPadding: EdgeInsets.zero,
      title: const Text('Show who lives around a workplace'),
      subtitle: const Text(
        'Census figures by ethnic group for the neighbourhood around a UK job, beside the local authority and '
        'the country. The figures ship with Udyoga; only the job\'s postcode is sent, to postcodes.io. Udyoga '
        'never uses them to rank, filter or score jobs, and never sends them to an AI. On this device only.',
      ),
      value: ref.watch(areaProfileOnProvider).value ?? false,
      onChanged: (v) => setAreaProfileOn(ref, v),
    ),
  );
}

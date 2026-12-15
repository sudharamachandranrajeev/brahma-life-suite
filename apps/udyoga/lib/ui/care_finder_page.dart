import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/navigation.dart' show openThread;
import '../app/providers.dart';
import '../db/database.dart';
import '../domain/cqc.dart';
import '../domain/employer_finder.dart';
import '../domain/postcodes.dart';
import '../domain/sponsors.dart';
import 'area_profile_card.dart';
import 'common.dart';
import 'job_page.dart';
import 'kit/kit.dart';

/// The employer finder (sponsorship plan S4): licensed, CQC-registered care
/// providers near a postcode, with their ratings, services and what the
/// person knows of their stance on sponsoring a switch.
class CareFinderPage extends ConsumerStatefulWidget {
  const CareFinderPage({super.key});

  @override
  ConsumerState<CareFinderPage> createState() => _CareFinderPageState();
}

class _CareFinderPageState extends ConsumerState<CareFinderPage> {
  final postcode = TextEditingController();
  var filter = const FinderFilter();
  List<CareProvider>? found;
  String? error;
  var busy = false;

  @override
  void initState() {
    super.initState();
    ref.read(sessionProvider).db.localSetting(FinderKeys.home).then((v) {
      if (mounted && v != null && postcode.text.isEmpty) setState(() => postcode.text = v);
    });
  }

  @override
  void dispose() {
    postcode.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final home = normalisePostcode(postcode.text);
    if (home.isEmpty) {
      setState(() => error = 'Type a full UK postcode, such as ZZ1 1ZZ.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final s = ref.read(sessionProvider);
      await s.db.setLocalSetting(FinderKeys.home, home);
      final codes = ref.read(postcodesProvider);
      final point = await codes.one(home);
      if (point == null) throw const FormatException('postcodes.io does not know that postcode');
      final at = (lat: point.latitude!, lng: point.longitude!);
      final near = await nearbyLocations(s.db, codes, homePostcode: home, home: at, miles: filter.miles);
      final areas = await ref.read(excludeAreasProvider.future) ?? const <String>[];
      final list = findCareProviders(
        locations: near.locations,
        home: at,
        points: near.points,
        services: near.services,
        filter: filter.copyWith(excludeAreas: areas),
        register: await ref.read(sponsorRegisterProvider.future),
        stances: await ref.read(employerStancesProvider.future),
        jobs: await ref.read(jobsProvider.future),
      );
      if (mounted) setState(() => found = list);
    } on Object catch (e) {
      if (mounted) setState(() => error = 'Could not search: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cqc = ref.watch(cqcStatusProvider).value;
    final areas = ref.watch(excludeAreasProvider).value ?? const <String>[];
    final stances = ref.watch(employerStancesProvider).value ?? const {};
    return Scaffold(
      appBar: AppBar(title: const Text('Care employers near you')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
          children: [
            const Text(
              'Care providers within reach that are registered with CQC for personal care, care-home '
              'accommodation or nursing care, and (unless you turn it off) on the sponsor register. Look for '
              'employers, not only adverts: ask them directly whether they sponsor a switch.',
            ),
            const SizedBox(height: 12),
            if (cqc != null && !cqc.ready)
              EmptyState(
                icon: Icons.cloud_download_outlined,
                title: 'The CQC data is not on this device',
                message: 'Download it in Settings, under Care employer checks (UK). The finder reads it.',
              )
            else ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Field(
                      postcode,
                      'Your postcode',
                      helper: 'Only postcodes are sent to postcodes.io, to measure distances.',
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 130,
                    child: Choice<int>(
                      label: 'Within',
                      value: filter.miles.round(),
                      options: const {3: '3 miles', 5: '5 miles', 10: '10 miles', 15: '15 miles'},
                      onChanged: (v) => setState(() => filter = filter.copyWith(miles: v.toDouble())),
                    ),
                  ),
                ],
              ),
              Choice<String>(
                label: 'Lowest CQC rating',
                value: filter.minRating,
                options: const {
                  '': 'Any, including not yet rated',
                  'Requires improvement': 'Requires improvement or better',
                  'Good': 'Good or Outstanding',
                  'Outstanding': 'Outstanding',
                },
                onChanged: (v) => setState(() => filter = filter.copyWith(minRating: v)),
              ),
              SwitchListTile(
                key: const Key('finder-nursing'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Nursing homes only'),
                subtitle: const Text(
                  'Registered for nursing care: what a healthcare assistant (6131) job needs.',
                ),
                value: filter.nursingOnly,
                onChanged: (v) => setState(() => filter = filter.copyWith(nursingOnly: v)),
              ),
              SwitchListTile(
                key: const Key('finder-licensed'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Licensed sponsors only'),
                value: filter.licensedOnly,
                onChanged: (v) => setState(() => filter = filter.copyWith(licensedOnly: v)),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Exclude areas'),
                subtitle: Text(
                  areas.isEmpty ? 'None. Add local authorities to leave out.' : areas.join(', '),
                ),
                trailing: TextButton(onPressed: () => _editAreas(areas), child: const Text('Edit')),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  key: const Key('finder-search'),
                  onPressed: busy ? null : _search,
                  icon: busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.search),
                  label: const Text('Find employers'),
                ),
              ),
              if (error != null) ...[const SizedBox(height: 8), StatusLabel(Status.warning, error!)],
              const SizedBox(height: 16),
              if (found case final list?)
                if (list.isEmpty)
                  const EmptyState(
                    icon: Icons.search_off,
                    title: 'No employers found',
                    message: 'Try a longer distance, a lower rating, or turn off "Licensed sponsors only".',
                  )
                else ...[
                  Text('${list.length} employers', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 8),
                  for (final p in list) CareProviderCard(p, stance: stances[sponsorKey(p.name)] ?? p.stance),
                ],
              const SizedBox(height: 12),
              Text(
                '$cqcCredit $postcodesCredit',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _editAreas(List<String> areas) async {
    final c = TextEditingController(text: areas.join('\n'));
    await showFormDialog(
      context,
      title: 'Exclude areas',
      fields: (_) => [
        Field(
          c,
          'Local authorities to leave out',
          lines: 4,
          helper: 'One per line, as CQC names them (for example "Exampleshire"). Kept on all your devices.',
        ),
      ],
      onSave: () async {
        await ref.mutate((s) => s.book.setExcludeAreas(linesIn(c)));
        return null;
      },
    );
  }
}

/// One provider in the finder.
class CareProviderCard extends ConsumerWidget {
  const CareProviderCard(this.p, {super.key, this.stance});
  final CareProvider p;
  final EmployerStance? stance;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final first = p.near.first.location;
    final rating = p.bestRating.isEmpty ? 'Not yet rated' : p.bestRating;
    final areaOn = ref.watch(areaProfileOnProvider).value ?? false;
    return SectionCard(
      title: p.name,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              StatusPill(
                '${p.miles.toStringAsFixed(1)} miles',
                status: Status.info,
                icon: Icons.place_outlined,
              ),
              StatusPill(
                'CQC: $rating',
                status: ratingRank(p.bestRating) >= 2 ? Status.good : Status.info,
                icon: Icons.verified_outlined,
              ),
              StatusPill('${p.services} ${p.services == 1 ? 'service' : 'services'}', status: Status.info),
              if (p.nursing) const StatusPill('Nursing care', status: Status.info),
              if (p.careHome) const StatusPill('Care home', status: Status.info),
              if (p.sponsor case final s?)
                StatusPill(
                  s.bRated ? 'Licensed sponsor (B-rated)' : 'Licensed sponsor',
                  status: s.bRated ? Status.warning : Status.good,
                )
              else
                const StatusPill('Not on the sponsor register', status: Status.warning),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${first.locationName}, ${first.town} ${first.postcode}'
            '${p.near.length > 1 ? ' and ${p.near.length - 1} more nearby' : ''}',
            style: t.bodyMedium,
          ),
          Text(p.activities.join(', '), style: t.bodySmall),
          const SizedBox(height: 6),
          StanceLine(p.name, stance: stance),
          if (p.adverts.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Adverts in Udyoga', style: t.labelLarge),
            for (final j in p.adverts.take(5))
              TextButton(
                style: TextButton.styleFrom(alignment: Alignment.centerLeft, padding: EdgeInsets.zero),
                onPressed: () =>
                    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => JobPage(j.id))),
                child: Text(j.title),
              ),
          ],
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (p.websiteUrl.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () => openLink(context, p.websiteUrl),
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: const Text('Website'),
                ),
              OutlinedButton.icon(
                onPressed: () => openLink(context, p.careersSearch),
                icon: const Icon(Icons.work_outline, size: 18),
                label: const Text('Find its careers page'),
              ),
              if (areaOn && first.postcode.isNotEmpty)
                OutlinedButton.icon(
                  key: Key('finder-area-${p.providerId}'),
                  onPressed: () => showAreaProfileSheet(context, first.postcode, title: first.locationName),
                  icon: const Icon(Icons.groups_outlined, size: 18),
                  label: const Text('Who lives nearby'),
                ),
              FilledButton.tonalIcon(
                key: Key('finder-contact-${p.providerId}'),
                onPressed: () => contactEmployer(context, ref, p),
                icon: const Icon(Icons.mail_outline, size: 18),
                label: const Text('Contact'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Starts an email thread with a draft enquiry and opens it. Nothing is
/// sent: the person checks the draft and sends it.
Future<void> contactEmployer(BuildContext context, WidgetRef ref, CareProvider p) async {
  final email = TextEditingController();
  final ok = await showFormDialog(
    context,
    title: 'Ask ${p.name}',
    action: 'Write the draft',
    fields: (_) => [
      const Text(
        'Udyoga starts an email to the employer with a short, polite enquiry about vacancies and '
        'sponsorship. You check it and send it yourself; nothing is sent automatically.',
      ),
      const SizedBox(height: 12),
      Field(
        email,
        'Their email (optional)',
        helper: 'From their website or CQC listing, not from an advert\'s personal address.',
      ),
      if (p.phone.isNotEmpty) Text('Phone (CQC listing): ${p.phone}'),
    ],
    onSave: () async => null,
  );
  if (!ok || !context.mounted) return;
  final id = await ref.mutate(
    (s) async => s.book.startEmployerEnquiry(
      employer: p.name,
      email: email.text,
      phone: p.phone,
      website: p.websiteUrl,
      service: p.near.first.location.locationName,
      name: (await s.book.profile()).name,
      at: DateTime.now().toUtc().toIso8601String(),
    ),
  );
  if (context.mounted) {
    Navigator.of(context).popUntil((r) => r.isFirst);
    openThread(ref, id);
  }
}

/// The person's note of an employer's stance on sponsoring a switch, with
/// a button to change it. Shown in the finder and on every job from that
/// employer.
class StanceLine extends ConsumerWidget {
  const StanceLine(this.employer, {super.key, this.stance});
  final String employer;
  final EmployerStance? stance;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = stance ?? (ref.watch(employerStancesProvider).value ?? const {})[sponsorKey(employer)];
    final status = switch (s?.stance) {
      Stance.supports => Status.good,
      Stance.refuses => Status.serious,
      _ => Status.info,
    };
    return Row(
      children: [
        Flexible(
          child: Tooltip(
            message: s?.note.isNotEmpty ?? false
                ? s!.note
                : 'What you have learned about sponsoring a switch here.',
            child: StatusPill(
              s == null ? 'Sponsorship stance: not known' : s.summary,
              status: status,
              icon: Icons.handshake_outlined,
            ),
          ),
        ),
        TextButton(
          key: Key('stance-edit-$employer'),
          onPressed: () => editStance(context, ref, employer, s),
          child: Text(s == null ? 'Note stance' : 'Update'),
        ),
      ],
    );
  }
}

/// Notes what [employer] said about sponsoring a switch.
Future<void> editStance(BuildContext context, WidgetRef ref, String employer, EmployerStance? s) async {
  var stance = s?.stance ?? Stance.unknown;
  final day = TextEditingController(text: s?.day ?? today());
  final source = TextEditingController(text: s?.source ?? '');
  final note = TextEditingController(text: s?.note ?? '');
  await showFormDialog(
    context,
    title: 'Sponsorship stance: $employer',
    fields: (setState) => [
      Choice<Stance>(
        label: 'What they said',
        value: stance,
        options: {for (final v in Stance.values) v: v.label},
        onChanged: (v) => setState(() => stance = v),
      ),
      Field(day, 'On (yyyy-MM-dd)'),
      Field(source, 'Source', hint: 'Email from HR, phone call, their website'),
      Field(note, 'Note', lines: 2),
    ],
    onSave: () async {
      if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day.text.trim())) return 'Give the day as yyyy-MM-dd.';
      await ref.mutate(
        (x) => x.book.saveEmployerStance(
          EmployerStance(
            id: s?.id ?? '',
            employer: employer,
            stance: stance,
            day: day.text.trim(),
            source: source.text,
            note: note.text,
            created: s?.created ?? '',
          ),
        ),
      );
      return null;
    },
  );
}

/// The stance line on a job page, for UK jobs with an employer.
class JobStanceLine extends StatelessWidget {
  const JobStanceLine(this.job, {super.key});
  final Job job;

  @override
  Widget build(BuildContext context) {
    if (job.company.trim().isEmpty || (job.country.isNotEmpty && job.country != 'GB')) {
      return const SizedBox.shrink();
    }
    return Padding(padding: const EdgeInsets.only(bottom: 8), child: StanceLine(job.company));
  }
}

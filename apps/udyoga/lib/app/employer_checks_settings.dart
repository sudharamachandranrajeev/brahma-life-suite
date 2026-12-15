import 'dart:io';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/companies_house.dart';
import '../domain/cqc.dart';
import '../ui/common.dart';
import '../ui/kit/status_bridge.dart';
import 'background.dart';
import 'providers.dart';

/// "24 MB".
String megabytes(int bytes) => '${(bytes / 1000000).round()} MB';

/// Settings: CQC data for the care employer checks (opt-in download) and
/// the optional Companies House key.
class EmployerChecksCard extends ConsumerWidget {
  const EmployerChecksCard({super.key, this.phone});

  /// Phones download on Wi-Fi only, through WorkManager. Null: this
  /// platform (Android is a phone).
  final bool? phone;

  bool get _phone => phone ?? Platform.isAndroid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(cqcStatusProvider).value;
    final ch = ref.watch(companiesHouseProvider).value;
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final ready = status?.ready ?? false;
    return SectionCard(
      title: 'Care employer checks (UK)',
      hint: 'settings.employerChecks',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'For care jobs, Udyoga can check whether an employer on the sponsor register is also registered '
            'with the Care Quality Commission (CQC). A care worker sponsor in England must be. This needs '
            "CQC's public list of care locations on this device.",
          ),
          const SizedBox(height: 8),
          if (status != null)
            Text(switch (status) {
              CqcStatus(running: true) => 'Downloading and reading the CQC data…',
              CqcStatus(waiting: true) => 'Waiting for Wi-Fi to download the CQC data.',
              CqcStatus(ready: true) =>
                'CQC data: ${status.locations} care locations, read on ${status.loaded}. Udyoga looks for '
                    "CQC's new monthly file once a week${_phone ? ', on Wi-Fi only' : ''}.",
              _ => 'CQC data: not downloaded.',
            }, style: t.bodyMedium),
          if (status != null && status.error.isNotEmpty)
            Text(status.error, style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error)),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                key: const ValueKey('settings.cqc.download'),
                onPressed: status == null || status.running ? null : () => _download(context, ref),
                child: Text(ready ? 'Update now' : 'Download CQC data'),
              ),
              if (ready || (status?.consent ?? false))
                TextButton(
                  key: const ValueKey('settings.cqc.remove'),
                  onPressed: () => _remove(context, ref),
                  child: const Text('Remove'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            ch == null
                ? 'Companies House (optional): add your own free key to see when a company was set up, whether '
                      'it is still active and what it does.'
                : 'Companies House is on, with your key.',
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const ValueKey('settings.companiesHouse'),
              onPressed: () => _editKey(context, ref),
              child: Text(ch == null ? 'Add Companies House key' : 'Change key'),
            ),
          ),
          Text(cqcCredit, style: t.bodySmall?.copyWith(color: muted)),
        ],
      ),
    );
  }

  Future<void> _download(BuildContext context, WidgetRef ref) async {
    final store = await ref.read(cqcStoreProvider.future);
    if (store == null || !context.mounted) return;
    // The file's size, for the consent: from the server when it says.
    final found = await runAi(
      context,
      title: 'CQC data',
      status: 'Finding this month\'s file…',
      task: (_) async {
        final file = await store.currentFile();
        return (file, await store.sizeOf(file));
      },
    );
    if (found == null || !context.mounted) return;
    final (file, size) = found;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Download the CQC data?'),
        content: SizedBox(
          width: 440,
          child: Text(
            [
              "Udyoga will download CQC's list of registered care locations (about ${megabytes(size)}) from "
                  'cqc.org.uk and keep a small table of it on this device. It is public data under the Open '
                  'Government Licence. Nothing about you is sent.',
              if (_phone)
                'On a phone it waits for Wi-Fi, so it never uses mobile data. It then looks for a new '
                    'monthly file once a week, on Wi-Fi only.'
              else
                'Reading it takes a minute or so. Udyoga then looks for a new monthly file once a week.',
            ].join('\n\n'),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Not now')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(_phone ? 'Download on Wi-Fi' : 'Download (${megabytes(size)})'),
          ),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    await store.setConsent(true);
    if (_phone) {
      await store.setState('waiting');
      await scheduleCqcDownload(on: true, now: true);
      ref.changed();
      if (context.mounted) {
        showToast(context, 'Waiting for Wi-Fi', description: 'The CQC data downloads when you are on Wi-Fi.');
      }
      return;
    }
    if (!context.mounted) return;
    final n = await runAi(
      context,
      title: 'CQC data',
      status: 'Downloading…',
      task: (progress) => store.load(
        file,
        onProgress: (got, total) => progress(
          total == null
              ? 'Downloading… ${megabytes(got)}'
              : 'Downloading… ${(got * 100 / total).round()}% of ${megabytes(total)}',
        ),
      ),
    );
    ref.changed();
    if (n != null && context.mounted) {
      showToast(context, 'CQC data ready', description: '$n care locations.');
    }
  }

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final store = await ref.read(cqcStoreProvider.future);
    if (store == null) return;
    await store.setConsent(false);
    await store.setState('');
    await store.db.delete(store.db.cqcLocations).go();
    await store.db.setLocalSetting(CqcKeys.url, '');
    await store.db.setLocalSetting(CqcKeys.loaded, '');
    if (_phone) await scheduleCqcDownload(on: false);
    if (context.mounted) ref.changed();
  }

  Future<void> _editKey(BuildContext context, WidgetRef ref) async {
    final store = ref.read(sessionProvider).keys.store;
    final key = TextEditingController(text: await store.read(companiesHouseSecret) ?? '');
    if (!context.mounted) return;
    await showFormDialog(
      context,
      title: 'Companies House key',
      fields: (_) => [
        const Subhead('Kept on this device only, never synced'),
        Field(
          key,
          'Companies House API key',
          obscure: true,
          helper: 'Free: register at developer.company-information.service.gov.uk and make a REST key',
        ),
      ],
      onSave: () async {
        await ref.mutate((_) => CompaniesHouse.saveKey(store, key.text));
        return null;
      },
    );
  }
}

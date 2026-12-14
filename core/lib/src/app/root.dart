import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../security/key_backup.dart';
import '../security/key_vault.dart';
import '../ui/widgets.dart';
import 'links.dart';
import 'pairing_dialogs.dart';
import 'providers.dart';
import 'sync_wizard.dart';
import 'update_notice.dart';

/// Wraps an app's home: the first-run choice between keeping data on this
/// device and syncing ([FirstRunSetup]), the new-version banner
/// ([UpdateNotice]), and the setup and pairing links the platform hands
/// over (a scanned pairing code). Every app gets these without code of its own.
class LinkHandler extends ConsumerStatefulWidget {
  const LinkHandler({super.key, required this.child, this.onAppLink});
  final Widget child;

  /// The app's own links (any it knows besides sync's): returns true when it
  /// handled [link], false to leave it to the sync setup and pairing links.
  final Future<bool> Function(BuildContext context, String link)? onAppLink;

  @override
  ConsumerState<LinkHandler> createState() => _LinkHandlerState();
}

class _LinkHandlerState extends ConsumerState<LinkHandler> {
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    final links = PlatformLinks(ref.read(appIdentityProvider));
    links.listen(_open);
    links.initial().then((link) {
      if (link != null) _open(link);
    });
  }

  Future<void> _open(String link) async {
    // One at a time: a second scan while a dialog is up is ignored.
    if (_opening || !mounted) return;
    _opening = true;
    try {
      if (await widget.onAppLink?.call(context, link) ?? false) return;
      if (mounted) await openBrahmaLink(context, ref, link);
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) => UpdateNotice(child: FirstRunSetup(child: widget.child));
}

/// Shown when the app cannot open its keys or database. Nothing is deleted:
/// the user is told what failed and can retry.
class StartupFailure extends StatelessWidget {
  const StartupFailure(
    this.error, {
    super.key,
    required this.appName,
    required this.theme,
    required this.onRetry,
  });
  final Object error;
  final String appName;
  final ThemeData Function(Brightness) theme;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: appName,
    debugShowCheckedModeBanner: false,
    theme: theme(Brightness.light),
    darkTheme: theme(Brightness.dark),
    home: Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.lock_outline, size: 48, color: Status.critical.color),
                  const SizedBox(height: 16),
                  Builder(
                    builder: (context) => Text(
                      '$appName could not open your data',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SelectableText(describeError(error), textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  const Text(
                    'Your data has not been changed or deleted. On Linux, check that the desktop keyring is '
                    'running and unlocked.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  FilledButton(onPressed: onRetry, child: const Text('Try again')),
                  if (error case DatabaseKeyMissing(:final vault)) _KeyRecovery(vault, onRecovered: onRetry),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Under [StartupFailure] when the keychain lost the database key: puts it
/// back from the device's sealed copy (DatabaseKeyBackup) by signing in to
/// the sync account, then starts the app again.
class _KeyRecovery extends StatefulWidget {
  const _KeyRecovery(this.vault, {required this.onRecovered});
  final KeyVault vault;
  final VoidCallback onRecovered;

  @override
  State<_KeyRecovery> createState() => _KeyRecoveryState();
}

class _KeyRecoveryState extends State<_KeyRecovery> {
  late final _backup = DatabaseKeyBackup(widget.vault);
  late final Future<bool> _exists = _backup.exists();

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _exists,
    builder: (context, snap) => switch (snap.data) {
      null => const SizedBox.shrink(),
      true => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: OutlinedButton(
          onPressed: () async {
            final done = await showDialog<bool>(
              context: context,
              builder: (_) => _KeyRecoveryDialog(_backup),
            );
            if (done ?? false) widget.onRecovered();
          },
          child: const Text('Recover with your sync account'),
        ),
      ),
      false => const Padding(
        padding: EdgeInsets.only(top: 12),
        child: Text(
          'This device has no backup of the key: backups are made once the app is signed in to sync.',
          textAlign: TextAlign.center,
        ),
      ),
    },
  );
}

class _KeyRecoveryDialog extends StatefulWidget {
  const _KeyRecoveryDialog(this.backup);
  final DatabaseKeyBackup backup;

  @override
  State<_KeyRecoveryDialog> createState() => _KeyRecoveryDialogState();
}

class _KeyRecoveryDialogState extends State<_KeyRecoveryDialog> {
  final _server = TextEditingController(), _email = TextEditingController();
  final _password = TextEditingController(), _recovery = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.backup.server().then((s) {
      if (s != null && mounted && _server.text.isEmpty) _server.text = s;
    }, onError: (_) {});
  }

  @override
  void dispose() {
    for (final c in [_server, _email, _password, _recovery]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _recover() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.backup.recover(
        server: _server.text.trim(),
        email: _email.text,
        password: _password.text,
        recoveryKey: _recovery.text,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Recover your database key'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Sign in to the sync account this device used. Its key opens the backup kept beside your data.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _server,
            decoration: const InputDecoration(labelText: 'Sync server'),
            keyboardType: TextInputType.url,
            autofillHints: const [AutofillHints.url],
          ),
          TextField(
            controller: _email,
            decoration: const InputDecoration(labelText: 'E-mail'),
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
          ),
          TextField(
            controller: _password,
            decoration: const InputDecoration(labelText: 'Password'),
            obscureText: true,
            autofillHints: const [AutofillHints.password],
          ),
          TextField(
            controller: _recovery,
            decoration: const InputDecoration(labelText: 'Recovery key (only if your password was reset)'),
          ),
          if (_error case final e?) ...[
            const SizedBox(height: 12),
            SelectableText(e, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _busy ? null : _recover, child: Text(_busy ? 'Recovering…' : 'Recover')),
    ],
  );
}

import 'package:flutter/material.dart';

import '../services/sync_service.dart';
import '../theme.dart';
import '../widgets/common.dart';

String relativeTime(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

/// Short status for the Settings tile.
String syncSummary(SyncService s) {
  switch (s.state) {
    case SyncState.notConfigured:
      return 'Not set up in this build';
    case SyncState.signedOut:
      return 'Off · sign in to back up and sync';
    case SyncState.needsPassphrase:
      return 'Almost done · set your passphrase';
    case SyncState.needsAuthorization:
      return 'Needs reconnecting';
    case SyncState.syncing:
      return 'Syncing…';
    case SyncState.error:
      return s.errorMessage ?? 'Sync problem';
    case SyncState.idle:
      final last = s.lastSync;
      return 'On · ${s.email ?? ''}${last == null ? '' : ' · synced ${relativeTime(last)}'}';
  }
}

class SyncScreen extends StatelessWidget {
  const SyncScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final sync = SyncScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Backup & sync')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          const BloomCard(
            color: BloomColors.tealSoft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('🔐', style: TextStyle(fontSize: 26)),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Your data is encrypted on this phone with your passphrase, then saved '
                    'to a hidden Bloom folder in your own Google Drive. Google can’t read it, '
                    'and nobody else can access it. Sign in on another phone to sync.',
                    style: TextStyle(height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _body(context, sync),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, SyncService sync) {
    switch (sync.state) {
      case SyncState.notConfigured:
        return const BloomCard(
          child: Text(
            'Google Drive backup isn’t switched on in this build yet. It needs a Google '
            'Cloud client ID (see “Google Drive backup” in the project README). '
            'Until then, use Settings → Back up to copy your data.',
            style: TextStyle(height: 1.4),
          ),
        );
      case SyncState.signedOut:
        return _SignInCard(sync: sync);
      case SyncState.needsAuthorization:
        return BloomCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Google needs you to allow Bloom to use its Drive folder again'
                '${sync.email == null ? '' : ' (${sync.email})'}.',
                style: const TextStyle(height: 1.4),
              ),
              if (sync.errorMessage != null) _ErrorText(sync.errorMessage!),
              const SizedBox(height: 16),
              FilledButton(onPressed: sync.reauthorize, child: const Text('Reconnect Google Drive')),
              TextButton(onPressed: sync.signOut, child: const Text('Sign out')),
            ],
          ),
        );
      case SyncState.needsPassphrase:
        return _PassphraseCard(sync: sync);
      case SyncState.idle:
      case SyncState.syncing:
      case SyncState.error:
        return _StatusCard(sync: sync);
    }
  }
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(
          text,
          style: const TextStyle(color: BloomColors.roseDeep, fontWeight: FontWeight.w600),
        ),
      );
}

class _SignInCard extends StatefulWidget {
  const _SignInCard({required this.sync});

  final SyncService sync;

  @override
  State<_SignInCard> createState() => _SignInCardState();
}

class _SignInCardState extends State<_SignInCard> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    return BloomCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Sign in with your Google account to keep an encrypted copy of your '
            'cycles and logs, and to sync between phones.',
            style: TextStyle(height: 1.4),
          ),
          if (widget.sync.errorMessage != null) _ErrorText(widget.sync.errorMessage!),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy
                ? null
                : () async {
                    setState(() => _busy = true);
                    await widget.sync.signIn();
                    if (mounted) setState(() => _busy = false);
                  },
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.login),
            label: const Text('Sign in with Google'),
          ),
        ],
      ),
    );
  }
}

class _PassphraseCard extends StatefulWidget {
  const _PassphraseCard({required this.sync});

  final SyncService sync;

  @override
  State<_PassphraseCard> createState() => _PassphraseCardState();
}

class _PassphraseCardState extends State<_PassphraseCard> {
  final _pass = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _pass.dispose();
    _confirm.dispose();
    super.dispose();
  }

  bool get _creating => !widget.sync.remoteExists;

  Future<void> _submit() async {
    final p = _pass.text;
    if (_creating) {
      if (p.length < 8) {
        setState(() => _error = 'Use at least 8 characters.');
        return;
      }
      if (p != _confirm.text) {
        setState(() => _error = "The passphrases don't match.");
        return;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.sync.setPassphrase(p);
    } on WrongPassphrase {
      if (mounted) setState(() => _error = "That passphrase doesn't open your backup.");
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
    if (mounted) setState(() => _busy = false);
  }

  InputDecoration _decoration(String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: BloomColors.blush,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        suffixIcon: IconButton(
          icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
          onPressed: () => setState(() => _obscure = !_obscure),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return BloomCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _creating ? 'Create a backup passphrase' : 'Enter your backup passphrase',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            _creating
                ? 'You’ll need it to restore on a new phone. Nobody — not even us — can '
                    'recover it, so write it down somewhere safe.'
                : 'A Bloom backup already exists in ${widget.sync.email ?? 'this'} Drive. '
                    'Enter the passphrase you chose when you created it.',
            style: const TextStyle(color: BloomColors.muted, height: 1.4),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _pass,
            obscureText: _obscure,
            enableSuggestions: false,
            autocorrect: false,
            decoration: _decoration('Passphrase'),
          ),
          if (_creating) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _confirm,
              obscureText: _obscure,
              enableSuggestions: false,
              autocorrect: false,
              decoration: _decoration('Repeat passphrase'),
            ),
          ],
          if (_error != null) _ErrorText(_error!),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                  )
                : Text(_creating ? 'Turn on backup' : 'Restore and sync'),
          ),
          TextButton(onPressed: widget.sync.signOut, child: const Text('Use a different account')),
        ],
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.sync});

  final SyncService sync;

  @override
  Widget build(BuildContext context) {
    final syncing = sync.state == SyncState.syncing;
    final last = sync.lastSync;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BloomCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    sync.state == SyncState.error ? Icons.cloud_off : Icons.cloud_done,
                    color: sync.state == SyncState.error ? BloomColors.roseDeep : BloomColors.tealDeep,
                    size: 30,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          syncing
                              ? 'Syncing…'
                              : (sync.state == SyncState.error ? 'Sync problem' : 'Backup is on'),
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          sync.email ?? '',
                          style: const TextStyle(color: BloomColors.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                last == null ? 'Not synced yet' : 'Last synced ${relativeTime(last)}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              if (sync.state == SyncState.error && sync.errorMessage != null)
                _ErrorText(sync.errorMessage!),
              const SizedBox(height: 6),
              const Text(
                'Bloom syncs when you open it and a few seconds after each change.',
                style: TextStyle(fontSize: 12, color: BloomColors.muted),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: syncing ? null : sync.syncNow,
                  icon: const Icon(Icons.sync),
                  label: const Text('Sync now'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        BloomCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.logout),
                title: const Text('Sign out on this phone'),
                subtitle: const Text('Your Drive backup is kept'),
                onTap: sync.signOut,
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: BloomColors.roseDeep),
                title: const Text(
                  'Delete backup from Google Drive',
                  style: TextStyle(color: BloomColors.roseDeep, fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('Data on this phone is kept'),
                onTap: () => _confirmDelete(context),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Drive backup?'),
        content: const Text(
          'This removes Bloom’s encrypted backup from your Google Drive and signs you out. '
          'Your data on this phone stays.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: BloomColors.roseDeep)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await sync.deleteRemoteBackup();
      messenger.showSnackBar(const SnackBar(content: Text('Drive backup deleted.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not delete: $e')));
    }
  }
}

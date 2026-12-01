import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/cycle_store.dart';
import '../data/settings.dart';
import '../logic/dates.dart';
import '../services/biometric_service.dart';
import '../services/flo_import.dart';
import '../services/notification_service.dart';
import '../services/sync_service.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'lock_screen.dart';
import 'sync_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sync = SyncScope.of(context);
    final s = store.settings;
    final time = TimeOfDay(
      hour: s.dailyReminderMinutes ~/ 60,
      minute: s.dailyReminderMinutes % 60,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
        children: [
          _Section(
            title: 'Profile',
            children: [
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: const Text('Name'),
                subtitle: Text(s.name.isEmpty ? 'Not set' : s.name),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _editName(context, store),
              ),
            ],
          ),
          _Section(
            title: 'Cycle',
            footer:
                'Used for predictions until you have logged a few cycles. After that Bloom learns from your history.',
            children: [
              _StepperTile(
                title: 'Cycle length',
                value: s.cycleLength,
                min: 18,
                max: 60,
                onChanged: (v) => store.updateSettings((x) => x.cycleLength = v),
              ),
              _StepperTile(
                title: 'Period length',
                value: s.periodLength,
                min: 1,
                max: 12,
                onChanged: (v) => store.updateSettings((x) => x.periodLength = v),
              ),
              _StepperTile(
                title: 'Luteal phase',
                subtitle: 'Days from ovulation to period (usually 14)',
                value: s.lutealLength,
                min: 9,
                max: 17,
                onChanged: (v) => store.updateSettings((x) => x.lutealLength = v),
              ),
            ],
          ),
          _Section(
            title: 'Reminders',
            children: [
              SwitchListTile(
                secondary: const Icon(Icons.water_drop_outlined),
                title: const Text('Period is coming'),
                value: s.periodReminder,
                onChanged: (v) => _toggleReminder(store, v, (x) => x.periodReminder = v),
              ),
              if (s.periodReminder)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Row(
                    children: [
                      const Text('Remind me', style: TextStyle(color: BloomColors.muted)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SegmentedButton<int>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: 1, label: Text('1 day')),
                            ButtonSegment(value: 2, label: Text('2 days')),
                            ButtonSegment(value: 3, label: Text('3 days')),
                          ],
                          selected: {s.periodReminderDaysBefore.clamp(1, 3).toInt()},
                          onSelectionChanged: (sel) => store.updateSettings(
                            (x) => x.periodReminderDaysBefore = sel.first,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              SwitchListTile(
                secondary: const Icon(Icons.spa_outlined),
                title: const Text('Fertile window starts'),
                value: s.fertileReminder,
                onChanged: (v) => _toggleReminder(store, v, (x) => x.fertileReminder = v),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.edit_note),
                title: const Text('Daily check-in'),
                subtitle: const Text('A gentle nudge to log symptoms'),
                value: s.dailyReminder,
                onChanged: (v) => _toggleReminder(store, v, (x) => x.dailyReminder = v),
              ),
              if (s.dailyReminder)
                ListTile(
                  leading: const Icon(Icons.schedule),
                  title: const Text('Check-in time'),
                  trailing: Text(
                    time.format(context),
                    style: const TextStyle(fontWeight: FontWeight.w700, color: BloomColors.roseDeep),
                  ),
                  onTap: () async {
                    final picked = await showTimePicker(context: context, initialTime: time);
                    if (picked != null) {
                      store.updateSettings(
                        (x) => x.dailyReminderMinutes = picked.hour * 60 + picked.minute,
                      );
                    }
                  },
                ),
            ],
          ),
          _Section(
            title: 'Privacy & security',
            footer: 'Your data is stored on this phone. Bloom has no ads and no analytics, and only '
                'connects to the internet for the optional encrypted Google Drive backup.',
            children: [
              SwitchListTile(
                secondary: const Icon(Icons.lock_outline),
                title: const Text('App lock (PIN)'),
                subtitle: const Text('Ask for a PIN when opening Bloom'),
                value: store.hasPin,
                onChanged: (v) => _togglePin(context, store, v),
              ),
              if (store.hasPin) _BiometricTile(store: store),
              if (store.hasPin)
                ListTile(
                  leading: const Icon(Icons.password),
                  title: const Text('Change PIN'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _changePin(context),
                ),
            ],
          ),
          _Section(
            title: 'Backup & sync',
            children: [
              ListTile(
                leading: Icon(
                  sync.ready ? Icons.cloud_done_outlined : Icons.cloud_outlined,
                  color: sync.ready ? BloomColors.tealDeep : null,
                ),
                title: const Text('Google Drive backup'),
                subtitle: Text(syncSummary(sync)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const SyncScreen()),
                ),
              ),
            ],
          ),
          _Section(
            title: 'Your data',
            children: [
              ListTile(
                leading: const Icon(Icons.move_down),
                title: const Text('Import from Flo'),
                subtitle: const Text('Use the data export Flo emails you'),
                onTap: () => _importFlo(context, store),
              ),
              ListTile(
                leading: const Icon(Icons.upload_outlined),
                title: const Text('Copy backup'),
                subtitle: const Text('Copy all your data to the clipboard'),
                onTap: () => _backup(context, store),
              ),
              ListTile(
                leading: const Icon(Icons.download_outlined),
                title: const Text('Restore from backup'),
                subtitle: const Text('Paste a Bloom backup'),
                onTap: () => _restore(context, store),
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: BloomColors.roseDeep),
                title: const Text(
                  'Delete all data',
                  style: TextStyle(color: BloomColors.roseDeep, fontWeight: FontWeight.w600),
                ),
                onTap: () => _deleteAll(context, store),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Center(child: BloomLogo(size: 44, onRose: true)),
          const SizedBox(height: 8),
          const Center(
            child: Text('Bloom 1.1', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 6),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              'Predictions are estimates and are not a method of contraception. '
              'Bloom does not provide medical advice.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: BloomColors.muted, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleReminder(
    CycleStore store,
    bool enable,
    void Function(Settings s) apply,
  ) async {
    if (enable) await NotificationService.requestPermission();
    store.updateSettings(apply);
  }

  Future<void> _editName(BuildContext context, CycleStore store) async {
    final controller = TextEditingController(text: store.settings.name);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Your name'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'Name'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result != null) store.updateSettings((x) => x.name = result);
  }

  Future<void> _togglePin(BuildContext context, CycleStore store, bool enable) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (enable) {
      final ok = await navigator.push<bool>(
        MaterialPageRoute(builder: (_) => const PinSetupScreen()),
      );
      if (ok == true) {
        messenger.showSnackBar(const SnackBar(content: Text('App lock is on.')));
      }
    } else {
      final ok = await navigator.push<bool>(
        MaterialPageRoute(builder: (_) => const PinSetupScreen(verifyOnly: true)),
      );
      if (ok == true) {
        store.clearPin();
        messenger.showSnackBar(const SnackBar(content: Text('App lock is off.')));
      }
    }
  }

  Future<void> _changePin(BuildContext context) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final verified = await navigator.push<bool>(
      MaterialPageRoute(builder: (_) => const PinSetupScreen(verifyOnly: true)),
    );
    if (verified != true) return;
    final changed = await navigator.push<bool>(
      MaterialPageRoute(builder: (_) => const PinSetupScreen()),
    );
    if (changed == true) {
      messenger.showSnackBar(const SnackBar(content: Text('PIN changed.')));
    }
  }

  Future<void> _backup(BuildContext context, CycleStore store) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: store.exportBackup()));
    messenger.showSnackBar(const SnackBar(
      content: Text(
        'Backup copied. Paste it somewhere safe, like a private note or an email to yourself.',
      ),
    ));
  }

  Future<void> _restore(BuildContext context, CycleStore store) async {
    final messenger = ScaffoldMessenger.of(context);
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    if (!context.mounted) return;
    final controller = TextEditingController(text: clip?.text ?? '');
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore from backup'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'This replaces all data in Bloom with the backup below.',
              style: TextStyle(color: BloomColors.muted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              minLines: 4,
              maxLines: 8,
              style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
              decoration: const InputDecoration(
                hintText: 'Paste your backup here',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (text == null) return;
    final ok = store.importBackup(text);
    messenger.showSnackBar(SnackBar(
      content: Text(ok ? 'Backup restored.' : "That doesn't look like a Bloom backup."),
    ));
  }

  Future<void> _importFlo(BuildContext context, CycleStore store) async {
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) => messenger.showSnackBar(SnackBar(content: Text(text)));
    final XFile? file;
    try {
      file = await openFile();
    } catch (e) {
      say('Could not open the file picker.');
      return;
    }
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!context.mounted) return;
    FloImportResult result;
    try {
      final json = await _readFloJson(context, bytes);
      if (json == null) return;
      result = FloImporter.parse(json, defaultPeriodLength: store.settings.periodLength);
    } on FormatException catch (e) {
      say(e.message);
      return;
    }
    if (!context.mounted) return;
    final shift = await showDialog<int>(
      context: context,
      builder: (_) => _FloPreviewDialog(result: result),
    );
    if (shift == null) return;
    final added = store.importPeriods(result.shifted(shift).periods);
    say(added == 0
        ? 'Those periods are already in Bloom.'
        : 'Imported ${plural(result.periods.length, 'period')} from Flo. Predictions now use your history.');
  }

  Future<String?> _readFloJson(BuildContext context, List<int> bytes) async {
    String? password;
    for (var attempt = 0; attempt < 5; attempt++) {
      try {
        return FloImporter.extractJson(bytes, password: password);
      } on FloPasswordNeeded catch (e) {
        if (!context.mounted) return null;
        password = await _askPassword(context, wrong: e.wrongPassword);
        if (password == null) return null;
      }
    }
    return null;
  }

  Future<String?> _askPassword(BuildContext context, {required bool wrong}) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('File password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              wrong
                  ? 'That password didn’t work. Try again.'
                  : 'Flo protects the export with a password. You’ll find it in Flo’s email.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              obscureText: true,
              decoration: const InputDecoration(hintText: 'Password'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Open'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteAll(BuildContext context, CycleStore store) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete all data?'),
        content: const Text(
          'This permanently erases every period, log and setting on this phone. '
          'A Google Drive backup, if you have one, is not deleted.',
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
    if (confirmed == true) await store.eraseAll();
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children, this.footer});

  final String title;
  final List<Widget> children;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 8, bottom: 8),
            child: Text(
              title.toUpperCase(),
              style: const TextStyle(
                fontSize: 12,
                letterSpacing: 1.1,
                fontWeight: FontWeight.w700,
                color: BloomColors.muted,
              ),
            ),
          ),
          BloomCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: children),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Text(
                footer!,
                style: const TextStyle(fontSize: 12, color: BloomColors.muted, height: 1.4),
              ),
            ),
        ],
      ),
    );
  }
}

class _StepperTile extends StatelessWidget {
  const _StepperTile({
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 16)),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: const TextStyle(fontSize: 12, color: BloomColors.muted),
                  ),
              ],
            ),
          ),
          NumberStepper(
            value: value,
            min: min,
            max: max,
            suffix: 'days',
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}


/// Shows what was found in the Flo export before importing.
/// Pops the number of days to shift (0 or 1), or null if cancelled.
class _FloPreviewDialog extends StatefulWidget {
  const _FloPreviewDialog({required this.result});

  final FloImportResult result;

  @override
  State<_FloPreviewDialog> createState() => _FloPreviewDialogState();
}

class _FloPreviewDialogState extends State<_FloPreviewDialog> {
  bool _shift = false;

  @override
  Widget build(BuildContext context) {
    final r = widget.result.shifted(_shift ? 1 : 0);
    final latest = r.periods.last;
    return AlertDialog(
      title: Text('Found ${plural(r.periods.length, 'period')}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('From ${fmtMonthShort(r.first)} to ${fmtMonthShort(r.last)}.'),
          const SizedBox(height: 8),
          Text(
            'Most recent: ${fmtShort(latest.start)} – ${fmtShort(latest.end)}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (r.skipped > 0) ...[
            const SizedBox(height: 8),
            Text('${r.skipped == 1 ? '1 entry' : '${r.skipped} entries'} could not be read and will be skipped.'),
          ],
          const SizedBox(height: 12),
          const Text(
            'Check the most recent period matches Flo. If every date is one day early, tick this:',
            style: TextStyle(color: BloomColors.muted, fontSize: 13, height: 1.35),
          ),
          CheckboxListTile(
            value: _shift,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Move all dates one day later'),
            onChanged: (v) => setState(() => _shift = v ?? false),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(96, 44)),
          onPressed: () => Navigator.pop(context, _shift ? 1 : 0),
          child: const Text('Import'),
        ),
      ],
    );
  }
}


/// "Unlock with fingerprint" switch, shown when a PIN is set.
class _BiometricTile extends StatefulWidget {
  const _BiometricTile({required this.store});

  final CycleStore store;

  @override
  State<_BiometricTile> createState() => _BiometricTileState();
}

class _BiometricTileState extends State<_BiometricTile> {
  late final Future<bool> _available = BiometricService.available();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _available,
      builder: (context, snap) {
        final available = snap.data ?? false;
        final on = widget.store.settings.biometricUnlock;
        return SwitchListTile(
          secondary: const Icon(Icons.fingerprint),
          title: const Text('Unlock with fingerprint or face'),
          subtitle: Text(
            available || on
                ? 'Your PIN still works as a backup'
                : 'Set up a fingerprint or face unlock in your phone settings first',
          ),
          value: on,
          onChanged: !available && !on
              ? null
              : (v) async {
                  if (v) {
                    // Confirm it works before turning it on.
                    final ok = await BiometricService.authenticate(
                      reason: 'Confirm to use fingerprint unlock for Bloom',
                    );
                    if (!ok) return;
                  }
                  widget.store.updateSettings((s) => s.biometricUnlock = v);
                },
        );
      },
    );
  }
}

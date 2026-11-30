import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/cycle_store.dart';
import '../data/settings.dart';
import '../services/notification_service.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'lock_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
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
            footer: 'Your data is stored only on this phone. Bloom has no account, no ads and no analytics.',
            children: [
              SwitchListTile(
                secondary: const Icon(Icons.lock_outline),
                title: const Text('App lock (PIN)'),
                subtitle: const Text('Ask for a PIN when opening Bloom'),
                value: store.hasPin,
                onChanged: (v) => _togglePin(context, store, v),
              ),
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
            title: 'Your data',
            children: [
              ListTile(
                leading: const Icon(Icons.upload_outlined),
                title: const Text('Back up'),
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
            child: Text('Bloom 1.0', style: TextStyle(fontWeight: FontWeight.w700)),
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

  Future<void> _deleteAll(BuildContext context, CycleStore store) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete all data?'),
        content: const Text(
          'This permanently erases every period, log and setting on this phone. '
          'Make a backup first if you might want it later.',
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

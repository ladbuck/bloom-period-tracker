import 'package:flutter/material.dart';

import '../logic/dates.dart';
import '../services/notification_service.dart';
import '../theme.dart';
import '../widgets/common.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const _pages = 5;

  final _controller = PageController();
  final _name = TextEditingController();
  int _page = 0;

  DateTime _lastStart = addDays(todayDate(), -10);
  bool _unknownStart = false;
  int _periodLength = 5;
  int _cycleLength = 28;
  bool _reminders = true;
  bool _finishing = false;

  @override
  void dispose() {
    _controller.dispose();
    _name.dispose();
    super.dispose();
  }

  void _next() {
    FocusScope.of(context).unfocus();
    if (_page < _pages - 1) {
      _controller.nextPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    } else {
      _finish();
    }
  }

  void _back() {
    _controller.previousPage(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _finish() async {
    if (_finishing) return;
    setState(() => _finishing = true);
    final store = StoreScope.read(context);
    if (_reminders) await NotificationService.requestPermission();
    store.completeOnboarding(
      name: _name.text,
      lastPeriodStart: _unknownStart ? null : _lastStart,
      periodLength: _periodLength,
      cycleLength: _cycleLength,
      periodReminder: _reminders,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Back goes to the previous step instead of closing the app.
    return PopScope<Object?>(
      canPop: _page == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _back();
      },
      child: _scaffold(context),
    );
  }

  Widget _scaffold(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 20, 0),
              child: Row(
                children: [
                  SizedBox(
                    width: 48,
                    child: _page == 0
                        ? null
                        : IconButton(
                            tooltip: 'Back',
                            icon: const Icon(Icons.arrow_back),
                            onPressed: _back,
                          ),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: (_page + 1) / _pages,
                        minHeight: 6,
                        backgroundColor: BloomColors.roseSoft,
                        color: BloomColors.rose,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _controller,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (p) => setState(() => _page = p),
                children: [
                  _welcome(),
                  _lastPeriod(),
                  _numberPage(
                    title: 'How long does your period usually last?',
                    subtitle: 'Count from the first day of bleeding to the last.',
                    value: _periodLength,
                    min: 1,
                    max: 12,
                    onChanged: (v) => setState(() => _periodLength = v),
                  ),
                  _numberPage(
                    title: 'How long is your cycle usually?',
                    subtitle:
                        'From the first day of one period to the day before the next. Most cycles are 21–35 days.',
                    value: _cycleLength,
                    min: 18,
                    max: 60,
                    onChanged: (v) => setState(() => _cycleLength = v),
                  ),
                  _remindersPage(),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _finishing ? null : _next,
                  child: Text(_page == 0
                      ? 'Get started'
                      : (_page == _pages - 1 ? 'Start tracking' : 'Continue')),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pageBody({required List<Widget> children}) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      );

  Widget _title(String text) => Text(
        text,
        style: const TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w800,
          height: 1.2,
          color: BloomColors.plum,
        ),
      );

  Widget _subtitle(String text) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(
          text,
          style: const TextStyle(fontSize: 15, color: BloomColors.muted, height: 1.4),
        ),
      );

  Widget _welcome() => _pageBody(children: [
        const SizedBox(height: 24),
        const Center(child: BloomLogo(size: 112, onRose: true)),
        const SizedBox(height: 32),
        _title('Welcome to Bloom'),
        _subtitle(
            'Track your period, understand your cycle and see what\'s coming next.'),
        const SizedBox(height: 24),
        const _Bullet(emoji: '📅', text: 'Period, fertile window and ovulation predictions'),
        const _Bullet(emoji: '📝', text: 'Log symptoms, moods, discharge and more'),
        const _Bullet(emoji: '📊', text: 'Insights about your cycle length and patterns'),
        const _Bullet(emoji: '🔒', text: 'Private: everything stays on this phone'),
        const SizedBox(height: 24),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: 'What should we call you? (optional)',
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ]);

  Widget _lastPeriod() {
    final today = todayDate();
    return _pageBody(children: [
      _title('When did your last period start?'),
      _subtitle('Tap the first day of your most recent period.'),
      const SizedBox(height: 12),
      Opacity(
        opacity: _unknownStart ? 0.35 : 1,
        child: IgnorePointer(
          ignoring: _unknownStart,
          child: BloomCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: CalendarDatePicker(
              initialDate: _lastStart,
              firstDate: addDays(today, -120),
              lastDate: today,
              onDateChanged: (d) => setState(() => _lastStart = dateOnly(d)),
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      CheckboxListTile(
        value: _unknownStart,
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        title: const Text("I don't remember"),
        subtitle: const Text('You can log it when your next period starts'),
        onChanged: (v) => setState(() => _unknownStart = v ?? false),
      ),
    ]);
  }

  Widget _numberPage({
    required String title,
    required String subtitle,
    required int value,
    required int min,
    required int max,
    required ValueChanged<int> onChanged,
  }) =>
      _pageBody(children: [
        _title(title),
        _subtitle(subtitle),
        const SizedBox(height: 48),
        Center(
          child: NumberStepper(
            value: value,
            min: min,
            max: max,
            large: true,
            suffix: 'days',
            onChanged: onChanged,
          ),
        ),
        const SizedBox(height: 32),
        const Center(
          child: Text(
            "Not sure? Keep the default — Bloom learns from what you log.",
            textAlign: TextAlign.center,
            style: TextStyle(color: BloomColors.muted),
          ),
        ),
      ]);

  Widget _remindersPage() => _pageBody(children: [
        _title('Get a heads-up before your period'),
        _subtitle(
            'Bloom can remind you a couple of days before your period is due. Reminders are created on your phone — nothing is sent anywhere.'),
        const SizedBox(height: 28),
        BloomCard(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: SwitchListTile(
            value: _reminders,
            onChanged: (v) => setState(() => _reminders = v),
            title: const Text('Period reminders'),
            subtitle: const Text('You can change this any time in Settings'),
          ),
        ),
        const SizedBox(height: 28),
        const Text(
          'Bloom gives estimates based on what you log. It is not a method of '
          'contraception and does not replace medical advice.',
          style: TextStyle(color: BloomColors.muted, fontSize: 13, height: 1.4),
        ),
      ]);
}

class _Bullet extends StatelessWidget {
  const _Bullet({required this.emoji, required this.text});

  final String emoji;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: BloomColors.roseSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(emoji, style: const TextStyle(fontSize: 18)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 15, height: 1.3)),
          ),
        ],
      ),
    );
  }
}

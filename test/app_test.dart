import 'package:bloom/app.dart';
import 'package:bloom/data/cycle_store.dart';
import 'package:bloom/data/day_log.dart';
import 'package:bloom/logic/dates.dart';
import 'package:bloom/screens/insights_screen.dart';
import 'package:bloom/screens/settings_screen.dart';
import 'package:bloom/screens/today_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pixel 7–sized screen so layouts are checked at a realistic size.
void usePhoneScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
}

Future<void> tapNav(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(NavigationDestination, label));
  await tester.pumpAndSettle();
}

/// Lets SnackBar timers finish so no timers are left pending.
Future<void> drain(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 10));
  await tester.pumpAndSettle();
}

Future<CycleStore> seededStore() async {
  final store = await CycleStore.load();
  final t = todayDate();
  store.completeOnboarding(
    name: 'Mira',
    lastPeriodStart: null,
    periodLength: 5,
    cycleLength: 28,
    periodReminder: true,
  );
  final days = <DateTime>{};
  for (final back in [100, 72, 44, 16]) {
    for (var i = 0; i < 5; i++) {
      days.add(addDays(t, -back + i));
    }
  }
  store.setPeriodDays(days);
  for (var i = 1; i <= 20; i++) {
    store.saveLog(
      addDays(t, -i),
      DayLog(
        symptoms: {if (i.isEven) 'cramps' else 'bloating'},
        moods: {'calm'},
        temperature: 36.3 + (i % 5) * 0.08,
        weight: 58 + (i % 3) * 0.4,
      ),
    );
  }
  return store;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('onboarding leads to the Today screen', (tester) async {
    usePhoneScreen(tester);
    final store = await CycleStore.load();
    await tester.pumpWidget(BloomApp(store: store));
    await tester.pumpAndSettle();

    expect(find.text('Welcome to Bloom'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Asha');
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();

    expect(find.text('When did your last period start?'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('How long does your period usually last?'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('6'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('How long is your cycle usually?'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('Get a heads-up before your period'), findsOneWidget);
    await tester.tap(find.text('Start tracking'));
    await tester.pumpAndSettle();

    expect(find.text('Hi, Asha 👋'), findsOneWidget);
    expect(store.settings.onboarded, isTrue);
    expect(store.periodDays.length, 6);
    expect(find.text('Period in'), findsOneWidget);

    // Log a period from the Today screen.
    await tester.tap(find.text('Log period'));
    await tester.pumpAndSettle();
    expect(find.text('Day 1'), findsOneWidget);
    expect(store.periodDays.length, 12);
    await drain(tester);
  });

  testWidgets('every tab renders and symptoms can be logged', (tester) async {
    usePhoneScreen(tester);
    final store = await seededStore();
    await tester.pumpWidget(BloomApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('Hi, Mira 👋'), findsOneWidget);

    // Log today's symptoms.
    await tester.tap(find.text("Today's log"));
    await tester.pumpAndSettle();
    expect(find.text('Menstrual flow'), findsOneWidget);
    await tester.ensureVisible(find.text('Headache'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Headache'));
    await tester.pump();
    await tester.tap(find.descendant(of: find.byType(AppBar), matching: find.text('Save')));
    await tester.pumpAndSettle();
    expect(store.logFor(todayDate()).symptoms, contains('headache'));
    expect(find.text('Headache'), findsOneWidget); // summary pill on Today

    await tapNav(tester, 'Calendar');
    expect(find.text('Edit period'), findsOneWidget);
    await tester.tap(find.text('Edit period'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tap days to mark'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    await tapNav(tester, 'Insights');
    final insightsList = find.descendant(
      of: find.byType(InsightsScreen),
      matching: find.byType(Scrollable),
    );
    // Top to bottom, scrolling as needed.
    for (final label in ['Regular', 'What Bloom has learned', 'Cycle history', 'Your patterns', 'Weight']) {
      await tester.scrollUntilVisible(find.text(label), 300, scrollable: insightsList.first);
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Basal body temperature'), findsOneWidget);

    await tapNav(tester, 'Settings');
    expect(find.text('PROFILE'), findsOneWidget);
    expect(find.text('Cycle length'), findsOneWidget);
    final settingsList = find.descendant(
      of: find.byType(SettingsScreen),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('Google Drive backup'),
      300,
      scrollable: settingsList.first,
    );
    expect(find.text('Import from Flo'), findsOneWidget);
    await tester.tap(find.text('Google Drive backup'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in with Google'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tapNav(tester, 'Today');
    await tester.scrollUntilVisible(
      find.text('Coming up'),
      300,
      scrollable: find
          .descendant(of: find.byType(TodayScreen), matching: find.byType(Scrollable))
          .first,
    );
    expect(find.text('Coming up'), findsOneWidget);
    await drain(tester);
  });

  testWidgets('back goes to Today first, then asks before leaving', (tester) async {
    usePhoneScreen(tester);
    final store = await seededStore();
    await tester.pumpWidget(BloomApp(store: store));
    await tester.pumpAndSettle();

    Future<void> pressBack() async {
      // ignore: invalid_use_of_protected_member
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    await tapNav(tester, 'Insights');
    await pressBack();
    expect(find.text('Hi, Mira 👋'), findsOneWidget);
    expect(find.text('Exit Bloom?'), findsNothing);

    await pressBack();
    expect(find.text('Exit Bloom?'), findsOneWidget);
    await tester.tap(find.text('Stay'));
    await tester.pumpAndSettle();
    expect(find.text('Exit Bloom?'), findsNothing);
    expect(find.text('Hi, Mira 👋'), findsOneWidget);
  });

  testWidgets('app lock asks for the PIN', (tester) async {
    usePhoneScreen(tester);
    final store = await seededStore();
    store.setPin('2580');
    await tester.pumpWidget(BloomApp(store: store));
    await tester.pumpAndSettle();

    expect(find.text('Enter your PIN'), findsOneWidget);
    Future<void> enter(String pin) async {
      for (final d in pin.split('')) {
        await tester.tap(find.text(d).last);
        await tester.pump();
      }
    }

    await enter('1111');
    expect(find.text('Wrong PIN, try again'), findsOneWidget);
    await enter('2580');
    await tester.pumpAndSettle();
    expect(find.text('Enter your PIN'), findsNothing);
    expect(find.text('Hi, Mira 👋'), findsOneWidget);
  });
}

<p align="center"><img src="docs/icon.png" width="112" alt="Bloom icon"></p>

<h1 align="center">Bloom — period & cycle tracker</h1>

<p align="center">A private, offline period tracker for Android, inspired by apps like Flo.<br>
Built with Flutter. The APK is compiled automatically by GitHub Actions.</p>

<p align="center"><b><a href="../../releases/latest">⬇️ Download the latest APK</a></b></p>

---

## Features

- **Today** — a cycle ring showing days until your next period, current period day or how late it is, plus cycle day, phase and pregnancy chance.
- **Predictions** — next periods, fertile window and ovulation for the year ahead, learned from your last 6 cycles (outliers ignored).
- **Calendar** — month view with logged periods, predicted periods (dashed), fertile days and ovulation; tap any day for details.
- **Edit period** — Flo-style editor: tick the days of each period; tapping a new start day fills in your usual period length.
- **Daily log** — flow, 15 symptoms, 13 moods, sex & sex drive, discharge, basal body temperature, weight, water and notes.
- **Insights** — average cycle and period length, regularity, cycle history bars with estimated ovulation, top symptoms and moods, BBT and weight charts.
- **Reminders** — period coming (1–3 days before), fertile window, and a daily check-in, all scheduled on the phone.
- **Privacy** — no account, no internet permission, no analytics. Optional PIN lock. Data is excluded from cloud backups.
- **Backup & restore** — copy all data as JSON to the clipboard and paste it back on any phone.

## Install on your phone

1. Open **[Releases](../../releases/latest)** on your Android phone.
2. Download `Bloom-v…-build….apk`.
3. Open it and allow *Install unknown apps* for your browser/Files app if Android asks.
4. Tap **Install**.

New builds install as updates over old ones (as long as the signing secrets below are set), so your data is kept.

## How the APK is built

`.github/workflows/build-apk.yml` runs on every push to `main`, on tags `v*`, and on demand (*Actions → Build Android APK → Run workflow*):

0. **Unpack** — if a `bloom-source.zip` was uploaded through the GitHub website, it is extracted and committed (so the project can be updated from a phone).
1. **Analyze & test** — `flutter analyze` plus unit tests for the cycle maths and widget tests that click through onboarding, every tab, logging and the PIN lock.
2. **Build** — `flutter build apk --release` with Flutter 3.50 (AGP 9.3, Gradle 9.5, Java 17). The build number is the run number, so each APK can update the previous one.
3. **Publish** — uploads the APK as a workflow artifact and creates a GitHub Release with the APK and its SHA-256 checksum.

### Signing

Android only installs an update if it is signed with the same key as the installed app. Add these two **repository secrets** (*Settings → Secrets and variables → Actions → New repository secret*) so every build uses your key:

| Secret | Value |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | Your `.jks` keystore, base64-encoded (`base64 -w0 upload-keystore.jks`) |
| `ANDROID_KEYSTORE_PASSWORD` | Keystore password |

Optional: `ANDROID_KEY_ALIAS` (defaults to `upload`) and `ANDROID_KEY_PASSWORD` (defaults to the keystore password).

Create a keystore once with:

```bash
keytool -genkeypair -v -keystore upload-keystore.jks -alias upload \
  -keyalg RSA -keysize 2048 -validity 10000
```

Keep the keystore and passwords somewhere safe — if you lose them you can't ship updates to existing installs. Without the secrets the workflow still builds a working APK, signed with a throwaway debug key.

## Develop locally

```bash
flutter pub get
flutter test
flutter run            # with a phone or emulator connected
flutter build apk --release
```

Requires Flutter 3.50+ and JDK 17.

## Project structure

```
lib/
  logic/cycle_engine.dart        cycle grouping, averages, predictions, fertile window
  logic/dates.dart               DST-safe date helpers and formatting
  data/cycle_store.dart          on-device storage, backup/restore, PIN hashing
  data/day_log.dart              daily log model and symptom/mood catalog
  services/notification_service.dart   local reminders
  screens/                       onboarding, today, calendar, edit period, log, insights, settings, lock
  widgets/                       cycle ring, calendar grid, cards
test/                            engine, store and UI tests
android/                         Android project (Kotlin, Gradle KTS)
tool/make_icons.py               regenerates launcher and notification icons
```

## How predictions work

- Consecutive logged days (a one-day gap is allowed) form a period.
- Cycle length = days between period starts, averaged over the last 6 cycles between 15 and 60 days. Until you have history, your settings are used.
- Ovulation is estimated 14 days (configurable luteal phase) before the next period. The fertile window is the 5 days before ovulation, ovulation day and the day after; the 3 days up to ovulation are marked *high* chance.

> **Disclaimer:** Bloom gives estimates from what you log. It is not a method of contraception and does not provide medical advice.

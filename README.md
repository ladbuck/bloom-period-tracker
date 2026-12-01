<p align="center"><img src="docs/icon.png" width="112" alt="Bloom icon"></p>

<h1 align="center">Bloom — period & cycle tracker</h1>

<p align="center">A private, offline period tracker for Android, inspired by apps like Flo.<br>
Built with Flutter. The APK is compiled automatically by GitHub Actions.</p>

<p align="center"><b><a href="../../releases/latest">⬇️ Download the latest APK</a></b></p>

---

## Features

- **Today** — a cycle ring showing days until your next period, current period day or how late it is, plus cycle day, phase and pregnancy chance.
- **Learns from you** — recency-weighted cycle averages that ignore missed logs, a likely date *range* with a confidence level, ovulation detected from basal temperature, LH tests and cervical mucus, your own luteal phase, and symptoms that recur before your period ("cramps likely Dec 10").
- **Calendar** — month view with logged periods, predicted periods (dashed), fertile days and ovulation; tap any day for details.
- **Edit period** — Flo-style editor: tick the days of each period; tapping a new start day fills in your usual period length.
- **Daily log** — flow, LH ovulation test, 15 symptoms, 13 moods, sex & sex drive, discharge, basal body temperature, weight, water and notes.
- **Insights** — average cycle and period length, regularity, what Bloom has learned (confidence, accuracy on your own history, luteal phase), cycle history with detected ovulation, your symptom patterns, BBT and weight charts.
- **Reminders** — period coming (1–3 days before), fertile window, and a daily check-in, all scheduled on the phone.
- **Privacy** — no ads, no analytics, no account needed. Optional PIN lock with fingerprint / face unlock. Internet is used only for the optional encrypted Drive backup.
- **Encrypted Google Drive sync** — sign in with Google; data is encrypted on the phone (AES-256-GCM, key from your passphrase) and stored in Bloom's hidden folder in *your* Drive. Sync between phones, newest change per day wins.
- **Import from Flo** — read the data export Flo emails you (JSON or password-protected zip) and learn from your whole history.
- **Backup & restore** — also copy all data as JSON to the clipboard and paste it back on any phone.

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

## Google Drive backup — one-time setup

Drive sync needs a free Google Cloud project for the app (done once by the developer, not by each user):

1. Go to [console.cloud.google.com](https://console.cloud.google.com), create a project (e.g. *Bloom*).
2. **APIs & Services → Library** → enable **Google Drive API**.
3. **APIs & Services → OAuth consent screen** (Google Auth Platform) → External → app name *Bloom*, your email → add the scope `.../auth/drive.appdata` → **Publish app**. Google lists `drive.appdata` as a non-sensitive scope, so no security review is needed.
4. **Credentials → Create credentials → OAuth client ID → Android**: package `com.ladbuck.bloom`, SHA-1 of your signing key (`keytool -list -v -keystore upload-keystore.jks`).
5. **Create another OAuth client ID → Web application** (no URLs needed). Copy its **client ID**.
6. Put the web client ID in `lib/config.dart` (or pass `--dart-define=GOOGLE_WEB_CLIENT_ID=...`) and rebuild.

The client ID is not secret. Until it is set, the Backup & sync screen says the feature isn't switched on.

## How predictions work

- **Periods**: consecutive logged days (a one-day gap is allowed).
- **Cycle length**: days between period starts, averaged over the last 8 cycles with more weight on recent ones. Cycles outside 15–60 days, and likely missed logs (about double the usual length), are ignored. Until you have history, your settings are used.
- **Range & confidence**: the next period is shown as a range based on how much your cycles vary; confidence rises with more, steadier cycles.
- **Ovulation detection**: a sustained basal temperature rise ("3 over 6": three readings above the highest of the previous six, the third ≥ 0.2 °C higher) → ovulation the day before the rise; a positive LH test → ovulation the next day; otherwise the last day of fertile-quality (egg-white/watery) mucus.
- **Luteal phase**: learned from detected ovulations (ovulation → next period), blended with your setting (14 days by default). Once ovulation is detected in the current cycle, the next period is predicted from it — usually the tightest prediction.
- **Fertile window**: the 5 days before ovulation, ovulation day and the day after (Wilcox et al., NEJM 1995), widened to cover the range of your recent cycle lengths; the 3 days up to ovulation are *high* chance.
- **Patterns**: a symptom or mood counts as a pattern when it appears in the week around your period in at least half (and ≥3) of your recent cycles.
- **Accuracy**: Insights replays your history, predicting each period from the cycles before it, and shows how often it was within 2 days.

> **Disclaimer:** Bloom gives estimates from what you log. It is not a method of contraception and does not provide medical advice.

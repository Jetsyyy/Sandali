# Sandali 🦉⏰

**Isang sandali, isang hakbang.** *(One moment, one step.)*

Sandali (Filipino for "a moment") is a 3D-styled time manager for students and
anyone who wants to use their time better. One Flutter codebase ships as an
**Android APK** and an **installable website (PWA)**.

| Feature | What it does |
| --- | --- |
| **Labeled timers** | Hours, minutes, seconds and a label ("Review Biology Ch. 3"), several at once, a sound per timer, +1 min, quick presets (5/10/15/25/45/60) and your own saved presets, Pomodoro cycles, history with daily and weekly totals |
| **Alarms** | 12h/24h, once, daily, weekdays, weekends or custom days, built-in sounds or **your own music** (MP3/M4A/WAV/OGG/FLAC) with a start point, preview, gradual volume, snooze settings, a math wake-up check, auto-stop, "Rings in 7 hr 25 min" |
| **Planet Race** | A fair random picker for 2 to 20 names with 4 modes: **Winner**, **Top 3 podium**, **Full order** ("who presents first") and **Teams** (2–6 balanced teams). Customize each planet (color, rocky/gas/ringed/icy/lava, face emoji), save lists, 3-2-1 countdown, place badges at the finish line, confetti, "remove winner & race again", share the result as an image, fullscreen for classrooms |
| **Talk to the owl** | Tap the owl (home, timer, progress, side rail) and it hops, hoots softly and answers in a speech bubble: Taglish greetings by time of day, cheering on your running timer, your streak, goal and next exam, owl fun facts, and shortcuts like "Start 25 min". Keep tapping and it gets playful |
| **Owl levels & streaks** | XP for every focused minute, levels with owl ranks (Owlet → Time Sage), a daily streak 🔥, a daily focus goal ring, a 7-day chart and 14 badges (Night owl, Early bird, Deep focus, Week warrior…). Level-ups are celebrated with confetti |
| **Exam countdowns** | "Biology finals in 12 days" on the home screen next to your next alarm, with study tips as the date gets closer |
| **Focus sounds** | Rain, ocean, brown noise, fan and night crickets, generated in-house, looping with a volume slider. They pause on their own while a timer or alarm rings |

---

## Quick start

```bash
flutter pub get
flutter run -d chrome          # website
flutter run -d <android-id>    # phone (USB debugging on)
flutter test test/             # unit tests (race fairness, alarm math, end-time math)
```

Requirements: Flutter stable (tested with 3.50.2 / Dart 3.14), JDK 17 or 21 and the
Android SDK (platform 37) for the APK.

### Build the Android APK

```bash
flutter build apk --release
# → build/app/outputs/flutter-apk/app-release.apk
```

Without signing setup, the release APK uses the debug key. That's fine for
sideloading and testing. To sign properly:

```bash
keytool -genkey -v -keystore android/app/release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias sandali
```

Then create `android/key.properties` (it is git-ignored):

```properties
storeFile=release.jks
storePassword=…
keyAlias=sandali
keyPassword=…
```

### Build the website

```bash
flutter build web --release --no-web-resources-cdn
# → build/web   (serve with any static host)
```

`--no-web-resources-cdn` bundles CanvasKit with the app, so the PWA works
fully offline after the first visit. CanvasKit is the default renderer.

### CI and releases

`.github/workflows/build.yml` runs analyze + tests and builds the APK and the
site on every push. Push a tag such as `v1.1.0` to attach `sandali.apk`
(universal) plus smaller `sandali-arm64.apk` / `sandali-armv7.apk` to a GitHub
Release. The website's "Download the Android app" link points to `sandali.apk`.

### Deploy to Vercel

`vercel.json` + `tool/vercel_build.sh` install Flutter and build the site. Import
the repo on Vercel and deploy; no settings needed.

### Deploy to GitHub Pages (manual)

```bash
flutter build web --release --no-web-resources-cdn --base-href "/sandali/"   # "/<repo-name>/"
cp build/web/index.html build/web/404.html
# push the contents of build/web to a gh-pages branch, e.g.:
git -C build/web init && git -C build/web checkout -b gh-pages && git -C build/web add -A \
  && git -C build/web commit -m deploy && git -C build/web push -f https://github.com/<you>/sandali.git gh-pages
```

For a user site (`<you>.github.io`) or a custom domain, use `--base-href "/"`.

### Deploy to Firebase Hosting

```bash
flutter build web --release --no-web-resources-cdn
firebase deploy --only hosting     # firebase.json is included
```

---

## Project structure

```
lib/
  main.dart                  boot: Hive, platform services, ProviderScope
  app.dart                   theme, splash, responsive shell, ringing overlay, shortcuts
  core/
    models.dart              TimerItem, Alarm, RaceGroup, CustomSound, AppSettings… (JSON)
    storage.dart             Hive boxes (IndexedDB on web), JSON strings
    providers.dart           Riverpod notifiers for every feature
    engine.dart              reliability core: due checks, restore, ringing, sync
    audio.dart               ringing with fallback and fade-in, previews, web audio unlock
    backup.dart              JSON export/import
    stats.dart               XP, levels, streaks, badges (pure Dart, tested)
    owl_talk.dart            what the owl says, based on what you're doing (tested)
    theme.dart, time_utils.dart
  platform/
    platform_services.dart   interfaces: AlarmScheduler, NotificationService,
                             SoundStorage, PlatformHost (+ conditional import)
    android/android_services.dart   exact alarms, notifications, FGS, private files
    web/web_services.dart           Web Worker, Notification API, IndexedDB, title…
  features/
    timers/      timers_screen, timer_editor, timer_detail, history_screen
    alarms/      alarms_screen, alarm_editor, ringing_screen
    planet_race/ race_engine (fair order, teams), planet_painter, race_setup_screen, race_screen
    progress/    level strip, progress page (stats, week chart, goal, badges), level-up celebration
    countdowns/  exam/event countdowns (home strip + manage screen)
    owl/         talking owl: tap → hop, hoot, speech bubble with quick actions
    settings/    settings, reliability check, battery help, sounds manager, permission intro
  widgets/       clay (claymorphism), owl mascot, 3D clock ring, space background,
                 confetti, sound picker
web/             index.html (owl loading screen, SEO/OG), manifest.json, sw.js,
                 timer_worker.js, icons, og-image.png
android/         manifest (permissions, receivers, FGS), MainActivity (volume/brand/
                 autostart helpers), TimeChangeReceiver, raw alarm sounds, icons
tool/            gen_sounds.py (synthesizes built-in sounds), render_icons_test.dart
```

**Platform split.** `platform_services.dart` imports
`web/web_services.dart if (dart.library.io) android/android_services.dart`.
The web build never compiles `dart:io` or Android-only plugins, and the
Android build never compiles `package:web`. Everything else (UI, timer logic,
Planet Race, models) is shared.

---

## How reliability works

**Shared rules**

* A running timer stores its **absolute end time**. An alarm stores its next ring
  time. Remaining time is always `endAt − now`. Nothing counts down by ticking.
* Everything is persisted in Hive, so state survives app kills and page reloads.
* On start (and whenever the app wakes up) the engine checks every end time:
  * ended **less than 10 min ago** and still unanswered → it rings now
  * ended **earlier** → marked finished or missed, and a notice explains it:
    "*Biology finished at 10:32 while Sandali was closed*"
* **Test alarm in 1 minute** is in Settings.

**Android**

* Each timer end and alarm is scheduled with `zonedSchedule` in
  `AndroidScheduleMode.alarmClock` (`AlarmManager.setAlarmClock`). It fires with the
  app closed and in Doze. Weekly alarms use native repeating
  (`dayOfWeekAndTime`).
* The notification plays on the **alarm stream**, uses `FLAG_INSISTENT`, has a
  **full-screen intent** (the activity has `showWhenLocked` and `turnScreenOn`),
  has **Snooze / Dismiss** actions, and `timeoutAfter` handles auto-stop.
* **Custom music when the app is closed:** Android notifications can't play a
  file from app-private storage, so the native alert uses a built-in Sandali
  sound. When the ringing screen opens, the in-app player switches to your
  music (from your start point, with fade-in). If the file fails, the default
  sound plays. **It never rings silently.**
* A foreground service (`specialUse`) shows the live countdown while timers run.
* Re-arming after reboot or update uses the plugin's boot receiver. After a clock or
  timezone change, `TimeChangeReceiver` re-arms everything and the app recalculates
  wall-clock alarms in the new timezone when it is next opened.
* The **Reliability check** screen shows notifications, exact alarms, full-screen
  alerts and battery optimization, each with a Fix button. Battery help includes
  brand-specific steps (Xiaomi, Oppo, Realme, Vivo, Samsung) and an "open
  autostart" shortcut.

**Web**

* `web/timer_worker.js` (a Web Worker) ticks every second, even in background
  tabs. Each tick, `visibilitychange` and window focus trigger a re-check from the
  stored end times.
* The countdown shows in the tab title: `12:34 · Review Biology - Sandali`.
* Sound unlocks on the first tap anywhere, and a "Tap to enable sound" banner
  shows until then.
* Notifications go through the service worker (shown even when the tab is in the
  background). If they are denied, the in-page ringing screen and sound still work.
* A **"Leave site?"** prompt appears while a timer, alarm or ring is active.
* Optional Screen Wake Lock ("Keep screen on while a timer runs").
* The Alarms page explains clearly that the tab must stay open and links to the APK.

---

## Design notes

* **Claymorphism**: `Clay` gives soft double shadows, a glossy top highlight, a
  rim light and a press animation. Light and dark themes use a space palette
  (navy, purple, amber, coral, mint).
* **Mascot**: the owl holding a clock is drawn in code (`widgets/owl.dart`), so it
  is crisp at any size with no asset files. It has 5 moods: idle (blinks), focused
  (reading glasses, eyes down), celebrating (bouncing, sparkles), ringing (flapping
  wings, shaking clock) and sleeping (on breaks, "zzz"). Its clock hands show the
  real time. To use a Rive or Lottie owl later, swap `OwlMascot`'s painter. The
  `OwlMood` API stays the same.
* **3D clock ring**: a perspective-tilted bezel, a recessed face, a glowing
  gradient progress tube and a glossy knob.
* **Planet Race** is drawn with a `CustomPainter` (no game engine needed). It has a
  perspective track, twinkling stars with parallax, a glowing checkered finish and
  3D-shaded planets in 5 styles.
* Large tap targets, tabular numbers, system font scaling and screen-reader
  labels (tested through Flutter's web semantics tree).
* Responsive: bottom navigation on phones; a side navigation rail and
  multi-column layouts from 840 px wide.
* Shortcuts (web/desktop): **Space** start/pause, **R** reset, **N** new timer
  (ignored while typing in a field).

**Planet Race fairness.** `RacePlan.create` draws the whole finishing order
with a Fisher–Yates shuffle on `Random.secure()` *before* the race, so every
order (and every winner, podium and team split) is equally likely. Teams are a
snake draft in finishing order, so sizes differ by at most one. It then builds a position curve for each
planet, `w(v) = v + Σ aₖ·sin(2πkv)/(2πk)` applied to `u^γ`. Each curve is
monotonic and lands exactly on the planned finish time. Planets speed up and slow
down, the winner often comes from behind, and racers cross in exactly the drawn
order. `test/logic_test.dart` and `test/features_test.dart` check monotonicity,
the order, uniform wins and uniform places over 30,000 races.

**XP rules.** 1 XP per focused minute, +10 XP per finished session of 5 min or
more, +5 XP for dismissing an alarm without snoozing. Pomodoro breaks don't
count. Everything is computed from history (`core/stats.dart`), so it survives
backups and restores.

---

## Build phases

| Phase | Scope | Status |
| --- | --- | --- |
| 1 | Timers + reliability | ✅ Web verified in Chromium (title countdown, reload mid-timer restores the right time, background worker ticks). Android code written, not yet run on a device |
| 2 | Alarms + custom music | ✅ Web ringing verified with the 1-minute test alarm. Android exact-alarm path written, needs device testing |
| 3 | Planet Race | ✅ Verified in the browser (11 racers, remove-winner rounds), fairness unit-tested |
| 4 | PWA, 3D polish, mascot | ✅ Manifest, service worker, offline caching, owl loading screen, OG image, icons |

---

## Test checklist

**Android**

- [ ] Timer 30 min with the app in the background → rings on time
- [ ] App swiped away (killed) → timer and alarm still ring
- [ ] Phone locked → full-screen ringing screen over the lock screen
- [ ] Reboot with an alarm set → still rings (boot receiver)
- [ ] Custom MP3 alarm, then delete the original file → still plays (private copy)
- [ ] Phone on silent / media volume 0 → alarm still audible (alarm stream)
- [ ] Change the timezone → repeating alarm rings at the new local time after opening the app
- [ ] Notification Snooze / Dismiss buttons work with the app closed
- [ ] Reliability check is all green after following the Fix buttons
- [ ] Xiaomi/Oppo/Vivo/Realme/Samsung: follow Battery help, then repeat the "killed" test

**Web**

- [ ] Background tab for 30 min → rings on time; the tab title kept updating
- [ ] Minimized window → still rings
- [ ] Reload mid-timer → same remaining time
- [ ] Notification permission denied → in-page alert + sound still work
- [ ] Custom MP3 → reload → still plays (IndexedDB); a file over 20 MB shows a clear error
- [ ] Offline: load once, go offline, reload → app opens
- [ ] Install as an app (Chrome "Install Sandali")
- [ ] Chrome, Firefox and mobile Safari (Safari: notifications only for installed PWAs, iOS 16.4+)

---

## Regenerating assets

```bash
python3 tool/gen_sounds.py .                 # built-in sounds → assets/sounds + android res/raw
python3 tool/gen_ambient.py .                # focus loops → assets/ambient (needs ffmpeg)
flutter test tool/render_icons_test.dart     # owl → web icons, favicon, OG image, Android icons
```

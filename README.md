# Rise: a personal iPhone alarm app

A personal alarm app for iOS 26 or newer. It uses Apple's AlarmKit, so alarms ring like the
built-in Clock app: on the lock screen, through silent mode and Focus.

## Features

- **Custom sounds**: 4 built-in sounds, plus import any MP3/M4A/WAV from the Files app.
- **Gradually louder**: the sound starts quiet and reaches full volume after about 20 seconds.
- **Max volume**: a per-alarm slider (10–100%). It's relative to your phone's ringer volume, so it can
  make an alarm quieter, not louder than the phone allows.
- **Skip next**: long-press a repeating alarm (or use the editor) to skip just its next ring,
  e.g. for a holiday. It keeps repeating after.
- **Snooze limits**: 0–10 snoozes per alarm, 1–30 minutes each. The button shows how many are left.
- **Wake-up checks**:
  - *Math*: easy, medium or hard, 1–10 problems.
  - *Photo match*: photograph a spot away from your bed (sink, coffee machine). To finish, go
    there and photograph it again. After 3 failed tries you can switch to 5 hard math problems instead.
  - iOS always shows a Stop button that no app can remove. So when an alarm with a check is set,
    Rise schedules backup rings in advance, every 2 minutes for 20 minutes after the alarm time.
    Pressing Stop on the lock screen doesn't help: only finishing the check in Rise cancels them.
- **Still awake?**: 2 minutes after the check (adjustable) you get a "Still awake?" notification.
  Tap it, or its *I'm awake* button, within 1 minute (adjustable), or the alarm rings again and you
  redo the check. If notifications are off, the alarm simply rings again, so it fails safe.

## Getting the app file (.ipa)

The app is built in the cloud on GitHub's Mac machines. You don't need a Mac.

1. Every push to `main` starts a build. Go to the repo's **Actions** tab and wait for the run
   to turn green (about 5–10 minutes). You can also start one yourself: Actions → Build IPA → Run workflow.
2. Open the finished run and download **Rise-ipa** under *Artifacts*. Unzip it to get `Rise.ipa`.

## Installing on your iPhone from Windows (Sideloadly)

1. Install **iTunes** (from apple.com, *not* the Microsoft Store version) or the
   **Apple Devices** app, and install **Sideloadly** from sideloadly.io.
2. Connect your iPhone with a cable, unlock it and tap *Trust this computer*.
3. On the iPhone: **Settings → Privacy & Security → Developer Mode** → on (the phone restarts).
4. Open Sideloadly, drag `Rise.ipa` in, enter your Apple ID and click **Start**.
   Use a second Apple ID if you'd rather not use your main one.
5. On the iPhone: **Settings → General → VPN & Device Management** → tap your Apple ID → **Trust**.
6. Open Rise and allow **Alarms** and **Notifications** (and **Camera** when you set up a photo check).

### The 7-day limit

With a free Apple ID the app stops opening after 7 days. Re-run Sideloadly before then
(your alarms and settings are kept). Sideloadly can also refresh it automatically while your
PC is on. A paid Apple Developer account ($99/year) extends this to a year.

**Tip:** set a reminder for day 6, or keep a backup alarm in the Clock app until you trust the setup.

## Project layout

- `project.yml`: project definition (the Xcode project is generated from it by XcodeGen in the cloud build)
- `Rise/Alarm`: AlarmKit scheduling, the Stop/Snooze/Wake-up-check buttons, the re-ring logic
- `Rise/Sound`: sound import and the fade-in processing
- `Rise/Checks`: math and photo-match screens
- `Rise/Views`: alarm list, editor, sound picker

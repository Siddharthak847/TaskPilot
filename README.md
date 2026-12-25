# TaskPilot

A privacy-first, offline Flutter to-do list built to stop people from forgetting things. Every task has a time and an alarm, a forgotten-task checker keeps nudging you until you deal with it, and you can pick any song from your phone for alarms and reminders.

## Privacy & Security

- **100% on-device:** All tasks, settings, and imported audio files stay locally on your device.
- **No accounts or tracking:** No sign-in, no cloud servers, no analytics, and no network calls for your task data.
- **Bundled fonts:** Works completely offline.

## Features

| Area | What it does |
|---|---|
| To-do list | Today, Upcoming, Forgotten, and Done tabs. Five lists, priorities, notes, and repeats (daily, weekdays, weekly). |
| Quick add | `Pay rent tomorrow at 6pm #home !` sets the title, date, time, list, and high priority in one line. |
| Alarms | Exact OS-scheduled alarm at the task time. On Android it opens a full-screen alarm over the lock screen with **Mark done** and **Snooze** buttons. |
| Custom songs | Pick any audio file from your device as the default alarm song, default reminder song, or per-task ringtone, with preview playback. |
| Forgotten-task checker | A task still open after its grace period (5–60 min) triggers a *"Did you forget?"* reminder and up to 4 follow-up nudges. |
| Evening check | A nightly summary of unfinished tasks with **Move all to tomorrow**. |
| Day dial | A 24-hour clock face showing today's tasks as done, upcoming, or forgotten, plus a streak counter. |

## Setup

Requires **Flutter 3.44 or newer**.

```bash
python3 tool/setup.py      # generates & patches Android/iOS native configuration
flutter pub get
flutter test
flutter run                # use a physical device to test alarms
```

To build a release Android APK:

```bash
flutter build apk --release
```

On first launch, open **Settings → Allow notifications & alarms**, then tap **Ring a test alarm in 10 seconds** and lock the phone to verify alarms.

## Project Structure

```text
lib/
  main.dart                    startup, notification taps, in-app ring, lifecycle handling
  models/task.dart             Task, SavedSound, Settings, lists
  logic/rules.dart             pure rules: forgotten checker, repeats, quick-add parser, streak
  state/task_store.dart        ChangeNotifier store + local persistence
  services/
    notifications.dart         channels, permissions, scheduling, background action handler
    sound_service.dart         custom alarm & reminder song import, storage, preview, playback
  ui/
    home_screen.dart           tabs, quick-add bar, next-alarm banner
    ring_screen.dart           full-screen alarm UI with custom song playback
    sheets.dart                settings & evening check sheets
    task_editor.dart           add/edit task sheet
    theme.dart                 light/dark themes and typography
    widgets/
      day_dial.dart            24-hour clock dial
      sound_picker.dart        song picker, preview, and library management
      task_tile.dart           task list row
test/widget_test.dart          unit tests for rules, models, and custom song resolution
tool/setup.py                  native project setup script
```

## Notes for Android

- **Battery optimization:** On devices with aggressive background restrictions, set TaskPilot's battery usage to *No restrictions* so exact alarms are never delayed.
- **Permissions:** Uses `POST_NOTIFICATIONS`, `USE_EXACT_ALARM`, `USE_FULL_SCREEN_INTENT`, `RECEIVE_BOOT_COMPLETED`, and `VIBRATE`.

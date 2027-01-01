# Cadence

A calm planner for your day: events and tasks you can tick off or skip, reminders
that fire at a time **or at a place**, and goals with a deadline that count down
the days and celebrate when you get there. One Flutter codebase for your phone
and your laptop, kept in sync.

**Use it now:** <https://vijethmd.github.io/cadence/> (installable from the
browser) · **Android:** download the APK from the
[latest release](https://github.com/vijethmd/cadence/releases/latest)

<p>
  <img src="docs/screenshots/calendar.jpg" width="62%" alt="Month view on a laptop" />
  <img src="docs/screenshots/phone.jpg" width="22%" alt="Today view on a phone" />
</p>
<p>
  <img src="docs/screenshots/celebration.jpg" width="48%" alt="Goal achieved celebration" />
  <img src="docs/screenshots/goal.jpg" width="48%" alt="Goal detail with pace and chart" />
</p>

## What it does

| | |
|---|---|
| **Plan the day** | A Today view with a progress ring, what is next, overdue items and a seven-day history. A month calendar with an agenda for any day. |
| **Do it or don't** | Tick a task to complete it, or mark it "Won't do" so it stops nagging without pretending it happened. Both can be undone. |
| **Type it like you'd say it** | `Gym tomorrow 6pm for 45 min every week @gym` becomes a weekly 45-minute event at 6 PM tied to your saved Gym place. The parsed details preview as you type. |
| **Reminders by time** | Pick a lead time per task (at start, 5/10/30 minutes, an hour, a day before). Delivered by the operating system, so they arrive when the app is closed. |
| **Reminders by place** | Save places on a map with a radius. A task tied to a place reminds you when you **arrive** or when you **leave**. |
| **Goals** | A target, a unit and a deadline, such as 30,000 steps by 31 January. Log progress, see the pace you need, and get reminders as often as you choose: "12 days left · 18,400 of 30,000 steps · 893 steps a day to finish on time". |
| **Celebration** | Reaching a goal sets off confetti cannons, a ring that draws itself closed and a card that springs in. Respects the system "reduce motion" setting. |
| **Tasks feed goals** | Link a task to a goal with an amount ("Morning run" adds 5 km). Completing it logs the progress; un-ticking takes it back. |
| **Habits** | Repeat daily, on weekdays, weekly or monthly. Each day is tracked separately and streaks are shown. |
| **Every device** | Phone and laptop stay in sync, merge offline edits without losing either side, and each device schedules its own notifications. |
| **Yours** | Works fully offline. Light and dark themes. Export or merge a JSON backup at any time. |

## Running it on your devices

| Device | How |
|---|---|
| Laptop (macOS, Windows, Linux) | Open the [web app](https://vijethmd.github.io/cadence/) and choose **Install** in the browser's address bar to get it in its own window with a dock icon. |
| Android phone | Install `cadence-1.0.0.apk` from the [release page](https://github.com/vijethmd/cadence/releases/latest). |
| iPhone | Open the web app in Safari and use **Share → Add to Home Screen**, or build the native app from source with Xcode. |
| macOS native app | `flutter build macos` (needs Xcode). |

### Turning on sync

Cadence has no server and no account of its own. Your data lives in a **secret
gist in your own GitHub account**.

1. In the app open **Settings → Sync across devices → Create a token**. GitHub
   opens with the only permission needed, `gist`, already selected.
2. Paste the token and press **Connect**.
3. Do the same on each other device with the same token. They find the same
   gist automatically.

Changes are sent a couple of seconds after you make them and other devices pick
them up within about 40 seconds, or immediately when the app is opened.

Things to know: the token is stored on the device in the app's local storage; a
secret gist is not listed publicly but is readable by anyone who has its URL;
and a `gist`-only token cannot touch your repositories.

## What to expect from reminders on each platform

| | Time reminders | Place reminders |
|---|---|---|
| Android | Exact, delivered when the app is closed and after a reboot | Work in the background while a "Place reminders are on" notification is shown |
| iOS / macOS (native build) | Delivered when the app is closed | iOS uses background location; macOS while the app is running |
| Web | Shown while a Cadence tab or installed window is open (browsers cannot schedule notifications for later) | While the app is open |

The operating system limits how many notifications an app may queue, so Cadence
schedules the next 48 and refills the queue every time it is opened.

## How it is built

```
lib/
  core/       Hybrid logical clock, date and distance maths. No dependencies.
  domain/     Task, Goal, Place; recurrence, pace and the quick-add parser. Pure Dart.
  data/       Key-value storage, mergeable collections, snapshot, sync engine, gist backend.
  services/   Reminder planning and delivery; geofencing and location.
  state/      Riverpod providers that connect data and services to the UI.
  ui/         Theme, shell, pages, editors and widgets.
```

Dependencies point one way: `ui → state → services/data → domain → core`. The
rules live in pure, synchronous functions that take a clock as an argument, so
they are tested without a device, a network or real time.

**Local first.** Every change is written to on-device storage (Hive, IndexedDB
on the web) and shown at once. Sync is an optional background step.

**Sync that cannot lose work.** Every record carries a
[hybrid logical clock](lib/core/hlc.dart) stamp. Merging is last-writer-wins per
record, with two refinements: a task's done/skipped marks merge *per day*, and a
goal's progress log is a *set union* with tombstones. So ticking a habit on the
phone while renaming it on the laptop keeps both, and steps logged offline on
two devices add up. Merging is commutative, which is what lets a backend with no
locking converge: if two devices overwrite each other, each notices its data is
missing on the next pass and sends the merged result.

**Swappable backend.** The app needs two operations from a server, "read the
document" and "replace the document" ([`SyncBackend`](lib/data/sync/sync_backend.dart)).
The bundled implementation uses a GitHub gist; Firebase, WebDAV or your own
server would be one new class.

**Reminders are a pure function of the data.**
[`planReminders`](lib/services/notifications/reminder_planner.dart) turns tasks
and goals into the list of notifications due, and the platform's schedule is
replaced with that list whenever anything changes. There is no bookkeeping to
drift out of step. Delivery sits behind `ReminderSink`: OS scheduling on Android,
iOS and macOS, and a timer plus the browser Notification API on the web.

**Geofencing is a small state machine.**
[`GeofenceEngine`](lib/services/location/geofence.dart) turns position fixes into
arrive/leave events, with a margin so GPS jitter at the edge of a radius does
not fire repeatedly, and ignores fixes too vague to trust. The device only
tracks location while a task is actually tied to a place.

## Development

```bash
flutter pub get
flutter run -d chrome        # or an Android device
flutter test                 # 93 tests: domain rules, sync convergence, reminders, geofencing, UI
flutter analyze
python3 tool/generate_icons.py   # redraw the app icon for every platform
```

Built with Flutter 3.38. Pushing to `main` runs the tests and deploys the web
app to GitHub Pages.

## Limits worth knowing

- The iOS and macOS projects are configured (permissions, background modes,
  notification delegate) but have not been compiled or run, because the machine
  this was built on had no Xcode. Expect to sign them in Xcode and possibly
  adjust details.
- The Android APK is signed with a debug key. It installs and runs, but a Play
  Store release needs your own signing key.
- Place reminders on Android rely on a foreground service rather than OS-level
  geofences, so they stop if the app is force-closed.
- Sync is near-real-time (polling), not instant push.
- Sync is covered by tests against a simulated GitHub (two devices converging,
  conflicts, offline edits) and the live API's behaviour was checked by hand,
  but the first full run with a real token will be yours.
- Browser notifications only arrive while the Cadence tab is open.

## Licence

MIT. Inter typeface under the SIL Open Font License. Map data ©
OpenStreetMap contributors.

# FieldLog

*Your fieldwork, always saved.*

A Flutter app for logging shop visits on unreliable connections. Each visit is stored on the phone before the first upload attempt.

[Watch the Android demo](docs/demo.mp4)

## Run

Use Flutter stable with Dart 3.13.3 or a compatible newer 3.x SDK. Set up an Android device or emulator, or an iOS simulator with Xcode. From the project root with one mobile target available, run

```sh
flutter run
```

Flutter resolves packages automatically. No credentials, API keys or backend are needed. For multiple devices use `flutter run -d <device-id>`. The app targets Android and iOS. The other Flutter scaffolds have no configured storage support.

## Try it

- Tap **Log visit**, enter a shop, choose one of four outcomes and optionally add a note. The form closes after SQLite commits. Today's newest visits appear first, with counts, times and individual sync states. The theme follows the system.
- Choose **⋮ → Simulate offline**. Save a visit and look for **Pending**. The top indicator still reports device connectivity. Choose **Normal** to resume uploads.
- To test persistence independently of demo mode, disable mobile data and Wi-Fi, save, force-stop and reopen the app while still offline. Reconnect and watch the pending visit sync.
- With an empty queue and connectivity, choose **Fail next sync** and save a visit. After about 1.2 seconds it should show **Failed**. Tap **Retry** or **Retry all** to bypass the delay, or wait for automatic recovery. Demo settings reset on process restart.
- To see failure isolation, save two visits in **Simulate offline**, then switch directly to **Fail next sync**. The oldest fails, the second uploads, and the first retries automatically.
- Choose **Server unreachable** while online. Save a visit. Uploads fail repeatedly. Force-stop and relaunch the app or switch to **Normal**. Simply returning from the background keeps the simulation enabled. The stored retry deadline still applies. **Retry all** bypasses it.
- Choose **Lose next acknowledgement** with an empty queue. Save a visit. The fake server records the UUID after about 1.2 seconds, then waits six seconds before reporting a lost response. Force-stop the app about three seconds after saving and reopen it. The interrupted row is replayed with its original UUID. If left running, it fails and then retries automatically.
- Run `flutter test test/sync_service_test.dart` for deterministic crash-boundary, timeout, concurrency and backoff checks without timing a manual force-stop.

## Design

```mermaid
flowchart LR
  Form[VisitFormBloc] --> Repo[VisitRepository]
  Repo --> DB[(SQLite)]
  Repo -->|change notifications| List[VisitsBloc]
  List -->|startup, resume, network, save, retry| Sync[SyncService]
  Sync -->|read queue and update status| Repo
  Repo -->|UUID key| Remote[FakeRemote]
```

- The two event-driven BLoCs separate form submission from list and connectivity state. Each has dedicated event, state and bloc files in `lib/features/visits/bloc/`. Constructor injection keeps the store, endpoint and clock replaceable. A failed write keeps the draft open. A submission guard handles repeated taps.
- SQLite is the source of truth. UTC epoch milliseconds are queried between consecutive local midnights. The cards, date and status banner use one SQLite read. The summary covers today. The sync queue and banner include every date, so older visits remain eligible.
- One worker processes outstanding rows sequentially. Concurrent requests trigger another pass. It marks a row syncing, waits up to ten seconds for acknowledgement and records success or persists the error, failure count and next retry time. Other rows can proceed. Interrupted uploads return to pending on startup.
- Delays grow from 2 to 4, 8, 16, 32 and then 60 seconds. A timer wakes for the earliest due row. Connectivity is a hint. An available interface can still lead to a failed request. Manual retry bypasses the deadline only for the failed attempts visible when tapped. Retries run while the app is active and resume on reopening. There is no OS-managed background worker.
- The local stub inserts an ID into a separate `demo_receipts` table with a unique primary key. Repeated IDs are acknowledged without a second insert. Receipt and client status are separate commits, so a crash between them is recoverable. Delivery is at least once. Receipts survive restarts but share the app’s storage and provide no off-device backup. The single worker assumes one app process and small daily queues.

## Verification

```sh
dart format .
flutter analyze
flutter test
```

Checked with Flutter 3.47.4 stable and Dart 3.13.3 on macOS. Formatting completed, analysis reported no issues and all 22 tests passed. Tests exercise the production sync service with an in-memory store, including controlled-time backoff, interrupted uploads and overlapping retries. They also cover validation on short screens, failed writes, duplicate taps, draft navigation, local-day boundaries and the list BLoC with mocked connectivity channels. The automated suite does not open a real SQLite database. Database checks below used the Android emulator.

On the audited Android build, airplane mode with Wi-Fi disabled left the eighth visit pending through a force-stop and offline relaunch. SQLite showed eight visits and seven receipts both times. Reconnecting automatically synced the same ID, leaving eight visits and eight distinct receipts. SQLite integrity checks returned `ok` at all three stages.

Earlier Android emulator checks covered the empty state, validation, rapid taps, online and simulated-offline saves, a device-offline restart with a pending SQLite record, automatic recovery on reconnect, and a failed upload followed by automatic retry. The v1 to v2 upgrade preserved all five existing visits and passed SQLite’s integrity check. With **Server unreachable**, the app showed Online and Failed together, then recovered. A force-stop during **Lose next acknowledgement** left seven receipts with one visit still syncing. Reopening produced seven synced visits and the same receipt count. Manual retry and simultaneous requests were also covered by automated tests. iOS was not run.

## Next steps

First, persist idempotency keys transactionally with visits on a real server so a lost acknowledgement followed by a restart cannot duplicate a visit. Then add OS-managed background work with safe coordination between workers. Photo attachments are outside this version.

Codex assisted with planning, implementation, automated tests, emulator checks and documentation.

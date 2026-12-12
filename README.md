# StepQuest · Step Ingestion

From this folder, run `flutter pub get` and `flutter run` with an Android device selected. Tap **Enable tracking** to request activity access. With permission and a hardware step counter, the first sample sets a baseline. Walk with the app open to see subsequent increases. Denying access leaves the replay available. On devices without a step counter, use **Run replay**.

The Android listener runs while the activity is in the foreground. The device can report additional steps accumulated between sessions. Android stores the last boot count, monotonic event timestamp, cumulative count and daily totals together in private app preferences. Relaunching preserves the baseline. Both a newer boot and a drop in a newer reading start a fresh baseline. Older events are ignored. Each delta belongs to the UTC day of the later sample. A gap spanning midnight cannot be divided exactly from two counter readings.

These are installation-local totals. Opening Progression and daily quest signs in with a private anonymous account. Selecting a walking quest or syncing a claim submits the available UTC totals with activity consent.

## SensorReplay

Tap **Run replay** on a device or emulator. The fixture uses the same checkpoint logic as the sensor and keeps its results in memory. For counts 100, 150, 150, 4 and 14, expect deltas 0, 50, 0, 0 and 10. A late reading of 149 with the earlier timestamp is ignored. The resulting total is 60. Simply adding all six readings gives 567.

To run the same algorithm check on a JDK and the separate Flutter UI test:

```sh
outdir=$(mktemp -d)
javac -d "$outdir" android/app/src/main/java/com/example/stepquest/Checkpoint.java tool/SensorReplay.java
java -cp "$outdir" SensorReplay
flutter test
```

On a physical Android phone, also check permission denial and retry, walk until the counter increases, and close and reopen the app to check the saved total. Device sensor delivery can be delayed.

## Sources and assistance

The implementation follows the [GSU Project 2 StepQuest requirements](https://codd.cs.gsu.edu/~lhenry23/mad/Projects/Project2/fa/v2/index.html) and acceptance test 02 in the team's StepQuest Project Proposal. Codex generated the initial local implementation and verification fixtures. The replay uses synthetic data.

## Shared Firebase project

The default Android build connects to [StepQuest](https://console.firebase.google.com/project/stepquest-gsu-bc26/overview), project ID `stepquest-gsu-bc26`. It uses the registered Android package `com.example.stepquest` and anonymous sign-in. Each installation has its own player. To grant your teammate console access, add their Google account under **Project settings → Users and permissions**.

The shared project uses Blaze billing. Its default Firestore database, rules, index and anonymous Authentication are live. The Firestore-triggered functions `processStepBatch` and `processRewardRequest` run in `us-central1`. Run `flutter run` on an Android device with internet access to use this backend.

A hosted check submitted 500 synthetic steps and a Gatekeeper request using a temporary anonymous account. The server credited 500 steps, spent 500 energy, awarded 10 XP and one rune, and wrote both receipts. The test account and records were removed afterward.

For future backend updates, run `firebase deploy --only functions:processStepBatch,functions:processRewardRequest --project stepquest-gsu-bc26` from the app folder. The demo emulator workflow below remains available for isolated testing.

## Local Firestore backend

From this app directory, install dependencies with `npm --prefix functions ci` using Node 22. With the Firebase CLI and JDK 21 or newer, run the emulator tests:

```sh
firebase emulators:exec --only firestore --project demo-stepquest "npm --prefix functions test"
```

To exercise trigger delivery, run `firebase emulators:start --only firestore,functions --project demo-stepquest`. No production project credentials are required. The Android sensor screen reads device preferences. The progression screen observes Firestore and submits immutable requests.

| Create under users/{uid} | Request fields | Server result |
| --- | --- | --- |
| stepBatches/{id} | tracker, day (YYYY-MM-DD UTC), steps (cumulative credited total for that day) | Anchors the first tracker and credits increases above the stored daily maximum to energy. |
| rewardRequests/{id} | kind = gatekeeper | Spends 500 energy, grants 10 XP and one rune. |
| rewardRequests/{id} | kind = assign, day, cap, consent, rest | Saves a walking or rest quest for that UTC date and explains the selection. |
| rewardRequests/{id} | kind = daily, day | For a server-assigned walking quest at its target, grants 20 XP once and records one guild point when membership is active. |

Generate a stable ID for each submission. A retry can read the original request or receipt. Confirm outcomes from receipts/steps_{id} or receipts/reward_{id}. A queued request is pending until its receipt exists. A rejected request keeps its outcome. A later attempt after eligibility changes needs a new ID. Daily eligibility uses Firestore's UTC document creation time, including when an offline write reaches the server after midnight. Reconcile pending step receipts before requesting a reward that depends on them.

The server owns totals, XP, level, attack, inventory, quest claims, membership, scores and receipts. Avatar options for this starter are scout, mage and knight. The backend uses base level and attack of 1. Gatekeeper uses the proposal's level-one reward at every level until encounter design supplies a new rule version. Guild scores live under each guild, with an index for day and descending points. Guild management and cosmetic unlocks are separate features.

Use a stable per-install tracker identifier. The submitted steps field is sensor-derived input from the client. Daily high-water marks handle retries and out-of-order submissions, but cannot prove the user walked. The starter limits daily input to 100,000 steps and rejects future days. Account recovery or tracker replacement requires a trusted migration.

Codex assisted with the initial rules, transactions and emulator fixtures.

## Progression and daily challenge

For isolated testing, start the demo backend with `firebase emulators:start --only auth,firestore,functions --project demo-stepquest`, then run `flutter run --dart-define=STEPQUEST_EMULATORS=true` on an Android emulator. Open **Progression and daily quest**. The first connection creates an anonymous emulator player. Later launches reuse the account and Firestore's Android disk cache. The emulator address defaults to 10.0.2.2. The default build connects to the shared StepQuest Firebase project.

Each reward transaction records total XP, level, attack, rune count and the receipt ID together. Each 100 XP adds one level and one attack. A cached screen labels its source and enables claims after server confirmation.

Daily selection takes the median of valid totals from the previous seven UTC dates, reduces it by 25% after two misses among the last three outcomes, applies the chosen maximum, and rounds down to a supported target of 500, 1,000, 1,500 or 2,000. Missing, invalid, anomalous and incomplete days are excluded. Android flags days when tracking establishes a baseline, the counter resets or permission is denied. A past daily total without a validity flag is treated as valid for compatibility. Fewer than three valid days, a target below 500, lack of consent or an unresolved anomaly today yields rest. The server keeps one assignment per date. The player can switch an unclaimed walking assignment to rest. Rest does not grant walking XP or guild points.

**BalanceReplay.** Run `node --test functions/test/balance.test.js` or the full Firestore test command above. On the proposal's frozen fixtures both methods offer rest three times. The adaptive rule meets all three walking targets. The fixed rule meets two, missing the 650-step day by assigning 1,000. Both produce zero targets over the cap and zero walking assignments on flagged inputs. These are fixture results.

**ProgressionRestore.** The Firestore suite interrupts a reward before commit and retries it. For the Android offline cold-start test, use fresh demo emulators and a disposable Android virtual device. From this folder:

```sh
flutter build apk --debug --dart-define=STEPQUEST_EMULATORS=true --dart-define=EMULATOR_HOST=127.0.0.1
adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-debug.apk
python3 tool/progression_restore.py emulator-5554
```

Use your emulator serial in both commands. The test requires a single synthetic Auth player and creates its seed profile only if absent. It uses adb reverse, seeds 99 XP and 500 energy, submits a Gatekeeper request, force-stops the app, removes the Firestore connection and opens it again. It checks the cached level, attack, XP, rune count and receipt, restores the connection and compares them with server records. The script accepts an `ADB` executable path if adb is outside PATH.

## Encounter resolution review · December 11

Reviewed the server implementation of Gatekeeper v1 against acceptance test 03. The server reads the player's pre-encounter level and energy, checks the 500-energy cost, and records the rule version and level used in the receipt. The level-one fixture grants 10 XP and one rune. The current rule keeps that reward at higher levels. The receipt, inventory, XP and spend share one Firestore transaction.

The review found that the first handler call returned fewer receipt fields than a retry. Both now return the recorded receipt. EncounterReplay checks full receipt equality after crossing level 1 to 2, rejects a client-specified reward, and races two spends against a single 500-energy balance. The team repository advertised no branches at review time, so this review covers the local server implementation. A separate teammate encounter screen still needs review when available.

Completing a rest quest records one completed story day, including on retry. It grants neither walking XP nor guild points.

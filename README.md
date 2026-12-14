# StepQuest

[Download the full Android app](https://github.com/Prophet-20/Final-Project-StepQuest/raw/refs/heads/main/downloads/StepQuest.apk)

This December 13 build includes both teammates’ work. Use **Continue adventure** for the Firebase game and step counter. **Practice demo** uses simulated activity. The release build uses the development signing key for classroom testing.

The APK was installed on an Android emulator. The account screen and all five practice tabs opened successfully. All 16 Flutter tests and 17 backend, challenge and rules tests passed. A physical walk was outside this check.

StepQuest turns everyday walking into progress in a fantasy RPG. A student can earn energy between classes, spend 500 energy at the gate and still count those steps toward a daily quest.

This checkout combines Blake Cantave’s Android step tracking, Firestore transactions, progression and daily challenges with Mohamed Mohamed’s navigation, character, encounters and guilds. The [project review](docs/coverage.md) shows how this work fits into the team’s proposal and which features still need a check in the combined app.

## Accounts, portraits and Firebase

Open **Account and settings** to save guest progress, sign in, reset a password or change reminders and diagnostics. Open the character editor to upload a private portrait. The [Firebase guide](docs/firebase-services.md) covers the seasonal map, quest funnel, crash reports and step-by-step tests. Build from this branch to try the new controls.

## Try it on an Android emulator

Use Flutter 3.47.3 with Dart 3.13.3, Node 22, JDK 21 or newer and the Firebase CLI. Open the app folder containing `pubspec.yaml`. Start an Android emulator, then run these commands in the first terminal.

```sh
flutter pub get
npm --prefix functions ci
firebase emulators:start --only auth,firestore,functions,storage --project demo-stepquest
```

Leave the services running. In a second terminal in the same folder, run the app.

```sh
flutter run --dart-define=STEPQUEST_EMULATORS=true
```

The Android emulator reaches the computer at `10.0.2.2`. The app signs in anonymously. No shared login or private key is needed.

1. Choose **Continue adventure** → **Activity tracking and permission** → **Run replay**. Expect 60 steps. The replay stays in memory, so it cannot earn real rewards.
2. Return to the map, then open **Quest** → **Open daily quest**. Wait for server confirmation and choose a daily quest. A new player gets rest because the app needs three complete days before suggesting a walk.
3. Complete the rest quest. The story advances once. XP and guild points stay the same.

On a phone with a step counter, tap **Enable tracking** and grant activity access. The first reading sets a baseline. Walk with the app open to see the count rise. If you decline, replay remains available.

## Find the details

| Question | Guide |
| --- | --- |
| How do steps turn into energy and XP? | [Architecture and data flow](docs/architecture.md) |
| Which fields should a screen read or write? | [Firestore schema, permissions and limits](docs/firestore.md) |
| Why did the player get this goal? | [Daily challenge rules and six-case comparison](docs/challenges.md) |
| How do I build the APK and repeat the checks? | [Installation, tests and results](docs/testing.md) |
| Which proposal commitments have evidence? | [Team coverage and open checks](docs/coverage.md) |

## What passed locally

On December 13, 2026, all 16 Flutter tests and 17 backend, rules and challenge tests passed. The Android emulator restored 109 XP, level 2, attack 2, one rune and the same receipt after an offline restart. A physical walking test is still open.

The hosted smoke check below describes the earlier integration build. See the Firebase guide for the latest verification.

## Shared Firebase project

The default Android build connects to [StepQuest](https://console.firebase.google.com/project/stepquest-gsu-bc26/overview), project ID `stepquest-gsu-bc26`. It uses the registered Android package `com.example.stepquest` with guest, email and Google sign-in. Guests start with an installation-specific player. To grant your teammate console access, add their Google account under **Project settings → Users and permissions**.

The shared project uses Blaze billing. Its default Firestore database, rules, index and Authentication are live. The Firestore-triggered functions `processStepBatch`, `processRewardRequest` and `processGuildRequest` run in `us-central1`. Run `flutter run` on an Android device with internet access to use this backend.

A hosted check submitted 500 synthetic steps and a Gatekeeper request using a temporary anonymous account. The server credited 500 steps, spent 500 energy, awarded 10 XP and one rune, and wrote both receipts. The test account and records were removed afterward.

For future backend updates, run `firebase deploy --only functions:processStepBatch,functions:processRewardRequest --project stepquest-gsu-bc26` from the app folder. Use the local emulator setup above for isolated tests.

## Sources and assistance

The implementation follows the [GSU Project 2 StepQuest requirements](https://codd.cs.gsu.edu/~lhenry23/mad/Projects/Project2/fa/v2/index.html) and acceptance test 02 in the team's StepQuest Project Proposal. Codex generated the initial local implementation and verification fixtures. The replay uses synthetic data.

Codex assisted with the initial rules, transactions and emulator fixtures.

## Integrated build and submission status

The combined app includes character setup, encounters, guild creation/joining/leaving, invitation rotation and daily cosmetic rewards. The live guild score is awarded by the daily quest transaction; practice mode uses separate simulated data.

See [deployment and verification](docs/DEPLOYMENT_AND_TESTS.md) for current evidence and remaining submission gaps. Do not treat passing automated tests as evidence of a physical walking test or a complete set of course services.

[Download the earlier services ARM64 APK](https://github.com/Prophet-20/Final-Project-StepQuest/releases/tag/services-2026-12-13). This is an integrated preview, not a claim that all final-course requirements are complete.

## Team presentation

- [PowerPoint draft with speaker notes](docs/StepQuest-Presentation-Draft.pptx)
- [Recording plan and final checks](docs/RECORDING_GUIDE.md)

The presentation covers both teammates, STE-U1, STE-U2, Mohamed’s UI lifecycle walkthrough and Blake’s testing example.

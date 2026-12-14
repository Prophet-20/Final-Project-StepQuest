# Deployment and verification — December 13, 2026

## Deployed

Project `stepquest-gsu-bc26`, authenticated CLI account `mo.abdi.mo14@gmail.com`.
Firestore rules and indexes released successfully. Node 22 functions
`processStepBatch`, `processRewardRequest` and `processGuildRequest` all deployed
successfully to `us-central1`. Trigger retries use transactionally recorded receipts.

## Verified

- Flutter static analysis: no issues.
- 14 Flutter tests: character validation/persistence, duplicate and concurrent encounters, guild fairness, day rollover, small/large-text layout, durable pending requests, live quest navigation, denied/missing sensor input and replay.
- 16 backend/rules tests against local Firestore: immutable owned requests, cross-user denial, protected state, transaction concurrency, adaptive quests, missing versus zero readings, anomaly quarantine, encounter replay, guild threshold/rotation/ownership and atomic profile/member rename.
- Live production smoke checks through ordinary anonymous client accounts: profile creation; foreign-profile read and XP-write denial; synthetic 500-step ingestion; Gatekeeper spend/reward/receipt; insufficient-energy rejection; guild create/join/shared membership; nonmember read denial; nonowner invitation-rotation denial; rest completion without walking XP; leave and owner transfer. Temporary accounts and their documents were removed.
- Live Android integration test passed: actual Firebase profile persistence, guild create/leave, quest navigation/server confirmation, encounter balance display and native sensor replay returning 60. Earlier test attempts used an offscreen confirmation label; the final test waits for persisted Firestore state.
- Release ARM64 APK built (about 20 MB), installed and launched on Android emulator.

The live smoke fixture uses synthetic input and is not evidence of physical walking.
The native sensor replay returned 60 credited steps. Real physical walking remains
a device check. The integrated Android offline cold-start check passed using local
Auth/Firestore/Functions emulators: 109 XP, level 2, attack 2, one rune and the same
receipt survived force-stop/relaunch without Firestore connectivity and reconnect.

## Repeat checks

```sh
flutter pub get
flutter analyze
flutter test
npm --prefix functions ci
firebase emulators:exec --only firestore --project demo-stepquest 'npm --prefix functions test'
flutter build apk --release --target-platform android-arm64
```

The explicit live Android test requires a disposable emulator and makes a temporary
anonymous player. Run `flutter test integration_test/live_app_test.dart -d emulator-5554`.
Its final `QA_ANDROID_CLEANUP` line identifies only the test documents to remove;
never delete an entire collection to clean up this test.

## Submission still incomplete

This build uses anonymous authentication. The course requirements previously
reviewed also call for email/password sign-in, reset and a social provider,
Storage media, FCM, Remote Config, Analytics and Crashlytics. Those features
are not implemented in this integrated branch. Confirm ownership with the team
and complete them before describing the whole course project as finished.

The final PowerPoint and joint 20–25 minute video also remain outstanding.
Each presenter must explain their own work; the team must cover STE-U1 and
STE-U2. README must link to the final deck and tested APK. Final iCollege
submission requires the repository URL and accessible video URL.

## Recovery

The original iCloud checkout could not read several placeholders. Source was
restored from the exact file-writing commands in this project chat and combined
with Blake's latest GitHub code at `47fa92d`. The guild backend and merged
transactions match their prior Git hashes; the complete suite was rerun after
recovery. The original folder was preserved.

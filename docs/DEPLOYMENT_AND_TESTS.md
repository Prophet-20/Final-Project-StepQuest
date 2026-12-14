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

## New Firebase work

The results above describe the earlier integrated APK. The [Firebase service guide](firebase-services.md) covers the account, portrait, notification, map, Analytics and Crashlytics changes in this branch. It distinguishes verified results from device checks still open.

The extended build adds email/password registration, guest-account linking,
sign-in, password reset and Google sign-in. Email/password and Google providers
are enabled in the team project; the Android signing fingerprint is registered.
The live Android account test confirms guest UID preservation and sign-out/sign-in.
Google account chooser completion and receipt of a reset email still need a
human-owned account test; no personal account password was used by automation.

Storage profile photos use authenticated downloads and owner-only rules (JPEG/PNG,
up to 2 MB). Live REST checks passed for owner upload/download, cross-user read/write
denials, non-image denial and oversized upload denial. Temporary identities and
photo objects were removed. Photo picking on a physical device remains a manual check.

Remote Config version 1 publishes `show_adventure_banner` and `adventure_banner`.
The Android integration test fetched and displayed the expected service value.
A separate live Android test changed the published banner flag off and on while
the app stayed running. The real-time listener applied both changes without an
app restart or manual fetch. The original parameter was restored afterward.
The team can record this verified flow for the presentation.

FCM foreground delivery passed using a message sent only to the disposable
emulator token. The app supports optional `stepquest_updates` topic subscription,
foreground notices, and allowlisted quest/battle/guild destinations on notification
open. Background/terminated notification taps and topic opt-in still need device
verification. Tokens are not printed or committed.

Analytics events: `adventure_opened`, `quest_requested`, `quest_result`, and
`adventure_result`. A funnel can filter `quest_result` by kind/status to distinguish
assignment, claim and rejection. No email, display name or step counts are logged.
**Analytics linking is blocked by project permissions:** the Firebase console
explicitly requires the project owner to manage Analytics. Blake must link it;
no Analytics report or funnel has been verified yet.

Crashlytics delivery was verified in the Firebase console on December 13. The
Android app dashboard showed two deliberate `FirebaseCrashlyticsTestCrash` events
with the native source location `FlutterFirebaseCrashlyticsPlugin.kt:82`. The
explicit `crash_probe.dart` terminates the app, so its runner exits unsuccessfully
by design; it is not counted as a passing integration test. The normal release
APK was restored and launched afterward. This confirms native test-crash delivery,
not Dart symbolication or every error-handler path.

A 15-slide PowerPoint draft with speaker notes is included at `docs/StepQuest-Presentation-Draft.pptx`. Every slide was rendered and reviewed, and the saved PPTX passed structural/layout checks. The team must review it and record the joint 20–25 minute video.
Each presenter must explain their own work; the team must cover STE-U1 and
STE-U2. README must link to the final deck and tested APK. Final iCollege
submission requires the repository URL and accessible video URL.

## Recovery

The original iCloud checkout could not read several placeholders. Source was
restored from the exact file-writing commands in this project chat and combined
with Blake's latest GitHub code at `47fa92d`. The guild backend and merged
transactions match their prior Git hashes; the complete suite was rerun after
recovery. The original folder was preserved.

## Extended release artifact

The `services-2026-12-13` prerelease includes the extended ARM64 APK and presentation draft. APK SHA-256: `ec7fcf7e4ccdedf87e8b08d33643b59e4dc533d533b84e2159d7673688d25e51`. The APK installed and launched in release mode on the disposable Android emulator. The source passed clean analysis, 14 Flutter tests and four live Android tests. The unchanged backend previously passed 16 tests.

# Test results and setup

**December 13, 2026 · Blake Cantave’s local Android build**

Flutter analysis found no issues. Both widget tests and all 13 backend and challenge tests passed. The Android emulator also restored the same reward after an offline restart. Physical walking still needs a phone with a step counter.

[Flutter output](evidence/flutter.txt) · [Backend output](evidence/backend.txt) · [Sensor replay output](evidence/replay.txt)

## What the checks showed

| Check | What we expected | What happened |
| --- | --- | --- |
| SensorReplay | Ignore duplicates, resets and a late sample. | The Java fixture and Android replay both credited 60 steps. Summing the raw readings would give 567. |
| Tracking screen | Keep replay available after denial. Distinguish missing data from zero. | The widget showed a waiting message until the first reading. A failed sync retried after 30 seconds, paused in the background and ran again on resume. |
| Ownership | Block edits to another account and direct changes to protected state. | Firestore rejected the unauthorized operations. The permission errors in the log are expected. |
| Pace check | Keep accepted steps when a later increase is too large. | The fixture reached 250 steps at second 20. At second 21, the jump to 500 earned zero additional credit and triggered review. |
| DailyRollover | Reject 499 of 500 steps and award only once at 500. | Two concurrent claims produced one award, one duplicate response, 20 XP and one guild point. The old quest expired at UTC midnight in both tested time zones. |
| EncounterReplay | Spend 500 energy once and return the same receipt on retry. | One funded encounter paid 10 XP and one rune. A second competing spend could not use the same energy. The server rejected a client-selected reward. |
| ProgressionRestore | An interrupted write leaves no partial reward. A committed reward survives a restart. | The transaction retry succeeded once. Android showed 109 XP, level 2, attack 2, one rune and receipt `reward_restore` online, offline and after reconnecting. |
| BalanceReplay | Respect the cap and offer rest for uncertain data. | Both policies respected every cap. [The six cases](challenges.md) explain the one completion difference. |

## Run the checks from a fresh checkout

Use the directory containing `pubspec.yaml` and `firebase.json`. The local Android run used Flutter 3.47.3, Dart 3.13.3 and an ARM64 Android emulator with the API 37.1 Google Play image. Install Android SDK platform tools, Node 22, JDK 21 or newer, Firebase CLI and Python 3. Check the Android toolchain with `flutter doctor`.

```sh
flutter pub get
npm --prefix functions ci
flutter analyze
flutter test
outdir=$(mktemp -d)
javac -d "$outdir" android/app/src/main/java/com/example/stepquest/Checkpoint.java tool/SensorReplay.java
java -cp "$outdir" SensorReplay
firebase emulators:exec --only firestore --project demo-stepquest "npm --prefix functions test"
```

The [Firestore tests](../functions/test/firestore.test.js) exercise rules and call transaction handlers directly. The next check uses the actual local triggers. Stop other emulator suites first so they do not occupy the same ports.

## Install the demo APK and check offline recovery

Start a fresh disposable Android emulator. In the first terminal, run the following command and leave it running.

```sh
firebase emulators:start --only auth,firestore,functions --project demo-stepquest
```

In a second terminal, replace `emulator-5554` with the serial from `adb devices`. The [restore script](../tool/progression_restore.py) connects the Android emulator to the local Auth and Firestore ports. Let the script open the app first. It needs one anonymous account with no existing player document.

```sh
adb devices
device=emulator-5554
flutter build apk --debug --dart-define=STEPQUEST_EMULATORS=true --dart-define=EMULATOR_HOST=127.0.0.1
adb -s "$device" install -r build/app/outputs/flutter-apk/app-debug.apk
python3 tool/progression_restore.py "$device"
```

The script seeds 99 XP and 500 energy, requests Gatekeeper, closes the app and disconnects Firestore. It checks the cached reward before reconnecting and comparing the server record. To repeat the test, use fresh emulator data on both sides. No shared password is needed.

This debug APK needs the local services and port forwarding. The default build connects to the shared project. The emulator results do not certify a distribution APK or the latest hosted functions.

## Physical phone check still open

1. Record the phone model, Android version, app build and date. Use a permitted test account.
2. Deny activity access. Confirm the app explains the denial and replay remains available.
3. Enable tracking and wait for a baseline. Record the count, walk a known number of steps and allow time for delayed delivery. Record the new count and the difference.
4. Disconnect the network, walk again and reopen the app. Compare the saved total with the last reading. Reconnect and check that Firestore credits the increase only once.
5. Record the actual result and any discrepancy. Keep names, account identifiers and personal activity histories out of shared evidence.

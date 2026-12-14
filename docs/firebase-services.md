# Firebase services in StepQuest

Use the Android build from this branch. The earlier integration APK predates these changes. Start with `flutter pub get` and `flutter run` for the shared project, or follow the emulator steps below to keep player data local.

## Accounts and roles

Open **Account and settings** from the welcome screen. **Continue adventure** still works as a guest. Create an account while playing as a guest to keep the same Firebase UID and progress. To recover a player on another installation, sign in with email and password or Google. For a reset, enter the email and select **Reset password**. Switching to an existing account does not merge two players.

Google uses the registered Android package and signing fingerprint. The checked-in Android client configuration contains the public OAuth client IDs. Each developer who signs with a different key needs to register their own SHA-1 with Firebase. Never commit the signing key or a service account.

The Android step checkpoints follow the signed-in player. Switching players stops the old sensor session and clears its baseline. Existing daily totals stay with the original account. The backend still anchors activity to the first tracker. A new phone can restore a profile, but replacing the tracker requires a trusted migration.

The guild owner can rotate invite codes. Members can read their guild and scores. A nonmember cannot. The guild transaction checks ownership even when a caller skips the button in the app.

## Private portraits

In a connected adventure, open the character editor and select **Upload private portrait**. The app resizes the picture and encodes its pixels as PNG so the original camera metadata stays off the server. Watch the progress bar, then reopen the screen to download the saved image. Failed transfers have retry actions. The portrait is private and separate from the character class.

[Storage rules](../storage.rules) allow the owner to read or replace `users/{uid}/avatar`. They reject empty files, files larger than 2 MiB and declared types other than JPEG or PNG. Metadata checks alone cannot verify file contents. The app uses an authenticated download rather than publishing an image link.

## Quest reminders

**Quest reminders** is a device setting. It requests Android notification permission and subscribes to the public `public_quests` topic. Disable it to unsubscribe. A notification carries the route `stepquest://quest`. Tapping it from a background or closed app opens the current player’s quest. A foreground message shows an **Open** action. The app reads the current assignment again. A message cannot award a reward.

From a trusted environment with Firebase Admin application default credentials, run `node functions/quest-reminder.js` to validate the request. The explicit `--send` option broadcasts to all subscribers. For a private delivery check, use a single test device in Firebase Messaging with the custom data key `route` and the same value. The sender is manual. No recurring schedule runs on the billing account.

## Winter map

Open [Remote Config](https://console.firebase.google.com/project/stepquest-gsu-bc26/config) and publish a change to `winter_map`. A connected map switches between the green North Gate and blue Winter Pass without a restart. The last activated value stays available offline. The default is false. Leave the shared banner parameters intact. Fetch the latest template before publishing edits.

## Analytics and crash reporting

**Share diagnostics** opts this device into measurement and crash reporting. To watch a test run, set `adb shell setprop debug.firebase.analytics.app com.example.stepquest`, relaunch the app and open **Quest → Open daily quest**. Choose and complete a quest. The app records the following events without attaching names, raw counts or emails.

| Event | When it fires |
| --- | --- |
| `quest_viewed` | The daily quest screen opens. |
| `quest_accepted` | The server confirms an assignment. |
| `quest_claimed` | The server confirms a walking award or rest completion. |

An expired or duplicate claim does not advance the funnel. Check the order in [DebugView](https://console.firebase.google.com/project/stepquest-gsu-bc26/analytics/app/android:com.example.stepquest/debugview). End debug mode with `adb shell setprop debug.firebase.analytics.app .none.`. For a saved GA4 funnel, use **Explore → Funnel exploration** in property 569513621. Create three indirectly ordered steps using the exact event names above. Use a consenting non-debug session to populate standard reports.

For a controlled [Crashlytics](https://console.firebase.google.com/project/stepquest-gsu-bc26/crashlytics/app/android:com.example.stepquest/issues) check, run `flutter run --dart-define=STEPQUEST_CRASH_TEST=true` on a disposable Android device. Enable diagnostics, choose **Test Crashlytics**, confirm and reopen the app. The regular build omits this button.

## Repeat the tests

Run these commands from the app folder with Node 22, a recent Firebase CLI and JDK 21 or newer.

```sh
flutter pub get
npm --prefix functions ci
flutter analyze
flutter test
firebase emulators:exec --only firestore,storage --project demo-stepquest "cd functions && node --test test/avatar.js test/*.test.js"
```

For the Android account test, start `firebase emulators:start --only auth,firestore,storage --project demo-stepquest` in one terminal. In another, replace the sample serial with your disposable emulator’s serial.

```sh
flutter test integration_test/account_emulator_test.dart -d emulator-5554 --dart-define=STEPQUEST_EMULATORS=true
```

The test refuses to run against production. It links an anonymous player to an email, requests a reset, writes a small PNG, checks that another player cannot download it and confirms the original player can sign back in.

## December 13 verification

- Static analysis was clean. All 16 Flutter tests and 17 backend, rules and challenge tests passed. The Android account integration test passed separately.
- The shared project has email and Google sign-in enabled. Both registered Android signing fingerprints appear in the OAuth client configuration. The email and reset test used the Auth emulator. Completing the Google account chooser and checking delivery to a real inbox remain manual checks.
- A disposable Android player accepted and completed a rest quest on the hosted backend. Analytics DebugView showed each of the three events once. A separate saved exploration was not created.
- Crashlytics displayed the deliberate test exception and a readable frame at `FlutterFirebaseCrashlyticsPlugin.kt:82` in the debug build. This does not establish symbolication of an obfuscated release.
- The live Storage path matches the tested rules. Remote Config version 2 added the disabled winter flag while preserving both banner parameters. FCM accepted a validation-only request. No broadcast was sent. Verify delivery and a live map change before demonstrating those features.

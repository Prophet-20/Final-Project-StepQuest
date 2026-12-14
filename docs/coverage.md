# StepQuest project review

**Undergraduate track · December 13, 2026**

This branch combines Blake Cantave’s activity, quest and Firebase work with Mohamed Mohamed’s navigation, character, encounter and guild screens. See [the earlier integrated tests](DEPLOYMENT_AND_TESTS.md) and [the new Firebase checks](firebase-services.md) for the two builds.

## Proposal commitments

| Proposal check | Evidence available here | What still needs a check |
| --- | --- | --- |
| 01 · CharacterOwnership | [Rules](../firestore.rules) restrict name, avatar and account edits. | Save and reload a character through the final sign-in flow. |
| 02 · SensorReplay | [Replay](evidence/replay.txt) credits 60 steps. [Widget tests](evidence/flutter.txt) cover denial and missing readings. | Walk with a physical phone and compare the count before and after reconnecting. |
| 03 · EncounterReplay | [Transaction tests](../functions/test/firestore.test.js) cover competing spends, injected rewards and receipt equality. | Trace a request from the final encounter screen and verify the displayed result. |
| 04 · ProgressionRestore | [Android recovery test](testing.md) checks the same reward across a cold start and reconnect. | Repeat on the integrated APK. |
| 05 · DailyRollover | The server checks a short claim, duplicate claims, expiry and two time zones. [BalanceReplay](challenges.md) compares six cases. | Check the displayed reset time on the final device around rollover. |
| 06 · GuildRace | One active member receives one point when two daily claims race. | Verify invites, simultaneous members, membership changes, shared ranks, the five-point cosmetic and reconnect behavior. |

## Encounter review

The original Gatekeeper handler returned different fields on the first call and a retry. That made it difficult for the screen to tell whether both responses described the same encounter. The handler now returns the saved receipt on both paths. The test crosses from level 1 to 2 and checks that the original receipt still shows the starting level. Gatekeeper v1 pays the same reward at higher levels.

## Course questions and evidence

The [course project page](https://codd.cs.gsu.edu/~lhenry23/mad/Projects/Project2/fa/v2/index.html) lists two questions for StepQuest. These links point to the implementation and results that support each answer.

- **STE-U1 · Steps and rewards.** Follow [one walk](architecture.md) from the first reading to a confirmed claim. The [test report](testing.md) separates a duplicate sensor event, a repeated request and two different claims for the same day.
- **STE-U2 · Daily difficulty.** Compare the [six fixed cases](challenges.md). The 650-step day explains the result. The flagged day explains why both policies offer rest.
- **UG-05 · Blake’s testing example.** With 600 and 1,200 steps on two days, a missing third day means rest. A complete third day with zero steps changes the median to 600 and yields a 500-step goal. [The regression test](../functions/test/balance.test.js) protects that distinction.
- **UG-03 · Suggested for Mohamed.** Trace a widget he owns through the request, loading state, receipt and error screen. Confirm the final file names and his own test result before citing the walkthrough.

## Firebase requirements across the team

The [service guide](firebase-services.md) describes authentication and roles, Storage, reminders, Remote Config, Analytics and Crashlytics. The [field guide](firestore.md) covers Firestore and the transaction handlers. See [BalanceReplay](challenges.md) for the featured challenge selection. App Check is optional and remains outside this implementation.

| Service | Evidence in this checkout | Remaining team verification |
| --- | --- | --- |
| Authentication | Anonymous, email/password and Google providers enabled. Android guest upgrade and sign-in tested. | Google chooser and reset-email receipt with a human account. |
| Firestore | Live listeners, ownership rules, server receipts and offline recovery. | Physical-device regression and grading demo. |
| Storage | Owner photo upload/download and access/size/type denials passed. | Physical photo-picker flow. |
| Cloud Messaging | Foreground delivery to emulator passed. Topic controls and allowlisted destinations implemented. | Topic opt-in and background/terminated taps. |
| Cloud Functions | Steps, rewards and guild request triggers deployed. | Final team review. |
| Remote Config | Native fetch and live off/on updates verified without restart; original flag restored. | Record the verified flow. |
| Analytics | Adventure/request/result events instrumented without names or steps. | Quest events were verified in DebugView. Check the saved funnel separately. |
| Crashlytics | Deliberate native crash reports visible in Firebase with a native source location. | Dart symbolication and other handler paths remain separate checks. |
| Featured AI Logic | Rule-based adaptive selection and fixed baseline tested on six synthetic cases. | Explain limitations and show the stored target/reason. |

App Check is optional for this track. The other rows need evidence from the combined project. A missing result here does not establish what another branch contains.

## Before the team submits

- Have a teammate follow the [setup instructions](testing.md) from a fresh checkout. Verify the Android build installs and record its version and test environment.
- Add the final PowerPoint and tested APK or direct links to both in the team README. Check access from a signed-out browser or an approved grader account.
- Link each presenter’s actual commits, issues or reviews. [Blake’s pull request](https://github.com/Prophet-20/Final-Project-StepQuest/pull/1) covers step tracking, Firestore transactions, progression, daily challenges and the related tests.
- Compare the proposed map and six screens with the final navigation. Capture any changes and the results of the small-screen, large-text walkthrough.

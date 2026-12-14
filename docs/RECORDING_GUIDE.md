# StepQuest recording plan

Target 23–25 minutes, including the app demonstration. Both Mohamed Mohamed and Blake Cantave should appear and explain their own implementation. Rehearse once and adjust the timing instead of reading every slide.

| Segment | Speaker | Minutes | Evidence to show |
| --- | --- | ---: | --- |
| Introduction and player loop | Both | 2 | App purpose, team roles and proposal changes |
| Architecture and step tracking | Blake | 4 | STE-U1, baseline/delta, denied permission, missing versus zero |
| UI lifecycle and accounts | Mohamed | 3 | UG-03, loading state, immutable request ID, email account linking |
| Encounters and guilds | Mohamed | 3 | Server receipt, energy cost, membership and shared contribution |
| Adaptive daily goals | Blake | 3 | STE-U2, six-case comparison, UG-05 missing/zero regression |
| Firebase services and tests | Both | 3 | Live evidence and explicitly pending checks |
| App demonstration and limitations | Both | 5–6 | Real device walk, persistence, errors, remaining limits |

## Before recording

- Blake must link Google Analytics from the project-owner account. Confirm events and the funnel after linking.
- Test Google sign-in and password reset with an account whose owner is present.
- Pick and retrieve a small JPEG/PNG profile photo on the device.
- Enable notifications and test a topic announcement. Use data field `target` with `quest`, `battle` or `guild`. Test a foreground notice and taps from background and terminated states.
- Change `show_adventure_banner` in Remote Config while the app runs, then restore it. Do not change gameplay rewards to demonstrate a UI toggle.
- Use Account → Demo diagnostics for the deliberate Crashlytics crash. Reopen the app, then verify the report in the console. Do not claim success merely because the app closed.
- Record actual physical steps on an Android device with a supported sensor. Keep synthetic replay visibly labeled.
- Update slides about pending checks only after collecting the missing evidence.

## Demo sequence

1. Launch the final APK and identify whether this is a guest or saved account.
2. Show the character and inventory, then demonstrate a permission-denied state.
3. With tracking permission granted, walk and compare the sensor reading with server-confirmed progress. Explain the first-reading baseline.
4. Open the daily quest and explain its saved target, reason, cap and UTC reset.
5. Claim an eligible walking quest, or show a truthful ineligible/rest result. Do not seed production progress and describe it as real walking.
6. Spend 500 available energy on Gatekeeper. Show XP, rune and receipt. Retry the same pending request only if demonstrating recovery.
7. Create/join a guild using two authorized test accounts. Explain the one-point daily claim and five-distinct-contributor cosmetic.
8. Close and reopen the app. Confirm saved progress. Explain cached versus confirmed data when offline.
9. Demonstrate the verified Firebase service features. State any remaining service limitation.

## Final submission

- Merge the reviewed team code when both teammates agree it is ready. PR #2 currently remains a draft.
- Put the final PowerPoint and tested APK in GitHub or an accessible release, and link both from README.
- Upload the joint video somewhere the grader can access. Test the link with an appropriately signed-out browser.
- Submit the repository URL and accessible video URL through the course submission page.
- Retain AI_Usage_Log.md and explain your own work in your own words.

This guide does not replace the instructor’s rubric. The course site was unavailable during the latest verification, so confirm any final deadline or submission-field changes directly in iCollege.

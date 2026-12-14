# How a walk becomes a reward

Suppose a player has walked 800 steps toward a 1,000-step quest. The phone goes offline. By the time it reconnects, the counter shows 1,050 steps for the day. If Firestore already credited 800, the player earns **250 more energy**. Claiming the quest earns **20 XP**. The player can still spend that energy on an encounter because claiming a quest costs no energy.

## From the phone to Firestore

```mermaid
sequenceDiagram
    participant Phone as Android counter
    participant App as Flutter
    participant DB as Firestore
    participant Server as Cloud Functions
    Phone->>Phone: Save checkpoint and daily total
    Phone->>App: Report reading and tracking status
    App->>DB: Create a step batch under the signed-in player
    DB->>Server: processStepBatch
    Server->>DB: Commit daily total, energy and receipt together
    DB-->>App: Show confirmed steps
    App->>DB: Request a daily claim
    DB->>Server: processRewardRequest
    Server->>DB: Check eligibility and commit reward with receipt
    DB-->>App: Refresh quest, XP and inventory
```

### Why the first reading earns nothing

Android reports a running count. A reading of 12,400 tells us where to start, but it cannot tell us how much of that walking belongs to this session. If the next reading is 12,435, we credit 35. An older event cannot move the checkpoint backwards. A reboot or a newer reading with a lower count starts a new baseline.

[Checkpoint.java](../android/app/src/main/java/com/example/stepquest/Checkpoint.java) calculates the change. [MainActivity.kt](../android/app/src/main/kotlin/com/example/stepquest/MainActivity.kt) keeps the checkpoint and daily totals in private app preferences. The app listens in the foreground. A later sample can include steps taken while it was closed. If two samples straddle midnight, the later UTC date gets the entire difference. The sensor cannot tell us how to split it.

[The tracking screen](../lib/main.dart) distinguishes a missing reading from zero. A baseline can show zero while the day is still incomplete. Only a complete day with a measured zero belongs in the challenge history.

### What happens offline

[QuestRepository](../lib/quests.dart) signs in anonymously and sends daily totals on startup, resume, the first reading and every 30 seconds while tracking in the foreground. It checks today and the previous seven UTC dates. A failed upload leaves the local total available for another attempt. Older dates fall outside the retry window.

The app builds the step batch ID from the tracker, UTC date, completeness flag and total. After a timeout it can find the original batch and wait for its receipt. A lower or repeated total adds no energy. A cached profile lets the player see saved progress while the claim controls wait for a server snapshot.

### Why retries are safe

[The two triggers](../functions/index.js) call [the transaction handlers](../functions/transactions.js). The first thing a transaction checks is whether that request already has a receipt. If it does, the handler returns the saved result. This also covers a rejection. A player who reaches the target after an earlier rejection needs a new claim.

Two taps can produce different request IDs. The daily transaction checks the quest’s `claimed` flag as well, so only one tap can earn XP. For Gatekeeper, each new request is a separate encounter. Two requests against 500 energy can fund only one encounter. With 1,000 energy, both can succeed.

### When a day ends

The server uses the time Firestore created the request. The screen shows the next UTC midnight in local time. Changing the phone’s time zone changes the displayed hour. It never extends a quest. A claim queued before midnight that reaches Firestore after midnight expires, even if the earlier day’s steps can still sync.

### How progress carries over

Gatekeeper v1 costs 500 energy and awards 10 XP and one rune at every level. A walking quest awards 20 XP and one point if the player has an active guild membership. Rest advances the story once without granting walking rewards. Level and attack each start at 1 and increase by one for every 100 total XP. The profile snapshot includes the receipt ID so the app can show which award produced those values.

See the [Firestore reference](firestore.md) for ownership and validation, or [test results](testing.md) for the replay and offline checks.

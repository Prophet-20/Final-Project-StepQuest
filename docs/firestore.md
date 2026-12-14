# Firestore field guide and security rules

The Android app uses project `stepquest-gsu-bc26` and package `com.example.stepquest`. Local tests use `demo-stepquest`. Use the Firebase Authentication UID for every player path. A display name can change. The UID identifies the owner.

## What the app can write

All paths in these tables start at `users/{uid}`. The owner can read their own documents. [Firestore rules](../firestore.rules) check the signed-in UID, allowed fields and input types. Other players cannot read these records.

| Document | Allowed client fields | When to write |
| --- | --- | --- |
| Player profile | `displayName` and `avatar` | Save a name of 2–20 characters without outer whitespace. Choose `scout`, `mage` or `knight`. Update only those fields so saved progress survives. |
| `stepBatches/{id}` | `tracker` string, `day` string, `steps` integer, optional booleans `complete` and `anomaly` | Send the cumulative daily total from 0 through 100,000. Mark partial days with `complete=false`. |
| `rewardRequests/{id}` | `kind="assign"`, `day`, integer `cap` from 0 through 100,000, booleans `rest` and `consent` | Ask the server to choose a quest. |
| `rewardRequests/{id}` | `kind="daily"`, `day` | Claim the assigned quest. |
| `rewardRequests/{id}` | `kind="gatekeeper"` | Spend energy on an encounter. The server calculates the reward. |

Use UTC dates in `YYYY-MM-DD` format. Request IDs and tracker IDs accept 1–100 letters, digits, underscores or hyphens. Requests are create-only. If a step batch already created the player document, update the profile with a merge.

## What the app reads back

| Document | Fields the server maintains |
| --- | --- |
| Player profile | `tracker`, `energy`, `xp`, `level`, `attack`, `restDaysCompleted`, optional `guildId`. The `progression` map holds `xp`, `level`, `attack`, `runes` and `receipt`. |
| `days/{day}` | `steps` is the credited high for the day. Optional `complete` and `anomaly` describe reliability. The local pace check adds `checkedAtMillis` and `allowance`. A flagged first batch may have no credited total. |
| `quests/{day}` | `day`, `kind` (`walk` or `rest`), `target`, `cap`, `reason`, `confident`, `claimed`. Use the stored reason when explaining a target. |
| `inventory/rune` | `count` is the total number of runes. |
| `receipts/steps_{id}` | `status`, `requestTime`, `version` and, when applicable, `day` and `credited`. |
| `receipts/reward_{id}` | The same three common fields plus result-specific details. An award includes `kind`, `xpAward`, `level` and `runesAwarded`. Gatekeeper adds `encounter.rule`, `encounter.levelBefore` and `encounter.energySpent`. |

A missing receipt means the client has no confirmed outcome yet. Show a pending state. For `short-of-target`, show the remaining steps. For `expired`, refresh the date. For `counter-needs-review`, offer rest. Never add XP locally in response to a tap.

## Guild access

A member document at `guilds/{guildId}/members/{uid}` allows that account to read the guild, members and scores. The walking claim checks both the profile’s guild ID and current membership. It writes `{day, uid, points: 1}` to `guilds/{guildId}/scores/{day}_{uid}`. The [index](../firestore.indexes.json) sorts by day ascending and points descending within the scores collection. Clients cannot write scores or grant themselves membership. The score write alone does not implement invites, ties or cosmetic rewards.

## What validation can and cannot establish

The server uses the first accepted tracker for the account. A replacement tracker requires a trusted migration. The local handler allows five steps per elapsed second plus up to 150 buffered steps for delayed sensor delivery. The first interval starts at UTC midnight. Later intervals use Firestore request times and carry forward at most 150 unused steps.

A spike leaves prior credit intact and holds new credit for that date. Later batches cannot clear the flag. A trusted reviewer would need to resolve it. Long reporting gaps can hide fabricated totals, and a delayed burst can flag genuine walking. These limits are engineering choices. They cannot establish that a person walked.

The phone keeps raw checkpoints locally. Daily totals, a tracker identifier and quest history reach Firebase. The selector uses those records without sending them to an external model. Use synthetic accounts for testing. Anonymous access can be lost when app data is cleared. Console access is separate from player access and should be granted individually.

The latest pace checks are local. The shared functions need a separate deployment before they enforce these changes.

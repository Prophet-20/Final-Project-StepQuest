# Why a player might get a 500-step quest

A player walks 600, 700 and 800 steps on three recent days. A fixed 1,000-step quest asks them to beat all three days. StepQuest takes the middle value, 700, and rounds down to the nearest available goal, 500. On the next day the player walks 650 steps. They finish the 500-step quest and would have missed the fixed one by 350 steps.

That example accounts for the entire difference between the two methods in our test.

## How StepQuest picks a goal

1. Look at the previous seven UTC dates. Skip missing, incomplete, invalid and flagged days. Keep a complete day with zero steps.
2. Offer rest if the player asks for it, turns off tracking, has a flagged counter today or has fewer than three usable days.
3. Find the median. For an even number of days, average the middle two. The median keeps one unusually busy day from setting the pace for the entire week.
4. If the player missed at least two of the last three quests, reduce the suggestion by 25%. For example, 1,600 becomes 1,200.
5. Apply the player’s maximum and round down to 500, 1,000, 1,500 or 2,000 steps. Below 500, offer rest.

The server saves the target and a reason. Opening the app again keeps that assignment. A player can switch an unclaimed walk to rest. Once saved, rest lasts for the day. A rest quest advances the story without adding walking XP or a guild point.

## What we compared

[BalanceReplay](../functions/test/balance.test.js) runs the same six synthetic cases through [both policies](../functions/challenge.js). The fixed policy starts at 1,000 and follows the same cap and rest rules. Neither policy sees the next day’s activity when choosing a goal.

| Case | Prior daily steps | Adaptive | Fixed | Next day | Outcome |
| --- | --- | ---: | ---: | ---: | --- |
| Steady routine | 1,200 / 1,350 / 1,500 | 1,000 | 1,000 | 1,100 | Both finish |
| Lower activity | 600 / 700 / 800 | 500 | 1,000 | 650 | Only adaptive finishes |
| Two recent misses | 1,400 / 1,600 / 1,800 | 1,000 | 1,000 | 1,050 | Both finish |
| Short history | 1,300 / 1,500 | Rest | Rest | — | Too few days |
| Flagged today | 1,000 / 1,100 / 1,200 | Rest | Rest | — | Counter needs review |
| Maximum of 400 | 1,200 / 1,350 / 1,500 | Rest | Rest | — | Lowest goal exceeds cap |

**Completion** counts walking goals met divided by walking goals assigned. The adaptive policy finished 3 of 3 (100%). The fixed policy finished 2 of 3 (66.7%). Each offered rest three times, exceeded the player’s cap zero times and assigned zero walks on the flagged case.

The sample is small. Choosing easier goals can improve completion without increasing activity. The cap check measures whether the software respects a limit. It cannot measure fatigue or prove a target is physically safe. A useful follow-up would compare more weeks with irregular schedules and count how often a delayed sensor update sends a player to rest unnecessarily.

## Reproduce the comparison

From the app folder, run `node --test functions/test/balance.test.js` with Node 22. The test uses fixed values and runs without Firebase or a phone. It also checks a cap of 1,499 and the difference between missing data and a measured zero. With only 600 and 1,200 recorded, the player gets rest. Adding a complete zero gives three days and a 500-step goal.

# Fixes from Hevy's reviews

Sample: 2,281 reviews. 2,250 from Apple's official review feed (US, GB, CA, AU, FR, latest 500
per country; AU stopped at 250 after a timeout) and 31 Hacker News comments (Algolia API).
2,053 are 5 stars; only 49 are 1-3 stars. Google Play, Reddit and Trustpilot were not collected.
Every theme below is **thin**: a handful of reviews, read by hand. Full rows in `reviews.csv`.
Paraphrased here; follow the links for the exact words.

## What they hate

| # | problem | reviews | sources | example |
| --- | --- | --- | --- | --- |
| 1 | Apple Watch sync broken or flaky | 18 | 6 | [gb/us/fr reviews](https://apps.apple.com/us/app/id1458862350?see-all=reviews#review-14804502577) |
| 2 | Paying for basics: >7 custom exercises, >3-4 routines | 7 | 4 | [review](https://apps.apple.com/us/app/id1458862350?see-all=reviews#review-14802547858) |
| 3 | Workout left running for hours when you forget to finish | 1 | 1 | [review](https://apps.apple.com/gb/app/id1458862350?see-all=reviews#review-14731230397) |
| 4 | Lost a workout before saving (update bug) | 2 | 2 | [review](https://apps.apple.com/us/app/id1458862350?see-all=reviews#review-14831057906) |
| 5 | Reordering exercises jumps to the top/bottom | 1 | 1 | [review](https://apps.apple.com/gb/app/id1458862350?see-all=reviews#review-14666659894) |
| 6 | AI / ChatGPT partnership pushes people away | 13 | 6 | [review](https://apps.apple.com/ca/app/id1458862350?see-all=reviews#review-14806360811) |
| 7 | Loud completion sound, slow RPE entry | 2 | 1 | [sound](https://apps.apple.com/fr/app/id1458862350?see-all=reviews#review-14482689951), [RPE](https://apps.apple.com/fr/app/id1458862350?see-all=reviews#review-14760669428) |

## What is missing

| # | request | reviews | sources | example |
| --- | --- | --- | --- | --- |
| 1 | Basic exercises and stretches missing from the library | 7 | 4 | [review](https://apps.apple.com/us/app/id1458862350?see-all=reviews#review-14799039301), [stretches](https://apps.apple.com/gb/app/id1458862350?see-all=reviews#review-14764928265) |
| 2 | Reorder sets inside an exercise (warm-ups land at the end) | 2 | 1 | [review](https://apps.apple.com/gb/app/id1458862350?see-all=reviews#review-14828047801) |
| 3 | See when a routine was last done | 1 | 1 | [review](https://apps.apple.com/fr/app/id1458862350?see-all=reviews#review-14815780763) |
| 4 | Show secondary muscles on each exercise | 1 | 1 | [review](https://apps.apple.com/us/app/id1458862350?see-all=reviews#review-14842417129) |
| 5 | Foldable / iPad landscape, Garmin/Amazfit | 7 | 4 | (out of scope: iPhone-only, no watch) |

## What is unsolved

People who just want a private, simple log: no paywall on basics, no AI, no social, nothing lost.

## Fix plan (built now)

| fix | size | evidence |
| --- | --- | --- |
| Nothing paywalled (already true: unlimited routines and custom exercises) | — | hate #2 |
| Every edit saved instantly + CSV export (already true) | — | hate #4 |
| "Still training?" check: a workout idle 3 h asks to save at the last set's time; save screen proposes that end time | S | hate #3 |
| Reorder exercises by drag in a dedicated sheet; move sets up/down | S | hate #5, missing #2 |
| Swipe a set left to delete it | S | must-have |
| Routine cards show "last done" | S | missing #3 |
| Secondary muscles under each exercise in the picker | S | missing #4 |
| 12 stretches and mobility drills added to the library | S | missing #1 |
| First-launch units screen | S | must-have |

Not built: Apple Watch (needs an app extension the free signing route can't carry), iPad/foldables.

## Angle (personal use, for reference)

For lifters who want a log, not a platform: Forge is a private, offline workout log with nothing
behind a paywall, no AI and no feed. Evidence: hate #2 (7 reviews, 4 sources), hate #6 (13, 6).

# M8 fishing playtest (#31)

> **Status (2026-12-14): the player half of this gate was deferred to the two
> external playtest rounds in M18 ([#105](https://github.com/hafizardd/harbor-hook/issues/105)).
> It has not been run.** The M8 automated checks and the fishing perf gate
> (#18) passed; this protocol and sheet are kept for the M18 rounds.

The gate for Milestone 8 ([#118](https://github.com/hafizardd/harbor-hook/issues/118)):

> A stranger lands 5 fish in 5 minutes without help and names the fight as the fun part.
> 60 fps in the web build on the RTX 3050 laptop and a mid-range iGPU.

#23 adds one more check: most players cast toward a clue (birds, ripples, jumping fish or fish shadows) first.

The fps half is already measured (PLAN.md §15.3; re-run any time with `index.html?bench=fishing`).
This sheet covers the player half.

## Setup (5 minutes per machine)

1. Use the web build (`exports/web/`, served over HTTP) or the Windows build.
2. Start from a **new harbor** on a fresh browser profile or machine, so the play log only holds this tester.
   - Desktop log: `%APPDATA%/Godot/app_userdata/Harbor Hook/playtest/fishing_log.jsonl`. Delete it before each tester.
   - Web log: kept in the browser's storage for the page. Use a private window per tester.
3. Leave Settings → Fishing assists at the defaults.

## Session (10 minutes per tester, 3–5 testers)

- Say only: "This is a fishing game. Press F or the Fish button to go fishing. I can't help you, please think out loud."
- Don't explain the controls, clues or the fight. If a tester is stuck for over 60 s, note it and give **one** hint.
- Note what they say about the fight, and anything that confuses them.
- Stop at 10 minutes.

## After each tester

1. Get the play log:
   - Desktop: copy `fishing_log.jsonl` (path above).
   - Web: open the browser console and run `copy(window.harborPlayLog)`, then paste into `tester-N.jsonl`.
2. Print the numbers:

   ```bash
   godot --headless --path game -s res://tools/playtest_report.gd -- /path/to/tester-N.jsonl
   ```

   This prints the time to first catch, fish landed in the first 5 minutes of fishing (gate: 5), the share of casts toward a clue, and the share of days whose first cast went to a clue.
3. Ask these three questions and write down the answers word for word:
   - "What was the most fun part?" (gate: they name the fight)
   - "What was confusing or annoying?"
   - "Would you play another day?"

## Results table

| Tester | Machine / browser | First catch (s) | Landed in 5 min | First cast at a clue | Most fun part | Hints given | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | | | | | | | |
| 2 | | | | | | | |
| 3 | | | | | | | |
| 4 | | | | | | | |
| 5 | | | | | | | |

## Decision

- **Gate met** when most testers land 5 fish in 5 minutes without a hint and name the fight as the fun part, and most first casts go toward a clue (#23).
- Otherwise file one follow-up issue per problem (label `M8`, link #31), then schedule them before M9.

# QA test plan

Pre-release test of Harbor Hook by two testers with different eyes. **PNTC** below
means positive and negative test cases. Findings become GitHub issues under the M19 epic
([#137](https://github.com/hafizardd/harbor-hook/issues/137)).

| Tester | View | Sees the code? | Tools |
| --- | --- | --- | --- |
| A: logic | Positive, negative, boundary, state and save tests | Yes | Headless scripts in the style of `game/tests/verify_*.gd` |
| B: player | First-time player, UI and UX | **No**: screenshots, mouse and keyboard only | `tools/qa_play.mjs`, brief in [player-brief.md](player-brief.md) |

## Automation

- **Logic:** the project's own headless runner. `tools/qa_suite.sh <out> [shards] [tests]`
  runs it in parallel shards, each with its own profile. GUT or GdUnit4 would only
  duplicate it.
- **Player:** `tools/qa_play.mjs` runs the real game on a hidden desktop. The game stands
  still between commands, so a slow tester still gets a fair fight. Every session has its
  own saves. `seed` adds a mid-game save (slot 2) and a late-game save (slot 3).

Not covered by either tester: sound, frame rate, the web build, real-time difficulty (#105) and
5-year balance (#104). Two known limits: the web build misses 60 fps on the iGPU, and
seeded saves say nothing about pacing.

## Severity

| Level | Meaning | Release |
| --- | --- | --- |
| P0 | Crash, hang, lost or corrupt save, no way forward | Blocks |
| P1 | A feature gives a wrong result, or money or items can be made from nothing | Blocks |
| P2 | Confusing or ugly, but there is a way around it | Fix or defer on purpose |
| P3 | Cosmetic | May wait |

A finding needs: id, title, severity, steps, expected, actual, evidence (failing check or
screenshot), and how often it happens (n of n). Expected results come from `PLAN.md` and
`README.md`. When those are silent, call it a question, not a bug.

## Tester A: test cases

Techniques: equivalence classes, boundary values (n-1, n, n+1), decision tables for
rules that combine, state transitions, and seeded random runs with invariants.

| Id | Area | Positive | Negative and edge |
| --- | --- | --- | --- |
| A1 | Money and market | Sale pays the quoted price; sell-all equals the sum of its plan | Unknown item or buyer; same crate sold twice; grade or reputation just under the need; empty store; exact, one cent short, zero and negative money |
| A2 | Stock and smoker | Grade drops on its day; smoking turns out the same fish | D crate on its last day; smoking without smoker or with $3.99; heatwave with cold store 1 and 2; crate in smoker during save |
| A3 | Crew | Hire, assign, rest, train, level, perk choice | Hire twice, over the bed limit or while broke; dismiss someone at sea; perk at levels 2, 3, 9 and 10; perk picked twice; fatigue 0 and 100 |
| A4 | Fleet | Launch, land, repair, standing order | No skipper, too few or repeated crew, crew already at sea, locked ground, boat at sea twice, condition 0, buy with full berths |
| A5 | Building | Pay, build, finish after the promised days | Plot taken, tier too low, tier upgrade started twice, one dollar short |
| A6 | Calendar and events | Day 30 to 31, year change, festival, year review | Event answered twice or with a bad choice index; festival with an empty result; day tick with an event open |
| A7 | Quests and unlocks | Objective counts, reward paid once | Deadline day itself; contract missed; reward claimed twice; delivery to the wrong buyer |
| A8 | Save and load | Save, load, save again gives the same data; loaded and unloaded games stay equal for 30 days | Missing, empty, cut-off, wrong-type and future-version files; v1 save; save mid-trip, mid-ferry, mid-build, from a branch |
| A9 | Branches and freight | Ship and arrive; spoil clock runs on board | Same crate shipped twice; 0 crates; manager moved away; action while another harbor is on screen |
| A10 | Fishing | Cast, strike, fight, land; HP never rises | Recall in every state; strike too early and late; hold through a whole fight; line at its exact limit; day ends during a fight; no lures left |
| A11 | Weather, ecology, aquarium | Forecast comes true; stock grows back | Stock 0 and 100; tank full; fish put in twice; no visitors |
| A12 | Data files | Every id that points somewhere exists | Duplicate ids, missing text, icons or sprites, impossible numbers |
| A13 | Random runs | 20 seeds, 120 days, random legal and illegal actions | Invariants: no NaN, no duplicate crate or crew ids, nobody in two places, stock 0 to 100, failed actions change nothing, save round trip equal |

**Entry:** existing suite passes. **Exit:** every row has a result, and every failure was
reproduced twice from a clean state.

New checks that pass go to `game/tests/verify_qa_edges.gd`. Checks that fail go to
`game/tests/qa_repro/<finding>.gd`, which the runner skips; each moves into the suite
with its fix. Tester A doesn't change game code.

## Tester B: missions

Listed in [player-brief.md](player-brief.md): first day, fishing, selling, crew and boat,
town and quests, saving, settings, late game, keyboard only, odd behavior, window sizes. Each
gets a result, and each screen is judged on seven questions: can I see what to do, what
happened, what it costs, why not, how to undo, is it readable, is it consistent.

## After testing

1. Re-run every P0 and P1 before filing it. Merge duplicates between A and B.
2. File one issue per confirmed finding, under #137 in milestone M19.
3. Fix P0 and P1, move each repro into the suite, run the whole suite, then repeat the
   missions that failed.
4. Repeat this plan after the feature work in
   [../plans/pre-release-features.md](../plans/pre-release-features.md).

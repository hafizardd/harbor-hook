# Demo playtest (#105)

Two rounds with 5 to 10 people each, through the web demo. Round 2 starts once the
problems from round 1 are fixed. The checks come from `PLAN.md` §19.

## Before a round

1. Export the `Web` preset and run `tools/web_check.mjs` on it in Chrome and Firefox.
2. Put the build where testers can open it. Publishing needs the owner's OK.
3. Ask testers for a laptop or PC with a mouse. The first visit loads for up to half a minute.

## A watched session (45 to 60 minutes)

- Use a private browser window, so the tester starts with no saves.
- Say only: "This is a cozy harbor game. Play as you like and think out loud. I can't help you."
- Stuck for more than a minute: give one hint and write it down.
- After the first 10 minutes note the fishing gate: 5 fish landed in 5 minutes, no help.
- File the notes with the **Playtest notes** issue template.

The fishing play log stays in the browser and is never sent. The demo's last card has
**Save play log**; earlier, run `copy(window.harborPlayLog)` in the browser console. Then:

```bash
godot --headless --path game -s res://tools/playtest_report.gd -- /path/to/log.jsonl
```

## Questions for everyone

Ask these after playing, or put them in the form. Keep the answers word for word.

1. What was the most fun part?
2. What was confusing or annoying?
3. Who is trying to take the bay, and what are you trying to do about it?
4. When did you stop, and why?
5. Did you fish by hand after the first days, or send the crew? Why?
6. How did you choose where to sell your fish?
7. Did the game run smoothly? Which browser and computer?
8. Would you play the next chapter? (yes, maybe, no)

## Gates

| Check | Passes when most testers |
| --- | --- |
| First steps | catch, sell and send a crew without help |
| Fishing | land 5 fish in 5 minutes and name the fight among the fun parts |
| Hand or crew | still fish by hand after the Prologue, and use the crew too |
| Selling | do not send everything to the auction |
| Story | can answer question 3 |
| Direction | always know what to do next |

A check that fails becomes an issue in M19 before round 2.

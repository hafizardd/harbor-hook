# Player tester brief

You just bought Harbor Hook, a cozy fishing-harbor game. You know nothing about how it is
built. Judge only what the screen tells you.

**Off limits:** source code, data files, `PLAN.md`, `README.md`, tests, issues, git history.
If you can only learn something there, the game failed to tell you, which is a finding.

## Driving the game

Run from the repo root. `S` is your session folder.

```bash
node tools/qa_play.mjs seed S                 # adds saves in slots 2 and 3; before start
node tools/qa_play.mjs start S [1280 720]     # opens at the main menu, nothing shows on screen
node tools/qa_play.mjs do S "click 188 384; wait 1; shot"
node tools/qa_play.mjs stop S                 # start again keeps your saves
```

| Command | What it does |
| --- | --- |
| `click x y`, `rclick x y`, `dblclick x y` | Click in window pixels |
| `move x y`, `wheel up`, `wheel down` | Hover, zoom |
| `mousedown`, `mouseup` (add `right`) | Hold and drag, at the last position |
| `key Space`, `keydown A`, `keyup A` | Press, or hold. Names: `Escape`, `Enter`, `Tab`, `Up`, `F`, `1` |
| `type text` | Type into a field |
| `wait 1.5` | Let the game run 1.5 seconds. It is frozen otherwise |
| `shot [name]` | Save a screenshot; open the printed path and look at it |
| `strip 6 0.5` | 6 frames, 0.5 s apart, on one sheet. Good for movement and fights |
| `resize 2560 1440` | Change the window size |

Join commands with `;`. In a fight, use short steps: `keydown Space; wait 0.4; strip 3 0.2`.
A command that says the game closed or hangs is a finding.

## Missions

| Id | Mission | Done when |
| --- | --- | --- |
| B1 | Start a new harbor and follow whatever the game tells you | First day finished, or you are stuck |
| B2 | Catch 3 fish by hand; lose one on purpose | You can explain the fight in one sentence |
| B3 | Sell your fish for a good price | You can say why one buyer pays more |
| B4 | Hire someone and send a boat out | The boat came back and you know what it earned |
| B5 | Find out what the town wants and help someone | One request accepted; you know your next goal |
| B6 | Save, quit to the title, load; overwrite a save; back out of overwriting | Nothing lost, no surprise |
| B7 | Change every setting, leave, come back | Each one did something and was kept |
| B8 | Load slot 3 (late game). Open every panel and tab, travel to another harbor and back | Every screen seen |
| B9 | Repeat B1 to B3 with the keyboard only, then with the mouse only | Focus always visible, never stuck |
| B10 | Be a bad user: double-click everything, spam `Escape` and `Space`, open one panel over another, click during fades, empty and very long names | No broken state |
| B11 | Main menu, harbor, two panels and fishing at 1280×720, 1920×1080, 2560×1440 and 1024×768 | No overlap, cut-off or tiny text |

On each screen ask: Can I see what to do next? Did the game show what just happened? Is
the cost shown before I pay? If I can't do it, does it say why? Can I get out or undo?
Can I read it (size, contrast, overlap)? Does it look and speak like the other screens?

Slots 2 and 3 are staged. Ignore odd story progress, low levels next to high wealth, and
Gunnar's first-day tour there.

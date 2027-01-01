# Harbor Hook — Working Plan (v4: full game — island harbor, story, 3D fishing)

Status: v3 vertical slice shipped (M0–M6, see §17). v4 expands it into the full
game: a story with endings, a harbor that grows along an island coast and opens
branch harbors, a full redesign of hands-on fishing in 3D, deeper crew,
quests, upgrades, weather, fish ecology, an aquarium, animation and music.
Reference: *The Executive – Movie Industry Tycoon* (camera, layout and game
structure only; theme, art, names and UI are our own).
Last updated: 2026-12-15

> **Live roadmap = GitHub.** Every unexecuted part of this plan (M7–M18 and the
> bugs) is tracked as GitHub issues: one milestone and one `epic` issue per
> milestone, with small sub-issues (goal, tasks, "done when", size, priority,
> dependencies). See the [milestones](https://github.com/hafizardd/harbor-hook/milestones)
> and [epics](https://github.com/hafizardd/harbor-hook/issues?q=label%3Aepic).
> This file keeps the **design** (the why and the rules); issues hold the
> **work** (the what and the order). When a design rule changes, update this
> file; when a task changes, update the issue.

---

## 0. Decisions

### 0a. Kept from v3

| Topic | Decision |
| --- | --- |
| Genre | Fishing-company management sim with a cut-away diorama, plus hands-on fishing |
| Player character | Visible owner in the diorama; name + 3 looks |
| Era / tone | Present-day small Nordic-style harbor, warm and cozy, light humor |
| Name | **Harbor Hook** (locked) |
| Engine | Godot 4.8-stable, GDScript, Compatibility renderer |
| Platform | PC first (Windows), web build as the free demo, mouse + keyboard |
| Business model | Premium ($10–15), no ads |
| Central twist | The spoil clock: fish loses grade every day after it lands |
| Art | Perspective narrow-FOV camera, clay-toy look, Nordic palette, Kenney CC0 kits, day/night cycle |

### 0b. New in v4 (interview, 2026-12-13)

| # | Topic | Decision |
| --- | --- | --- |
| 1 | Harbor expansion | **Grow, then branch.** The home cove grows through 4 tiers (Pier Shack → Dock → Harbor → Port) on coastal plots. Late game opens 2 branch harbors on other islands, reached on the sea chart. |
| 2 | Animation | **Rigged CC0 characters** (the Kenney Mini Characters we already ship have 30+ clips) plus procedural animation for boats, rods, fish, cranes, flags and UI. |
| 3 | Fishing | **Full redesign: hybrid 3D + fight.** Fish in the 3D world from the pier or boat: read the water, aim and cast, work a lure, strike, then fight with one button (§0e). Replaces the 2D side cut-away. |
| 4 | Music | **Original soundtrack** (#108; free tracks stood in until 2026-12-28), played through an adaptive music system. |
| 5 | Fish | **Low-poly 3D fish** (CC0 base meshes recolored to our palette) with a swim shader, plus 2D card renders made from the same models. Size variants and rare color morphs. |
| 6 | Map | **Island diorama**: the harbor sits in a sheltered cove on the island's south coast, the town on the slope behind, a lighthouse on the headland. Fishing grounds and branch harbors are on a separate **sea chart**. |
| 7 | Manual fishing depth | All four upgrade tracks: **rod / reel / line**, **lures and bait**, **boat parts**, **angler perks** (owner XP). |
| 8 | Crew | **Levels + perks + roles.** XP, levels 1–10, a choice of 1 of 2 perks at levels 3/6/9, combining traits, morale and fatigue, assignment to a boat or a room. You need real crew to sail. |
| 9 | Quests | All four: **story chapters**, **townsfolk requests**, **fish collection log**, **contracts and milestones**. |
| 10 | Story | **Revive the old harbor.** You inherit your aunt's run-down pier on a fading island town. A trawling company wants the bay. 5 chapters in 5 in-game years (8–12 h), **3 endings**, then endless mode. |
| 11 | Extras | **Weather + storms**, **fish stock ecology**, **trophy aquarium**, **fleet + sea chart**. |

### 0c. Scope changes vs v3

- **Now in scope:** a second and third harbor (branch harbors), several boats,
  story and endings, a scripted antagonist company (not an AI rival).
- **Career:** 20 years → **5-year story + endless mode**.
- **Web demo:** stays, but only as a **demo of Year 1** (prologue + Chapter 1).
  The full game is the Windows build. The web demo has its own size budget (§15).
  It ends on the podium of the harbor contest ("Prove It at the Festival"), after the
  scene with Northgate's man (user, 2027-01-01; it used to end with the Dock, which
  took hours of saving): a thank-you card leads back to the main menu, and loading that harbor shows the card again. Rules in `Demo`
  (`game/scripts/demo.gd`); the `Web` export preset carries the feature tag `demo`.
- **Still out of scope:** multiplayer, accounts, cloud save, mobile, AI rival
  companies, modding, paid DLC.

### 0d. Pre-release polish (interview, 2026-12-22)

Ships as separate PRs in this order, with a playtest between them.

| PR | Topic | Decision |
| --- | --- | --- |
| 1 | Fixes | Music error on lazy-loaded tracks; Settings in the harbor menu; everyday chats give 0.05 hearts once a day per person, so friendship comes from gifts and requests. |
| 2 | Unlock tasks | **Finish a visible task, then still pay.** Covers fishing grounds, rods/reels/lines/lures, boats and parts, buildings and buyers. Locked entries show the task and its progress. Steady pace: early tasks take 1–3 in-game days, late ones a season. Old saves keep everything they own, and recorded progress counts. |
| 3 | Logbook | **Open leather book** with nothing around it (#272). Left: the fish in watercolor (drag to turn), name, stamp, record, Solveig's note. Right: where and when to catch it, colors seen. Folded corners turn the page; Fish and Angler are index tabs. |
| 4 | Fishing | Casting: moving hot spots, a perfect cast, fish that visibly react to the lure rhythm (with fake nibbles), and lure/depth/weather/time matching with Logbook clues. Fight: telegraphed species moves with a matching answer, last-stand phases for big and rare fish, a clean-play streak that raises grade, XP and price but risks a snap, and stronger impact. Common fish stay relaxed; rare, big and legendary fish can be lost. HUD: tension, reel, drag and line out in **one bottom-center cluster**, only warnings near the fish. |
| 5 | Tutorial | **Gunnar guides the first day** step by step, locking off-path controls (greyed dock buttons with lock icons, clock paused until time-pass, Mira Solis hired, boat returns before unlock). Skip lives in the harbor menu (`Esc`) with a confirmation. First-time tips for later features, replayable unlocked from the Help page (#243). |
| 6 | Map depth | Terraced, richer Skarra terrain; distant islands and haze behind all three harbors; a backdrop per fishing ground; clear shallows, seabed and darker deep water. Inside the existing draw-call and fps budgets. Built in `sea_backdrop.gd`; the farthest zoom tilts up (-44° to -29°) so the islands are in frame. |

The Sea Chart (#276) is a folded paper chart on a wooden table. Every ground shows
its days, cost and storm risk, or what still keeps it closed, without a click. A
paper slip on the right tells more about the chosen ground, boat or harbor and has
the one main button; a tray below has a place for every berth.

The Logbook is an open book as wide as the screen between the top bar and the
dock. While a panel is open, banners use the gap in the top bar. Toasts are paper
slips in the middle of the screen, above everything (asked for in the playtest of
2027-01-01).

Chosen from mockups the same day: a landed fish hangs over the water with a paper tag
on a string; the Cold Store has one tab per job and explains each one; every building
level looks different, and the office grows with the harbor tier at no extra cost.

Fishing (PR 4, fight reworked in §0e): every species has 1-4 announced moves
(`moves` in `species.json`). Rarity sets gauge speed, HP, pull, warning time and
snap time (`FishFight.RARITY_RULES`). Rare, epic and 8 kg+ fish make a last stand.
The clean streak (0-5) pays +10% XP and +4% price a level and one grade from
level 4; it shortens the snap time. A cast let go at the marker is perfect: a soft
splash and keener fish. Two bubbling hot spots drift around the water. Weather and
hour change how fast a species bites, and the clue panel shows what the Logbook
knows about the fish by the lure.

Tutorial (PR 5): `HarborGuide` reads eight steps and sixteen tips from
`game/data/tutorial.json`: look around, catch three, sell, meet Gunnar in town,
hire, sail, let a day pass, goodbye. A step ends with its prologue quest, its
event or its button, and the step is saved with the harbor. In the fishing view the
card follows the cast, reel, strike, fight and landing, and bites wait 2.5 times
longer. A tip shows the first time its panel or event comes up, once per player,
and can be turned off in Settings. Help (main menu and harbor menu) lists
everything, brings the tips back and replays the first day.

Unlock tasks live in `game/data/unlocks.json` (45 entries) and `SimUnlocks`.
Money, tier, chapter and reputation needs still apply on top of a finished task.
Always open: Harbor Shallows, Outer Shelf and each branch's first waters, the
café, auctions, wholesaler, cannery, keeper's kitchen and market hall, the skiff,
smoker, cold store and starter lures. Players see tasks on the locked card and in
the Quest Journal's Unlocks tab, closest first. Saves from before the tasks keep
what they own and count recorded progress.

### 0e. Simpler fishing, calmer screens (interview, 2026-12-23)

These replace the older rules where they differ.

| Topic | Decision |
| --- | --- |
| Lure rhythm | **Removed.** Hold reels in, letting go sinks the lure. No Steady, Twitch or Pause anywhere. |
| Fight | **One button and one gauge.** The gauge starts at zero and fills while you hold. Green drains the fish's HP and brings it closer; red snaps the line. No drag, no rod leaning. |
| Fish moves | **Stay, on the same button.** A jump lowers the green, a dive raises it, a run or a head shake kicks the gauge. |
| Losing a fish | Below green the distance grows. It escapes when the distance reaches the line's length. The player sees it coming and can recover; the fish gets no HP back. |
| Landing | **Automatic** when the distance is nearly zero. No net or gaff timing. Less HP means the fish comes in faster and fights lighter. |
| Popups and panels | Wider, more room, icons and picture cards in place of sentences. Popups first, then the Fleet, Market, Crew, Gear and Harbor panels in a second PR. |

### 0f. One clock, crew at work (playtest, 2026-12-23)

These replace the older rules where they differ.

| Topic | Decision |
| --- | --- |
| Clock | **One clock for hour and date.** A new day starts when the clock passes midnight. A full day takes 5 minutes at 1× (the pace of Harvest Moon: Back to Nature), 2.5 at 2×, 1:40 at 3× (`HarborHUD.DAY_SECONDS`). `+1d` skips to the same hour tomorrow. The hour is saved. |
| Start | The harbor **runs at 1×** after a new game or a load. |
| Calling the lure back | Right click or `R` winds the lure in at once for a new cast. In a fight it lets the fish go; the lure is kept. |
| Catch card | Stays at least **3 s** before a click or `Space` closes it, with a countdown; the fishing day waits meanwhile. |
| Crew places | **Everybody stands where their job is** (`CrewJobs`): clerk at the office desk, mechanic in the boat shed, cook at the stove, trainees in the training shed, resting crew seated, the others on rounds between their own spots. A new day does not move them. |
| Lighthouse | A soft, warm, additive beam that sweeps at night; stronger, and lighting the ground, once the lighthouse is restored. |

### 0g. Pre-release features (interview, 2026-12-23)

Rules and numbers: [docs/plans/pre-release-features.md](docs/plans/pre-release-features.md).

| Topic | Decision |
| --- | --- |
| Crab and lobster pots | Bought at the Net Loft ($40, six per harbor, opens after 12 fish by hand), set and hauled from the Sea Chart without a boat. One bait per pot, ready on day 3, best until day 5, empty after day 10. A storm over the ground can wreck pots; the chart warns first. Numbers in `data/pots.json`, rules in `SimPots`. |
| Pella's kitchen | The Kitchen tab in Town, once the café is open. Eight recipes: three known, one more per heart with Pella. Fish leaves the home Cold Store, the player keeps the heat between two lines for 11 to 18 seconds (same button and assists as the fight), and the dish sells the next day. Rough pays 8% over the café's raw price, good and perfect 33 to 60% over. A recipe cooked well can be left to Pella for a little less. One pot, two from 3 hearts; the same dish within a week pays 15% less each time; a dish of the week pays 20% more. An unfinished dish counts as rough, so fish is never lost. Numbers in `data/recipes.json`, rules in `SimKitchen` and `HeatGauge`. |
| Seasons in the harbor | The land changes, not only the props: fresh green and blossom in spring, dry grass in summer, orange trees and falling leaves in autumn, snow on ground, roofs and decks in winter. One shader with four global values does it (`season_land.gdshader`, `SeasonPaint`), so it adds no draw calls and covers Skarra, both branches and the fishing views. `SeasonDressing` puts out tubs, parasols, pumpkins or a lit tree, and lanterns on autumn days 10 to 16. Low effects drops falling snow, leaves and petals. |
| Photo mode | `K` in any harbor, from the harbor menu, or on the catch card to pose with the fish. The tree is paused, a camera of its own pans, turns, tilts and zooms inside the harbor's bounds, and closing gives back the hour, camera and HUD. Six hours, seven looks, vignette, postcard or square frame, logo. The title is written on the postcard itself, 32 characters the font can print, or stays "Greetings from" the harbor (#219). PNGs go to Pictures/Harbor Hook, or to the browser's downloads. `PhotoMode` holds the state; `harbor_spike.gd` says what to hide and where the camera may go. |
| Debt | An event choice may put you in debt, but its card says so and by how much. |

### 0h. Balance pass (#104, 2026-12-24)

Measured with `game/tools/balance_run.gd`: three auto-players (daily hand fisher,
captain with crew, casual) play the whole story by the real rules.

| Topic | Rule |
| --- | --- |
| Reputation | Fills over the story, not in two weeks. A grade B crate gives 0.0015 (grade A and smoked twice that, grade D takes twice that away), a dish 0.01 to 0.02. Sales, dishes and aquarium visitors count less the closer the harbor is to five stars (`SimCompany.reputation_room()`). Quest rewards are about a third of what they were. |
| Festival rivals | 4.6, 3.0 and 1.2 kg in the first contest. They get 0.6 kg heavier for each time you placed and 0.6 kg lighter for each miss since then, so Chapter 1 can always be finished. |
| Measured pace | At 1× the Finale opens after about 10 hours for a daily hand fisher and 20 to 22 hours for the other two. |
| Council vote | (Changed in §0j: four days after the player asks for it.) On the **first Autumn 15 after the Finale opens**, whatever the year (user, 2026-12-24). It used to be fixed at Year 5, 46 hours in at 1×. The Harbor King also waits for the Finale, not for Year 5. Older texts here that say "Y5" mean this. |

### 0i. Clearer for players (playtest, 2026-12-25)

- Indonesian reads like an Indonesian player talks. Terms players know better in
  English stay English, the outfit names too (`docs/locale/glossary-id.md`).
- Money is grouped, and shortened to K, M and B (rb, jt, M) from $10,000 where room
  is short. The tooltip has the exact amount.
- Speech, thoughts, letters and Logbook pages look different, and letters print
  with a soft voice. Skipping a scene skips its dialogue and the scenes chained to it,
  but stops at a choice that decides something.
- You cook in Pella's kitchen (`CafeKitchen`), not in a popup over the harbor.
- Gunnar's tour shows instead of telling: one line why, then actions with their keys
  that tick off, and a moving picture for each fishing moment.

### 0j. A harbor you live in (M21, #311)

Decided from the owner's playtest list of 2026-12-30. Where this differs from older
sections, this one counts.

| Topic | Decision |
| --- | --- |
| Endings | The player never sees an ending's letter, rank or needs, before or after it (#292). A choice with no way back says so. |
| After the ending | Story steps, requests and collections close with any ending, an early sale too, and the Notice Board stays empty. Contracts, legends, festivals and awards go on (#296). |
| Chapter | The quest card and the journal name the chapter and the step (#293). |
| Unlocks | Every row says what the thing does before it says what it needs (`gives` in `unlocks.json`, #297). |
| Kitchen | Dishes sit under "Ready to cook", "Fish still missing" and "Pella teaches these later". A dish without fish has one button that leads to it (#299). |
| Calendar | A paper wall calendar (`Y`, or click the date): one season a page, festivals, birthdays (gifts count three times), deadlines, boats, freight and works (`SimAgenda`, #291). |
| Season goals | Each season the player picks one of three goals (angler, trader, neighbour) with bronze, silver and gold steps. A step pays the moment it is reached; the medal hangs in the Awards tab when the season ends (`SimAmbitions`, #295). |
| Pause | Everything in the world stands still, the sea and the weather too (`WorldTime`, #309). |
| People | Every named person and every hand on the crew has a look of their own, in the world and on the card (`data/looks.json`, #302). |
| Your character | A new harbor starts with a creator: hair, face, skin, outfit, colors and hat, or "Surprise me". "Change look" in the pause menu does it again later. Old saves keep their outfit until then (#303). |
| On foot | `R` (or the person button beside the views) puts you in the harbor: walk with WASD or a click, `Shift` runs, `E` uses what the paper tag names. A new game starts on foot; the view from above stays one key away and does everything it did before. Only the harbor and town are walked, not the branches (`HarborWalk`, `WalkMap`, `Walker`, #306). |
| Townsfolk | The nine named people keep daily routines (`data/townsfolk.json`) and are talked to where they stand; the Town panel's Talk button still works. What they say follows hearts, season, weather, time and story (`SimTalk`, `data/talk.json`, #306). |
| Crew | Every hand can be talked to: praise, a meal, or their home story, once a day (#301). |
| Side quests | People ask in person: "!" over somebody with a question, "?" over somebody who waits for what you have, in the harbor and in the Town panel. "Not now" is fine, they ask again another day. Once a day somebody may walk up to you. Fish a person asked for can be handed over in the talk. The Notice Board holds two requests (it was three) and at most one made-up errand (#305). |
| Personal stories | Each of the nine named people has a story at 3 hearts and one at 4 (`data/quests/hearts.json`, `data/dialogue/hearts.json`), with scenes of their own and things to find on foot (`WalkFinds`). They are offered in person only and never touch the endings (#306). |
| Every day | Each morning brings one happening (`SimToday`, `data/happenings.json`): a shoal or a quiet sea, a market mood, a visitor to talk to, something lost to bring back or a small hunt, plus small finds on the ground. The quest card names it in one "Today" line. Solveig's ten bottle letters turn up this way. Nothing here is required or touches the endings, and it stays quiet during the tutorial (#300). |
| Story steps | Six to ten steps a chapter, most of them talks, dishes, finds and practice on foot. Every step has a `recap` the journal tells again under "Story so far". Side steps marked `parallel` run beside the main one and the chapter closes when all are done (#294, #298). |
| Torn pages | Solveig cut five pages out of the logbook and gave them to Gunnar, Ebbe, Noor and Juno; the last is under the pier. Together they tell why the boats left: the fleet emptied the Shelf itself, Northgate bought the empty boats and the harbor's debt, and Solveig paid it back alone. Each chapter opens one (#294). |
| No empty waits | When a story step needs a contest, the mayor calls one four days later (a "Harbor Evening", at most seven days away). The council meets four days after the player asks for it, not on Autumn 15. While a step waits, the quest card counts the days and names something to do meanwhile (#298). |
| Scenes | Everybody who speaks in a story scene is on stage: they walk in, turn to each other, and the camera cuts to the speaker. Townsfolk and passers-by step aside meanwhile. Scenes bring props (ferry, trawlers, the tarp) and sounds. A story talk that begins by itself, or from above, is staged on open ground the same way. Reduced motion puts everybody in place and holds the camera (`CutsceneStage`, `data/cutscenes.json`, #304). |
| Festivals | One a season, each at its own place with its own tune and its own thing to do: the **Blossom Regatta** (spring 18, beach: a rowing race on one button, `RowRace`), the **Midsummer Fire** (summer 15, headland: five bundles of driftwood, then light it and join the ring), the **Harbor Festival** (autumn 15, green: the fishing contest, also from the weighing table all day) and **Lantern Night** (winter 20, quay: hear three people's stories, then choose who your lantern is for). Everybody stands there all day and talks about it, never in rain, fog or storm. `data/festivals.json`, `SimFestivals`, `FestivalDay`, `FestivalGround` (#307). |
| Difficulty | Picked for a new harbor, on its own second step: **Calm** (as before, and what old saves are), **Salty** (offered first) or **Stormy**. One row of factors a level in `data/difficulty.json`: sale prices, buyer saturation, wages and overhead, big costs, town projects (milder, the story waits for them), spoiling (Stormy only), reputation, contest and race rivals, storms, fish strength and the green band. The first dock costs the same on every level. Settings can lower the level, never raise it. Auto-players finish the story on Salty in about 1.1 to 1.9 times the days of Calm; on Stormy a careless captain can go broke (`SimDifficulty`, #308). |
| Design scale | One scale for text, space, borders and corners in every screen, checked by `tools/check-ui-scale.mjs` in CI. Audit with pictures: `docs/design-audit.md` (#310). Six text sizes (12, 14, 16, 20, 24, 28), one title lettering and one orange for panels and popups, and a wooden frame for every panel (approved 2026-12-30). |
| Finding your way | A minimap sits at the bottom left in every harbor and turns with the camera. `O` or a click opens the big map with names, people and the quest's goal, and walks you there. The pictures under it are baked with `tools/bake_harbor_maps.gd` (`HarborMap`, `MapGuide`). |
| Shortcuts | In a new harbor a panel's dock button and key open once the player walked up to its place (`SimPlaces`). Until then they say where to go, and links, quest buttons and clicks on a building walk there. The Logbook, Quest Journal, calendar and saves are always open, branch harbors are not locked, and old saves and New Game+ know every place. |
| Quest card | Portrait, chapter and step, title, to-do list with count and bar, place, one main button. Today's happening and the season goal have their own card below (`QuestTracker`). |
| Talk camera | Every talk and scene shot is checked against the real walls, roofs and props, and moves to a side where both faces show (`SightLine`). |

---

## 1. Goal

- Ship a complete, original fishing-company sim with a beginning, middle and
  end: 8–12 hours of story, then endless play.
- Free web demo (Year 1) on itch.io → Windows build on Steam.
- A stranger should: finish the prologue without help, fish by hand by choice
  after the tutorial, explain one trip report, notice the spoil clock without
  text, and want to see the next chapter.

## 2. Concept

One-liner: *Inherit your aunt's crumbling pier on a fading island, fish it back
to life with your own hands and a crew you train, and decide who owns the bay
when the trawlers come.*

**Two layers, one world** (unchanged): hands-on fishing in the 3D world, and
running the company from the diorama. Both now feed the story and the town.

**Pillars:**

1. **Your hands matter.** Hand fishing is the best way to catch rare fish, to
   raise grades, to learn species, and to grow the owner's perks. It is never
   required for income.
2. **Fresh fish is a clock.** Every decision about selling, icing, processing
   and contracts comes back to the spoil clock.
3. **A harbor you can see grow.** Each tier changes the coastline, the town and
   the number of boats in the cove.
4. **A town worth saving.** Named people with requests, a story with choices,
   and an ending that reflects how you fished (including whether you overfished).

## 3. Audience and session

- PC players who like light management sims (Game Dev Tycoon, The Executive,
  cozy builders) and casual fishing games (Dredge-lite, Animal Crossing
  fishing, Stardew fishing). 18–45.
- Sessions of 30–90 min; pause any time; save anywhere; autosave weekly and at
  the start of each chapter.
- Readable at 1080p and on a laptop; no color-only cues (grade = letter +
  color + icon). Assist options for fishing (§7.8).

---

## 4. Story and storyboard (feature #10)

### 4.1 Setting

- **Skarra Isle**, a small island in a cold northern sea. The town of
  **Lyngvik** sits on a slope above a sheltered cove on the south coast.
- The fishing fleet left a decade ago. Shops are shuttered, the lighthouse is
  dark, the ferry comes once a week.
- **Aunt Solveig**, the last harbor-master, has died and left you her pier
  shack, a tarped boat, and her logbooks (which double as the tutorial voice
  and the fish journal's flavor text).

### 4.2 Cast

| Character | Role in play | Role in story |
| --- | --- | --- |
| **You (the owner)** | Player character; name + look chosen at start | Heir to the pier |
| **Aunt Solveig** (logbook only) | Tutorial tips, species notes | Her notes reveal why the fleet left |
| **Pella** (café owner) | First restaurant buyer; requests | First friend in town; reopens the café in Ch1 |
| **Gunnar** (shipwright) | Boat parts shop | Repairs your boat; restores the old slipway |
| **Old Ebbe** (lighthouse keeper) | Weather forecasts, night fishing | Wants the lighthouse lit again (Ch2) |
| **Dr. Noor Haddad** (marine biologist) | Shows fish stock data on the sea chart | Arrives in Ch3 to study the collapse of the Outer Shelf |
| **Mayor Ingrid Moen** | Town restoration board | Calls the council vote in the finale |
| **Juno Park** (ferry captain) | Opens the route to branch harbors | Restores the ferry in Ch4 |
| **Mara Quinn, Captain Hal** | Festival rivals; occasional buyers | Old fleet families who return if the harbor grows |
| **Calder Voss** (Northgate Trawling Co.) | Buyout offers, market pressure | Antagonist: wants exclusive rights to the bay |

All names, the island and the company are fictional. *(Locked in M13 #72; see [`docs/storyboard/README.md`](docs/storyboard/README.md) and `docs/storyboard/storyboard_sheet.png`.)*

### 4.3 Story structure (5 in-game years)

Each chapter is one in-game year. A chapter has **3–5 main quests**, ends at
the autumn festival or the year-end review, and unlocks the next harbor tier or
system. Optional townsfolk requests run alongside.

| Chapter | Year | Theme | Main goals | Unlocks |
| --- | --- | --- | --- | --- |
| **Prologue — "The Letter"** | Y1 spring, ~20 min | Arrival, tutorial | Catch 3 fish, sell, fix the boat, take her out, hire your first deckhand | Hand fishing, market, first boat, crew |
| **Ch1 — "Lights in the Café"** | Y1 | Get the business running | Supply Pella's café 3 times, build the cold store and smoker, win or place at the festival | Tier 2 **Dock**, second berth, townsfolk board |
| **Ch2 — "The Dark Headland"** | Y2 | Light the lighthouse | Fund the lighthouse repair, catch a night species, survive the first storm season. Calder Voss makes the **first buyout offer** (choice). | Night fishing, weather forecast, Outer Shelf, Tier 3 **Harbor** plans |
| **Ch3 — "The Empty Shelf"** | Y3 | Ecology | Outer Shelf yields crash (Northgate trawlers). Help Dr. Haddad survey 3 grounds; choose to rest a ground or keep fishing it; build the aquarium | Fish stock overlay, aquarium, Tier 3 **Harbor** |
| **Ch4 — "The Ferry Home"** | Y4 | Reach out | Restore the ferry with Juno, open the first **branch harbor**, deliver to a mainland contract, keep the town projects going | Branch harbors, fleet of 3+, Tier 4 **Port** |
| **Finale — "The Council Vote"** | Y5 | Decide the bay | Reputation, town restoration and ground health are tallied. The player calls the council, which votes four days later (§0j). A last **legendary catch** can swing an undecided vote. | Ending + endless mode |

### 4.4 Endings

Scored at that festival from four meters shown all game in the Town panel:
**Reputation** (0–5★), **Town restoration** (0–10 projects), **Sea health**
(average fish stock across your grounds, %), **Buyout** (refused or accepted).

| Ending | Condition | Epilogue |
| --- | --- | --- |
| **A — "The Lantern Harbor"** (best) | Buyout refused; rep ≥ 4★; restoration ≥ 8; sea health ≥ 60% | The council grants the bay to a harbor cooperative you lead. The fleet families return. Montage of the busy port, the lit lighthouse, kids at the aquarium. |
| **B — "Our Little Cove"** | Buyout refused; rep ≥ 2.5★; restoration ≥ 5 | You keep the cove; Northgate keeps the outer waters. Cozy, small, alive. |
| **C — "Northgate Bay"** | Buyout accepted at any point, **or** thresholds for B not met | Bittersweet: trawlers fill the bay; you keep Aunt Solveig's shack and fish from the pier at sunset. |

- Accepting the buyout ends the story early (a deliberate "quit" ending) with a
  confirm dialog that shows the cost.
- After any ending: **endless mode** continues the same save (festivals,
  legendary hunts, branch harbors, contracts). Ending C offers "New Game+"
  (keep the fish journal and owner perks).
- No mid-story game over. If money stays below −$500 for 30 days, the bank
  offers a loan (story event) and Calder Voss repeats his offer.

### 4.5 Town restoration (feeds the ending)

10 projects, each funded with money plus a quest (e.g. "deliver 20 kg of
smoked mackerel to the opening feast"). Each one changes the town in the
diorama and gives a lasting bonus.

| Project | Bonus |
| --- | --- |
| Pella's Café | Restaurant buyer, daily small orders |
| Lighthouse | Night fishing, storm warnings 2 days ahead |
| Slipway | Boat repairs at half cost, bigger hulls |
| Fish Market Hall | New buyer with high saturation limit |
| Ice House | Ice budget −30% |
| Net-maker's Cottage | Cheaper gear, net repair |
| Ferry Pier | Branch harbor route, tourists |
| Aquarium | Tourist income, trophy display |
| Festival Stage | Bigger festival prizes, extra contest |
| Boat Club | Trainee deckhands (cheap, low level) |

### 4.6 Storyboard (key scenes)

Cutscenes are short (≤ 30 s), skippable, and built from the game's own assets:
a camera move on the diorama + dialogue box with portrait + one animation per
character. No pre-rendered video.

| # | Scene | Shot | Beat | Gameplay after |
| --- | --- | --- | --- | --- |
| S1 | Ferry arrival | Wide shot of Skarra Isle from the sea at dawn, slow push in to the cove | The ferry horn; the dark lighthouse; the town shuttered | Title card, name and look |
| S2 | The shack | Interior of the pier shack, dusty; zoom on the logbook | Solveig's letter: "The sea still gives, if you listen." | Goal: catch 3 fish |
| S3 | First catch | Over-the-shoulder on the pier, fish splashes into the net | Logbook page fills in (first-catch know-how) | Selling tutorial |
| S4 | Tarp off | Gunnar pulls the tarp off the boat, dust and gulls | "She'll float. Probably." | Take her out yourself |
| S5 | Pella | Café front, shutters half up | Pella: "If you bring fish, I'll open." | Ch1 quest chain |
| S6 | Festival Y1 | Festival stage at dusk, lanterns, rivals line up | Mara Quinn: "Solveig's kid? Let's see." | Contest |
| S7 | The offer | Calder Voss's sleek trawler moors at the end of the pier; low angle | Buyout offer #1 (accept/refuse) | Ch2 |
| S8 | Lighthouse lit | Night, the beam sweeps the cove for the first time | Old Ebbe salutes; the town lights come on one by one | Night fishing |
| S9 | Empty nets | Crew hauls an empty net on the Outer Shelf; Northgate trawlers on the horizon | Dr. Haddad arrives on the ferry | Ecology quests |
| S10 | The ferry | Ferry departs to the branch harbor with your crate stack aboard | Juno: "Mainland's listening now." | Branch harbor |
| S11 | Council vote | Town hall, all named characters; the votes tally as lanterns lighting | Ending branch | Epilogue |
| S12 | Epilogue | Slow orbit of the harbor at sunset in its final state (A/B/C variants) | Credits roll over your fish journal | Endless mode |

Deliverable: a storyboard sheet (12 panels, rough thumbnails) in
`docs/storyboard/` before M13 starts. Thumbnails can be screenshots of the
diorama posed with the capture tool, with arrows for camera moves.

---

## 5. World and map (features #1, #6)

### 5.1 Skarra Isle diorama

- One island mesh, about 3× the current playable area, built once in Blender
  (or assembled from Kenney Nature Kit cliffs, rocks and trees) and exported as
  glTF. The camera only frames the cove and its plots; the rest of the island
  is backdrop.
- **Layout (south coast):**
  - **The cove**: sheltered water, a sand-and-shingle beach on the west side,
    the pier in the middle, rock shelf on the east.
  - **Town of Lyngvik** on the terraced slope behind (8–12 houses + restoration
    buildings). Houses light up at night.
  - **Lighthouse headland** to the east, with a path.
  - **Breakwater** built at Tier 3, closing the cove mouth.
  - **Cliffs and pines** on the north side; sea fog beyond.
- **Coast plots:** 8 numbered plots (A–H) along the shore. Each plot holds one
  building and unlocks at a harbor tier. The plot grid replaces the current
  hard-coded room positions in `harbor_set.gd` / `harbor_diorama.gd`.
- **Water:** extend `shaders/harbor_water.gdshader` with a shoreline foam mask
  (a baked distance-to-shore texture, since depth-texture effects are limited
  in the Compatibility renderer) and shallow/deep color from the same texture.
- **Camera:** bounds grow with tier. Add a "town view" bookmark and a
  "headland view" bookmark (keys 1–3).

### 5.2 Harbor tiers

| Tier | Name | Requirements | Adds |
| --- | --- | --- | --- |
| 1 | **Pier Shack** | Start | Pier, office, cold store, net loft, smoker spot, 1 berth, starter plots A–D |
| 2 | **Dock** | Ch1 done, $3,000, rep 1.5★ | Quay wall, 2 berths, crane, plots E–F |
| 3 | **Harbor** | Ch2 done, $12,000, rep 2.5★ | Breakwater, 3 berths, plot G |
| 4 | **Port** | Ch4 done, $35,000, rep 3.5★ | Ferry pier, 4 berths, big crane, plot H |

Each tier upgrade is a construction event: scaffolding and workers for 5–10
days, then a short camera reveal. Rooms keep their own 2–3 upgrade tiers.

*M11 implementation note:* the 4 starter rooms sit on plots A–D from Tier 1;
plots E–F open at Dock, G at Harbor and H at Port. The 7 v4 building types are
options on free open plots (one instance each, up to 8 built buildings). The
listed money is paid when construction starts (5/7/10 days for Dock/Harbor/Port);
chapter requirements (`ch1`/`ch2`/`ch4`) are enforced once M13 authors chapters,
and an empty `story.chapter` counts as met during M11. M13 should record
completed chapters (or revisit the chapter rank mapping) once it sets
`story.chapter`.

### 5.3 Buildings (plots)

Office, Cold Store, Smoker, Net Loft (gear workshop), Bait Station, Crew Mess
(rest, morale), Training Shed (crew XP), Sales Counter, Cannery (Tier 4),
Aquarium (Tier 3), Boat Shed (repairs, boat parts). Each building is a cut-away
room like today's `cutaway_room.gd`.

### 5.4 Sea chart and fleet

- A separate view (key **M** or the Fleet button): a stylized paper chart of
  the sea around Skarra Isle, drawn in 2D (Control nodes + a textured
  background) for clarity and low cost.
- **Grounds:** 6 home grounds (Harbor Shallows, Outer Shelf, Kelp Trench, Seal
  Rocks, Northern Banks, The Deep) + 2 per branch harbor. Each shows travel
  days, bands, species seen, **stock %** (after Ch3), and weather.
- **Boats** on their routes with a name flag; click for the trip.
- **Fleet:** boats are data with a hull class (Skiff, Cutter, Longliner,
  Trawler), crew slots, hold size and part slots (§8.3). Several trips can run
  at once (one per boat).

### 5.5 Branch harbors (late game)

- **Saltbridge** (mainland coast town): deep grounds, a cannery buyer, big
  contracts. **Kestrel Rock** (tiny outpost island): trophy and legendary
  waters, few buyers.
- Each branch harbor is a **smaller diorama** (3 plots, prebuilt layout) you
  switch to from the sea chart. Shared money and reputation; separate cold
  store, crew roster and berths.
- A **harbor manager** (clerk role, level 5+) runs the branch when you are
  away: sells by your standing rules (e.g. "sell A/B at wholesaler, smoke C").
- Ferry routes move stock between harbors (1–2 days; spoil clock keeps running).
- **As built (M16):** Saltbridge opens with Juno's Chapter 4 route; Kestrel Rock
  is chartered after it (rep 3.0, $3,200). Each has 3 plots (office and cold
  store prebuilt, one free), 2 grounds, its own buyers and a second berth tier.
  Skarra to Saltbridge takes 1 day at $4 a crate, Skarra to Kestrel Rock 2 days
  at $7; Juno's hearts take 5% off per heart. Standing rules per grade are sell
  (best price or a named buyer), smoke, ship to Skarra or keep, and a crate on
  its last day is always sold. The manager also sends boats out, repairs hulls
  and keeps a cash floor. A weekly report shows net, costs, fish and tips.

---

## 6. Views and camera

| View | Use | Notes |
| --- | --- | --- |
| **Diorama** | Management, ~70% of play | Existing perspective camera; bounds grow per tier; bookmarks |
| **Fishing (3D)** | Hands-on fishing | New (§7). Camera descends from the diorama to an over-the-shoulder shot at the pier or on the boat deck |
| **Sea chart** | Fleet, grounds, branches | 2D chart overlay |
| **Cutscene** | Story beats | Scripted camera on the diorama, letterbox bars, dialogue box |

---

## 7. Hands-on fishing redesign (features #3, #7)

### 7.1 Why redesign

The v1 side cut-away works but reads as a separate minigame on a diagram: the
fish are flat sprites, the fight is one timing bar, and upgrades only widen a
zone. v4 moves fishing into the same 3D world and gives each phase its own
skill, so upgrades, lures, perks and weather all have a place to act.

### 7.2 Session flow

1. **Arrive.** Camera moves from the diorama to an over-the-shoulder view of
   the owner on the pier or boat deck. The sea is the same water shader.
2. **Read the water** (5–20 s). Clues: diving birds, ripples on the surface,
   jumping fish, **fish shadows** in clear shallows, and the **sonar** panel on
   a boat (shows depth and fish arcs; better parts show species icons).
3. **Cast.** Aim with the mouse (reticle on the water), hold to charge power,
   release. Wind (from weather) drifts the lure; the reticle shows the drift.
   Distance is limited by rod tier.
4. **Work the lure.** Hold to reel in, let go to sink. Nearby fish show an
   **interest meter** (a small "?" → "!" over the fish shadow). A lure the species
   likes, at its depth, fills it faster. Depth = how long you let it sink
   (shallow / mid / deep, gated by line and winch).
5. **Strike.** On a bite the rod tip dips, the line twitches and a sound plays.
   Click within the strike window. Too early pulls the lure away; too late and
   the fish spits it.
6. **Fight.** The core skill (see 7.3): keep the gauge in the green.
7. **Land.** Automatic once the distance is nearly zero.
8. **Result card.** 3D fish turntable, species, **length (cm) and weight (kg)**,
   grade, "New record!" or "First catch!", color morph, and XP gained.

A session is a **fishing day** of 90–150 s real time (a day clock on screen),
paused game clock (as now). "Auto-fish the rest" stays.

### 7.3 Fight model

State per hooked fish: `tension` (the gauge), `stamina` (share of HP left) and
`line_out` (distance).

- **Gauge:** starts at zero, fills while you hold (left mouse or `Space`), falls
  when you let go. How fast depends on the fish's rarity.
- **Green:** drains HP and shortens the distance. The less HP, the faster it comes.
- **Red:** the line snaps after a short grace (`snap_time()`).
- **Below green:** the fish swims off. When the distance reaches the line's length
  it escapes. HP never comes back.
- **Moves**, announced first and answered with the same button: **jump** (green
  drops: let go), **dive** (green rises: hold), **run** and **head shake** (kick the
  gauge: correct it).
- **Handling score** = time in the good tension band, few spikes, quick
  landing. Feeds grade (7.6).

### 7.4 Fish behavior (AI)

Each fish in view is a lightweight state machine: **Wander → Notice (lure in
range) → Follow → Strike** or **Flee** (spooked by a bad cast near it,
too-visible line, or noise). Parameters per species in `species.json`:
`notice_radius`, `lure_likes`, `spook`, `school_size`,
`time_of_day`, `weather_likes`. Schools move together; legendaries spawn alone
with a special ripple and music cue.

### 7.5 Places and modes

| Mode | Where | Notes |
| --- | --- | --- |
| Pier | Home cove | Shallow band; free; Prologue tutorial |
| Boat (skipper) | Any ground you sail to | Bands of the ground; sonar; boat bobs with waves; crew can help net big fish |
| Night | After the lighthouse (Ch2) | Night-only species; lantern light radius on the water |
| Festival contest | Cove, Y1–Y5 | 60 s, heaviest total vs rivals (existing rule) |
| Legendary hunt | Specific ground + conditions | One named fish per ground (§9.3) |
| Branch waters | Saltbridge / Kestrel Rock | New species set |

### 7.6 Grade from hand fishing

`grade = base(ice box tier, weather) + handling bonus (0 to +2 steps)`
capped at A, with a separate **"Hand-caught"** tag that some buyers pay
+15–30% for (Pella's café, aquarium, restaurant contracts). Trips you skipper
still give +1 grade to the whole haul (existing rule).

### 7.7 Why hand fishing stays worth it (benefits list)

- Rare species, color morphs, trophies and legendaries: **hand only**.
- +1 to +2 grade steps from handling; "Hand-caught" price premium.
- First-catch know-how and fish journal entries.
- **Owner XP → angler perks** (§8.4).
- Crew morale +10% on trips you skipper ("Skipper's presence").
- Quests and town requests that ask for hand-caught fish.
- Festival contests and the finale's legendary catch.
- Bait: small hand-caught fish can be turned into bait (§8.2).

Auto-fish stays: expected haul × crew skill, never better than a good hand
session.

### 7.8 Controls and assists

- Mouse: aim/cast, hold to reel.
- Keyboard: arrows/WASD + Space, fully playable.
- Assists (settings): auto-strike, wider tension band, no snap (line only
  slips), slower fish, hold-to-toggle reel, colorblind-safe tension colors.

### 7.9 Implementation notes

- New scene `scenes/fishing_3d.tscn` + `scripts/fishing/` folder:
  `fishing_controller.gd` (state machine), `cast.gd`, `lure.gd`,
  `fish_agent.gd`, `fight.gd`, `fishing_hud.gd`.
- Keep the `CatchResult` contract (`sim/catch_result.gd`) and extend it:
  `length_cm`, `weight_kg`, `morph`, `lure_id`, `handling`, `hand_caught`,
  `is_record`, `is_legendary`. Bump the save schema (§15.4).
- Line: a `Curve3D` sagging between rod tip and lure, drawn with an
  `ImmediateMesh` strip each frame. Rod bend: a few bones on the rod mesh, or a
  vertex shader bend driven by tension (cheaper, works on web).
- Fish under water: draw the fish mesh with a depth-fade tint and the shadow as
  a projected blob, so no refraction is needed (Compatibility renderer).
- Keep `fishing_session.tscn` until the new scene reaches parity, then delete it (done: removed in M8, #30)
  and port `verify_m1_fishing.gd` to the new contract.
- Gate (M8): a stranger lands 5 fish in 5 minutes without help and says the
  fight was the fun part; 60 fps in the web build on the RTX 3050 laptop and a
  mid-range iGPU. The player half was deferred to the M18 external rounds
  (#105) on 2026-12-14; the perf half passed (§15.3).

---

## 8. Upgrades and progression (feature #7)

All costs are first-pass; tune with the balance script.

### 8.1 Rod / reel / line (Net Loft, then Boat Shed)

| Part | Tier 1 | Tier 2 | Tier 3 | Tier 4 | Stat |
| --- | --- | --- | --- | --- | --- |
| **Rod** | Aunt's bamboo | Fiberglass ($150) | Carbon ($600) | Master-built (quest from Gunnar) | Cast distance, aim steadiness, tension buffer |
| **Reel** | Old spinning | Smooth ($120) | Heavy-duty ($500) | Big-game ($1,500) | Reel power, line length |
| **Line** | Mono 6 kg | Mono 12 kg ($60) | Braid 25 kg ($250) | Fluoro leader ($400) | Max tension; fluoro lowers spook (stealth) |

### 8.2 Lures and bait (Bait Station)

| Item | Best for |
| --- | --- |
| Spoon | Mackerel, herring, sea trout |
| Jig | Cod, pollock, ling |
| Soft shad | Sea bass, bream |
| Popper | Garfish, tuna (summer) |
| Squid lure | Squid, cuttlefish (night) |
| Deep rig | Halibut, monkfish, The Deep |
| Live/cut bait | Everything; more bites, less selective |

- Lures wear and can be lost on snags or snaps. Bought, or crafted in the Bait
  Station.
- **Bait crafting** turns grade-D fish and bycatch into bait. This gives the
  spoil clock's losers a use and links the management and fishing layers.

### 8.3 Boat parts (Boat Shed / Gunnar)

| Slot | Effect on crew trips | Effect on hand fishing |
| --- | --- | --- |
| **Engine** | Travel days −, range to far grounds | Faster arrival, more time per fishing day |
| **Hull** | Storm safety, larger hold | Less boat rocking in the fight |
| **Sonar** | Haul range narrows (better forecasts) | Shows fish arcs → species icons → sizes |
| **Ice box / live well** | Grade kept at sea; live well brings fish home alive for the aquarium | Same |
| **Winch** | Deep band for crew trips | Deep band, faster landing of heavy fish |
| **Lights** | Night trips | Night fishing from the boat |

### 8.4 Angler perks (owner XP)

Owner XP from hand fishing (more for new species, bigger fish, clean fights).
Owner level 1–20, one perk point per level, four short branches (5 perks each):

- **Finesse:** wider strike window; +tension band; "Perfect Hook" chance (fish
  starts at 70% stamina).
- **Strength:** faster reel; heavy fish drain faster; lands fish from farther out.
- **Instinct:** see interest meters from farther; rare spawn chance +; legend
  clue reveals.
- **Trader:** haggle +5–10% at sale; "Hand-caught" premium +; contract slots +1.

---

## 9. Fish redesign and fish journal (feature #5)

### 9.1 Art direction

- Low-poly, clay-toy look matching Kenney kits: flat-shaded, 150–600 tris per
  fish, one material with a palette texture (gradient strip) so a species and
  its morphs are a texture swap.
- **Base meshes:** the Quaternius *Animated Fish* pack (CC0, 50+ fish, FBX/OBJ/
  Blend, rigged with swim animation) as a starting point; remodel or recolor
  in Blender for species it lacks. Keep a per-asset row in
  `game/assets/CREDITS.md`.
- **Swim animation:** a vertex shader (sine wave along the body axis, amplitude
  rising to the tail, speed from velocity) instead of skeletons. Cheap,
  one shader for all fish, and works in the Compatibility renderer. Flatfish
  use a vertical wave; squid use a pulse.
- **Size variants:** each catch rolls a length in the species range; the mesh
  scales and the record list tracks the biggest.
- **Morphs:** rare colorings (golden, albino, spotted, dusk) at ~1/150, worth
  2–3× and wanted by the aquarium.
- **2D cards:** a Godot tool script renders each fish in a `SubViewport` on a
  turntable (front three-quarter, soft studio light) to PNG for the journal,
  HUD and crates. Replaces `game/assets/fish/*.png`.

### 9.2 Species list (first pass, 24 + 6 legendaries)

| Ground | Common | Seasonal | Rare (hand-only) |
| --- | --- | --- | --- |
| Harbor Shallows (pier) | Sardine, Herring, Flounder | Garfish (spring) | Sea Trout |
| Outer Shelf | Mackerel, Pollock, Whiting | Sea Bass (summer) | John Dory |
| Kelp Trench | Black Bream, Wrasse | Squid (night, autumn) | Cuttlefish |
| Seal Rocks | Cod, Haddock | Lumpfish (spring) | Wolffish |
| Northern Banks | Ling, Redfish | Bluefin Tuna (late summer) | Halibut |
| The Deep | Tusk, Monkfish | Conger Eel (night) | Anglerfish |
| Saltbridge waters | Plaice, Hake | Sprat (winter) | Turbot |
| Kestrel Rock waters | Pollack, Coalfish | Porbeagle (catch-and-release only) | Lobster (pots only) |

Existing species (sardine, mackerel, bream, snapper, cod, squid, jellyfish)
carry over; **snapper is renamed or replaced** (not a northern fish), and
**jellyfish stays a hazard**, not a catch.

### 9.3 Legendary fish (one per home ground)

| Legend | Ground | Condition | Logbook clue |
| --- | --- | --- | --- |
| Old Copperjaw (giant cod) | Seal Rocks | Winter, storm day | "He feeds when the sea is angry." |
| The Silver Widow (huge herring school leader) | Harbor Shallows | Spring dawn | "Only at first light, only once a year." |
| Lantern Queen (anglerfish) | The Deep | Night, after the lighthouse | "Look for a light that isn't ours." |
| Greywall (giant halibut) | Northern Banks | Calm, slack tide | "She lies flat as a door." |
| Storm Tuna | Northern Banks | Late summer, wind ≥ strong | — |
| The Harbor King | Any (finale) | Finale open, rep ≥ 4★ | Solveig's last page |

Each is a unique fight (multi-phase: run, sulk, final dash) and a trophy for
the aquarium.

### 9.4 Fish journal (collection log)

Pages per species: card render, found where/when, best lure, record size,
morphs seen, times caught, flavor note in Solveig's voice. Completion rewards:
know-how, lures, a title, and rep.

**Shipped (M9).** The catalogue ships all 34 §9.2 names plus the six §9.3
legendaries. 32 fish are rod-catchable; the porbeagle is catch-and-release and
the lobster and the Brown Crab (Harbor Shallows, Outer Shelf) only go into pots
(§0g) and are not part of a ground's set. Eight grounds are in data, the first three
playable. Each catch rolls a 0.72–1.28× length, derives weight from it, and has
a 1/150 chance of a 2–3× morph. Meshes are original code-built geometry (the
Quaternius pack is a shape reference only, CC0, not shipped), animated by
`fish_swim.gdshader`; `render_fish_cards.gd` produces the 200 cards. The journal
is the HUD panel `fish_journal_panel.gd`: ground sets, silhouettes and hints,
species pages, morph gallery, first-catch pop, and one-time set rewards.

---

## 10. Crew 2.0 (feature #8)

### 10.1 Rules that fix bug #1

- A boat can sail only with a **skipper** (a hired skipper **or the owner**)
  and its hull's **minimum deckhands** (Skiff 0, Cutter 1, Longliner 2,
  Trawler 3).
- Each crew member can be in **one place at a time** (a boat at sea, a room,
  or resting). Busy crew cannot be picked.
- The Plan Trip panel shows a crew picker per boat; **Send** stays disabled with
  a reason ("Needs a skipper", "Needs 1 more deckhand", "Mira is at sea") until
  the rules pass. The sim enforces the same rules, so the UI cannot bypass them.

### 10.2 Roles

| Role | Works at | Main stat effect |
| --- | --- | --- |
| Skipper | Boat | Haul size, grade at sea, storm safety |
| Deckhand | Boat | Haul size, landing speed, net/gaff help |
| Processor | Smoker, Cannery | Batch speed and quality |
| Clerk | Office, Sales Counter, branch manager | Price, contracts, forecasts |
| Mechanic (new) | Boat Shed | Breakdown odds −, repair cost − |
| Cook (new) | Crew Mess | Morale and fatigue recovery |

### 10.3 Stats and growth

- **Skill** (role stat, 0–100), **Stamina**, **Morale** (0–100),
  **Fatigue** (rises per sea day, falls when resting in the Crew Mess).
- **XP** from work (trips, batches, sales). **Level 1–10.** Level raises skill
  and wage.
- **Perks at levels 3, 6, 9:** choose 1 of 2. Examples:

| Role | Lv 3 | Lv 6 | Lv 9 |
| --- | --- | --- | --- |
| Skipper | *Weather Eye* (storm odds −30%) / *Lucky Charts* (+1 species roll) | *Ice Discipline* (grade +1 on landing) / *Fast Hauls* (sea days −1) | *Legend Sense* (crew can spot legend clues) / *Fleet Captain* (+5% to all boats) |
| Deckhand | *Strong Back* (hold +10%) / *Knot Master* (gear loss −50%) | *Night Owl* (night trip bonus) / *Steady Hands* (bycatch → bait) | *Second Skipper* (can skipper a Skiff) / *Gaff Ace* (helps you land trophies) |
| Processor | *Oak Smoke* (smoked value +10%) / *Quick Hands* (batch −1 day) | *Salt Cure* (new product: salt fish) / *Zero Waste* (offcuts → bait) | *House Recipe* (brand bonus) / *Cannery Lead* (cannery +20%) |
| Clerk | *Haggler* (+5% price) / *Ledger* (wages −10%) | *Contract Book* (+1 contract) / *Forecaster* (3-day market forecast) | *Harbor Manager* (runs a branch) / *Market Maker* (saturation recovery +) |

- **Traits** (1–2 each, from a list of ~16): positive, negative, and pair
  effects, e.g. *Early Riser* + *Night Owl* on the same boat = morale −;
  *Storyteller* raises the whole crew's morale; *Seasick* (stat − on rough
  days, fades with level).
- **Training Shed:** spend money and time to give XP without sailing.
- **Hiring:** candidates arrive on the notice board each week (Boat Club gives
  cheap trainees). You see 1 trait before hiring, the rest after a trip.
- **Events:** raise requests, a bad trip mood, a crew member's small personal
  request (a townsfolk-style quest).

---

## 11. Quests (feature #9)

### 11.1 Quest system

- Data-driven: `data/quests/*.json`. A quest has `id`, `type`
  (`story` / `request` / `collection` / `contract` / `milestone`), `giver`,
  `prereqs`, `objectives[]`, `deadline_days` (optional), `rewards`,
  `on_complete` (unlocks, dialogue id).
- **Objective types:** `catch` (species, count, min grade, hand-caught, size),
  `deliver` (to buyer, by day), `sell_total`, `build`, `upgrade`, `reach_tier`,
  `hire` (role, level), `trip` (ground, count), `keep_stock` (ground ≥ %),
  `festival_place`, `journal` (species count), `talk`.
- A **Quest Journal** panel and a **tracker** (the current Goals card becomes
  the tracker; pin up to 3).
- The Prologue's quests replace today's `get_goals()` tutorial list.

### 11.2 Quest types

| Type | Source | Example | Reward |
| --- | --- | --- | --- |
| **Story** | Chapter script | "Fund the lighthouse lamp ($2,500 + 10 kg smoked cod for the keeper's feast)" | Unlocks, cutscene |
| **Townsfolk request** | Notice board, NPC portraits | Pella: "5 grade-A mackerel by Friday" | Money, **friendship** (0–5 hearts), items |
| **Fish collection** | Fish journal | "Catch all 5 Outer Shelf species" | Know-how, lures, title |
| **Contract** | Buyers | Market Hall: 50 kg cod every 2 weeks for a season | Steady income; breach costs rep |
| **Milestone** | Always on | "Sell 1 tonne", "10 trips with no spoiled crate", "Catch a golden morph" | Rep, titles; maps to Steam achievements later |

### 11.3 Friendship

Each named NPC has 0–5 hearts from finished requests and gifts (their favorite
fish). The first chat of the day adds 0.05; more chats that day add nothing.
Hearts unlock bonuses: Pella pays more for hand-caught fish, Gunnar
sells Tier 4 parts, Old Ebbe gives storm warnings, Dr. Haddad reveals stock
numbers, Juno gives cheaper ferry freight.

---

## 12. Extras (feature #11)

### 12.1 Weather and storms

- States: Clear, Cloudy, Fog, Rain, Windy, Storm. Seasonal odds per ground
  (extends `grounds.json` `storm_odds`).
- **Forecast:** 1 day on the radio; 2 days with the lighthouse; 3 with a clerk
  perk. Shown on the sea chart and the HUD date card.
- **Effects:** species activity (cod like storms, mackerel like calm), cast
  drift, boat rocking in the fight, fishing day length, crew trip risk by hull,
  spoil speed in summer heat.
- **Visuals:** rain and spray particles (GPUParticles3D is supported in
  Compatibility; keep counts low for web), fog density in the Environment,
  wave height uniform in the water shader, darker sky tint in `time_of_day.gd`,
  lightning flashes, flags and smoke bend with the wind.
- **Storm events:** boat damage, crew injured (rest days), lost gear; a well
  equipped boat and a good skipper reduce them.

### 12.2 Fish stock ecology

- Each ground keeps a **stock % per species** (0–100). Daily logistic regrowth:
  `stock += r × stock × (1 − stock/100)` with r per species (sardine fast, ling
  slow).
- Every catch removes stock (crew trips by tonnage, hand catches small).
  Northgate trawlers remove a scripted amount from the Outer Shelf in Ch3.
- Low stock → smaller hauls, smaller fish, fewer rare spawns. Very low stock →
  species absent until it recovers.
- **Resting a ground** (no trips for 30 days) speeds regrowth ×2.
- Shown on the sea chart after Ch3 (Dr. Haddad), as a bar per species.
- Feeds the **Sea health** ending meter (§4.4) and gives the player a reason to
  spread trips around grounds instead of farming one.

### 12.3 Trophy aquarium

- Built on the Tier 3 plot. Tanks (start 3, up to 12 with upgrades).
- Fish must arrive **alive** (live well part) or be **mounted** (trophy wall,
  for legendaries).
- **Visitors per day** = f(sum of tank rarity, town restoration, reputation,
  weather, season). Ticket income + reputation.
- Tanks need upkeep (feed, cleaning) — a light job for a processor or cook.
- Display swaps keep it fresh: visitors get bored of the same tanks (a gentle
  use of the saturation idea).

### 12.4 Fleet and sea chart

See §5.4. Fleet adds: boat purchase from Gunnar or second-hand listings,
per-boat condition (repair), per-boat crew assignment, and a "standing orders"
option for repeat trips (route, gear, sell rules) so late game is not menu
busywork.

### 12.5 Before release, and the parking lot

Decided 2026-12-23: these five ship before release, in this order: lobster and crab
pots, cooking in Pella's café, seasonal harbor decorations, photo mode, localization
(English + Bahasa Indonesia). Plans: `docs/plans/pre-release-features.md`. All five are built
(2026-12-24).

Not scheduled: gamepad support; Steam achievements and cloud save.

---

## 13. Animation (feature #2)

### 13.1 Characters

- The Kenney **Mini Characters** models we already ship
  (`game/assets/models/mini-characters/*.glb`) contain 32 clips, including
  `idle`, `walk`, `sprint`, `sit`, `pick-up`, `holding-both`, `holding-right`,
  `interact-right`, `emote-yes`, `emote-no`, `jump`, `drive`. Today the game
  only loops one clip via `HarborArt` (`harbor_art.gd:206`).
- Add a small `CharacterAnimator` component: an `AnimationTree` with a state
  machine (Idle, Walk, Carry, Work, Sit, Celebrate, Sad, Drive) and blend times,
  driven by what the staff agent is doing.

| Situation | Clip(s) |
| --- | --- |
| Walking between rooms | `walk` (blend to `sprint` when late) |
| Carrying crates from boat to cold store | `holding-both` + a crate attached to a hand bone |
| Working at smoker, desk, nets | `interact-right` loop, `sit` at the desk |
| Owner at desk | `sit` |
| Boat skipper | `drive` |
| Good sale, festival win | `emote-yes`, `jump` |
| Lost fish, storm damage | `emote-no` |

- **Fishing animations** (cast, reel, hold rod, net, gaff) are not in the kit.
  Plan: make 5 short clips in Blender on the Kenney rig (the rig is simple) and
  import them as an extra `AnimationLibrary`. Fallback: procedural arm bone
  rotation driven by the fight state.
- **Movement:** replace waypoint walking with a `NavigationRegion3D` navmesh on
  the pier and quay plus `NavigationAgent3D`, so staff path around new
  buildings as plots fill. Keep simple avoidance.
- **Faces and mood:** mood bubble icons (existing) + idle variety (look around,
  stretch) every 8–15 s.

### 13.2 World and props

- Boats: bob and roll with wave height, wake trail, departure turn, mooring
  rope tension.
- Crane swinging crates at Tier 2+; forklift-style cart at Tier 3.
- Lighthouse beam (rotating cone + flare), town windows light up at dusk.
- Flags, nets and laundry with a vertex wind shader driven by weather.
- Gulls flock, land on posts, steal a fish from a crate (rare gag).
- Fish: swim shader (§9.1), jumping fish arcs, splash particles.
- Construction: scaffolding rises, workers hammer, dust puffs.

### 13.3 UI motion

Tweened panel slides (exists), coin fly-to-counter on sales, crate grade flip
animation, quest-complete banner, level-up burst on crew portraits, fish card
turntable.

---

## 14. Music and sound (feature #4)

### 14.1 Music system

- Autoload `Music`: two `AudioStreamPlayer`s with a tween crossfade.
  `AudioStreamInteractive` was dropped after M17: it only knows the clips it had
  when playback began, so it could not switch to lazy-loaded tracks (§14.4).
- **States:** Menu, Harbor Day, Harbor Dusk/Night, Fishing Calm, Fishing Fight,
  Fishing Legendary (from the bite on: the player may know it is a legend), Festival, Storm, Story Moment, Ending.
- **Ambience** on its own bus: waves, gulls, rain, wind, town chatter, creaking
  rope; volume follows camera zoom and weather.
- **Stingers:** first catch, record, legendary appears, chapter complete,
  level up.
- Buses: Master → Music, Ambience, SFX, UI; volumes in Settings (extends the
  current mute/volume in `harbor_audio.gd`).
- Keep the procedural SFX synth for UI ticks; add sampled SFX for reel clicks,
  splashes, net, gaff, crowd.

### 14.2 Sources (phase 1: free tracks)

Check each track's license page before adding it and log it in
`game/assets/CREDITS.md` (title, author, URL, license, date).

| Source | License | Notes |
| --- | --- | --- |
| OpenGameArt.org (filter CC0) | CC0 | Search "folk", "sea", "tavern", "calm" |
| FreePD.com | CC0 | Small catalog, calm pieces |
| Kenney audio packs (e.g. Music Jingles, Interface Sounds) | CC0 | Stingers and UI sounds |
| incompetech.com (Kevin MacLeod) | CC-BY 4.0 | Credit required in game credits and store page |
| Pixabay Music | Pixabay Content License | No credit required; verify the license allows use inside a sold game at time of download |

Wanted mood: Nordic folk and coastal acoustic — accordion, fiddle, nylon
guitar, tin whistle, soft piano; slower and sparse at night, a jaunty reel for
the festival, low drones and percussion for storms.

### 14.3 Phase 2: original soundtrack (before Steam)

- Option A — commission: 8–10 loops (2–3 min each) + 8 stingers from a
  composer on a buyout or non-exclusive license. Budget it in §16.
- Option B — compose: Bosca Ceoil / LMMS / BeepBox for sketches, record a real
  instrument or two over the top.
- Deliver stems (melody, bed, percussion) so the music system can layer them.
- **Done 2026-12-28 with option B:** `tools/soundtrack/compose.py` writes and
  renders all ten loops and five stingers around one shared theme. Loops stay
  near a minute to keep the 8 MB web budget, so the game plays the mixes; the
  stems are rendered next to them but not shipped.

### 14.4 Web budget

OGG Vorbis ~96–128 kbps, looped with loop points set in the import. Load the
menu and Harbor Day tracks with the game; load the rest lazily after the first
frame. Target ≤ 8 MB of music in the web demo.

---

## 15. Technical plan

### 15.1 Architecture changes

- `sim/harbor_sim.gd` (832 lines) would triple with v4. Split it into plain-data
  modules owned by a thin `HarborSim` facade (same public signals, so the HUD
  and diorama keep working):
  `calendar.gd`, `market.gd`, `inventory.gd` (crates, stock, spoil),
  `fleet.gd` (boats, parts, trips), `crew.gd`, `quests.gd`, `story.gd`,
  `town.gd` (restoration, friendship), `ecology.gd`, `weather.gd`,
  `harbor_layout.gd` (tiers, plots, buildings), `branches.gd`.
- Data in `game/data/`: new `boats.json`, `parts.json`, `lures.json`,
  `perks.json`, `traits.json`, `quests/`, `dialogue/`, `npcs.json`,
  `projects.json`, `weather.json`, `legends.json`, `plots.json`.
- **Autoloads:** `App` (lifecycle, safe quit, cache cleanup — see bug B2),
  `Music`, `Settings`, `SceneRouter` (diorama ↔ fishing ↔ chart ↔ cutscene).
- **Dialogue:** a small in-house runner (JSON lines: speaker, portrait, text,
  choices, effects). Dialogic 2 is the alternative if branching grows, but the
  in-house runner is lighter for web.
- **HUD:** `harbor_hud.gd` (835 lines) splits into panels:
  `plan_trip_panel.gd`, `crew_panel.gd`, `build_panel.gd`, `market_panel.gd`,
  `quest_panel.gd`, `journal_panel.gd`, `town_panel.gd`.

### 15.2 Rendering

Compatibility renderer stays. No SSR/SDFGI/volumetrics. Shaders: water
(extend), fish swim, wind sway, rod bend, shoreline foam. Particle counts
scale with a "Effects: Low/High" setting.

### 15.3 Performance budgets

| Target | Budget |
| --- | --- |
| Windows build | 60 fps at 1080p on an RTX 3050 laptop; 60 fps at 720p on a mid-range iGPU |
| Web demo | ≤ 35 MB first load (Brotli), music lazy-loaded; 60 fps on a mid-range laptop browser |
| Draw calls (diorama, Tier 4) | ≤ 400; use MultiMesh for houses, crates and rocks |
| Diorama hitch / node budget | `longest_freeze_ms` ≤ 400 ms, `node_count` ≤ 5000 in the extended bench (m11_panels reports panel open time) |
| Characters on screen | ≤ 20 animated; distant ones drop to `idle` with reduced update rate |

**Fishing perf gate (#18, measured 2026-12-13, decision: go with 18 fish, no reductions).**
`FishingBench` plays a boat day by itself (cast, bite, fight, land, again) for 20 s after a 3 s warm-up:
open `index.html?bench=fishing` (result in the console and `window.harborBench`), or run desktop with `-- --bench=fishing`.

| Machine | Renderer | Resolution | fps avg | fps 1% low | Draw calls |
| --- | --- | --- | --- | --- | --- |
| RTX 3050 laptop, desktop build, vsync off | Compatibility (OpenGL 3) | 1280×720 | 493 | 360 | 122 |
| Same laptop, Chromium (Electron 44), Intel iGPU | WebGL 2 (ANGLE D3D11) | 1843×1037 | 59.7 | 55.4 | 129 |
| Same laptop, Chromium, Intel iGPU, portrait pane | WebGL 2 | 1280×2384 | 60.0 | 60.0 | 88 |
| RTX 3050 laptop, 30-fish M9 bench, desktop, vsync on | Compatibility (OpenGL 3) | 1280×720 | 59.8 | — | 133 |

The browser numbers are capped by the display's 60 Hz. M9 web export (2026-12-14):
`index.wasm` 30.5 MB + `index.pck` 4.1 MB uncompressed = 34.9 MB total, under
the 35 MB first-load budget before Brotli. The 30-fish bench peaks at 133 draw
calls and 26.5k primitives.

**Re-measured 2026-12-23** (after #182; `--bench=m11_night` is the same port at
night with the lighthouse beam). Desktop on the RTX 3050 at 1280×720, vsync off;
web in headless Chrome on the Intel iGPU at 1456×720, Low effects. The laptop was on battery when
last checked, and web runs swing by about 10 fps.

| Bench | Desktop fps avg / 1% low | Web fps avg / 1% low | Web before #182 |
| --- | --- | --- | --- |
| `fishing` | 245 / 140 | 34–46 / 14–30 | 32–49 / 15–37 |
| `m11` | 357 / 296 | 38–39 / 31 | 35 / 29 |
| `m11_night` | 315 / 229 | 45–57 / 38–50 | 41 / 33 |

#182 did not slow anything down. The web build misses its 60 fps target on this
iGPU; fishing also has single hitches of about 145 ms.

**Web loading (#106, measured 2026-12-24).** Godot compiles every material once with
all light types and lightmaps on, a version this game never draws. On the Intel iGPU
that took about 5 s each and blocked the page for about 100 s on a first visit. A
script in the `Web` preset's `html/head_include` strips those parts before the browser
compiles them; the versions that are drawn stay as they are. First visit now: about 20 s
in headless Chrome and 24 s in Firefox. Remove the script if the game ever uses lightmaps.
Download: 44.9 MB raw, about 19 MB with Brotli.

**Tier 4 diorama gate (#53, measured 2026-12-15).** `M11Bench`
(`index.html?bench=m11` on web, `-- --bench=m11` on desktop) seeds a built
Tier 4 port (plots E–H built, 6 town projects open, 2 staff) and reports
`HARBOR_BENCH`; `tools/capture_m11.gd` prints `M11_PERF` (3D-only and full-HUD)
and saves review shots. Static geometry is batched (`HarborArt.merge_static`),
small props drop shadow casting, and the water shader/mesh was simplified.

| Machine | Renderer | Resolution | Draw calls 3D / +HUD | fps avg 3D / +HUD |
| --- | --- | --- | --- | --- |
| RTX 3050 laptop, desktop, vsync off, High effects | Compatibility (OpenGL 3) | 1280×720 | 272 / 387 | 470 / 443 |
| Same laptop, desktop bench (`--bench=m11`), vsync off | Compatibility (OpenGL 3) | 1280×720 | 275 | 542 (1% low 420) |
| Same laptop, desktop on Intel iGPU (one run), High effects | Compatibility (OpenGL 3) | 1280×720 | 273 / ~388 | 105 / ~68 |
| Same laptop, headless Chrome 159, Intel iGPU, default Low effects | WebGL 2 (ANGLE D3D11) | 1280×720 | 275 | 50.5 (1% low 37.6) |

The headless-Chrome harness is slower than the target browser: the unchanged M8
fishing bench (`?bench=fishing`) measured 48.2 fps / 225 draws there against the
59.7 fps Electron result above, so the Tier 4 web run is in line with M8. Web
builds default to Low effects (no sun shadows/bloom, 1024 shadow atlas) and High
remains selectable in Settings. M11 web export (2026-12-15): `index.wasm`
30.5 MiB + `index.pck` 4.38 MiB = 34.9 MiB uncompressed (about 35.2 MiB with
the 0.27 MiB `index.js` and loader), well under the 35 MB budget after Brotli.

**Branch harbor check (#92, #93, measured 2026-12-22).** `tools/capture_m16.gd`
prints `M16_PERF` with the full HUD, vsync off, Low effects, 1280×720, RTX 3050
laptop: Saltbridge 216 draws / 177 fps, Kestrel Rock 194 draws / 210 fps. The
home diorama sleeps while a branch is on screen. High effects, the iGPU and the
web build were not measured for branches; they belong to the M18 release gate.

**Extended benchmark suite and single-command runner (#255, 2026-12-27).**
`M11Bench` and `FishingBench` still accept `--bench=m11`, `--bench=m11_night`
and `--bench=fishing` (desktop `-- --bench=<mode>`, web `?bench=<mode>`) with the
original meaning, and add realistic coverage:
- diorama: `m11_hud`, `m11_night_hud`, `m11_tier1`, `m11_spring|summer|autumn|winter`
  (HUD visible) and `..._3d` (HUD hidden), `m11_storm`, `m11_storm_3d`, `m11_fog`,
  `m11_panels` (tours all 13 major management panels), `m11_saltbridge`, `m11_kestrel`.
- fishing: `fishing_pier`, `fishing_deep`, `fishing_hud_off`.
Every run prints one `HARBOR_BENCH {json}` line (and sets `window.harborBench` on web) with
`fps_avg`, `fps_1pct_low`, `frame_ms_p99`, `frame_ms_max`, `load_ms`, `longest_freeze_ms`,
`draw_calls_max`, `draw_calls_avg`, `primitives_max`, `node_count`, `preset`, `hud_visible`,
`season`, `weather`, `harbor`, `viewport`, `renderer`, `platform`, `vsync`; `m11_panels`
adds `panels_toured`/`panel_open_ms_max`, and fishing adds `fish`/`states_visited`/`catches_landed`.
Optional overrides: `--bench-warmup=<s>`, `--bench-duration=<s>`,
`--bench-preset=low|medium|high` (web `?bench_warmup=`, `?bench_duration=`, `?bench_preset=`;
presets are not persisted). `tests/verify_m20_bench_smoke.gd` checks routing, percentile math,
every mode and the JSON schema headless with zero leaks.

`node tools/perf-bench.mjs` is the single-command runner (Node ESM, no npm dependencies).
It supports `--suite=quick|standard|seasons|shaders|presets`, explicit
`--benches=... --presets=...`, desktop Godot runs and optional `--mode=web --web-dir=exports/web`
(Playwright if installed, otherwise headless Chrome CDP), optional warm-up runs and a median
of `--runs` measured runs (default 2 after 1 warmup), `nvidia-smi` clock/power/temperature
telemetry when available, `results.json` + Markdown `report.md` output, and
`--compare=<baseline results.json>` tables. It enforces the budgets below: draw calls
≤ 400, `longest_freeze_ms` ≤ 400, `node_count` ≤ 5000 and optional `--budget-fps-min`;
it exits 1 on a breach (use `--no-fail-budget` to report only), including for a deliberately
heavy change. On this WSLg RTX 4050 a fresh desktop process spends ~20 s compiling shaders
before sampling, so use the default 120 s timeout or more. Paired method: run the same
command on the base commit with `--label=before`, then on the branch with
`--label=after --compare=<before>/results.json`, on an idle machine and with the same
resolution/preset/GPU; quote the median metrics and nvidia-smi clocks/power.

**#257 shipped baseline (RTX 4050, 1280×720, vsync off).** Before #250/#252/#257 the
graphics presets PR measured: `m11` 17.6 fps / 243 draw calls; `m11_night` 19.8 fps;
`fishing` 31.6 fps. After the presets + render optimizations: `m11` High 20.9 fps / 193 dc,
Medium 22.8, Low 33.6 / 142 dc; `m11_night` High 21.8, Medium 26.3, Low 43.0;
`fishing` High 40.3, Medium 42.3, Low 44.1. The same PR's water-noise optimization
(`2c6d77f`) replaced ~21 procedural noise calls per water pixel with a seamless texture.

**December 15→23 slowdown audit (#251, `bb5fc10..281c3ac`).** The range added 433 files
(+56,696/−4,413 lines). Earlier gates ran on a different RTX 3050 Windows build, so the
audit uses the commit diffs plus the RTX 4050 pre-preset baseline (17.6 fps / 243 draws)
recorded by #257. Exact commits behind the slowdown:
- `42649a7` (#145, Dec 21): water shader replaced cheap sine cell ripples with domain-warped
  3-octave `smooth_fbm` for broad/crest/foam/shore plus a warp lerp (~15 noise calls and
  ~60 sin hashes per water pixel), and added the 895-line Sea Chart panel. First big
  per-pixel water cost jump (fixed by #251's noise texture).
- `28a5cae` (#155, Dec 22): added the water `light()` reflection pass with two `pow` lobes
  and dash noise on every lit water fragment; added pause/menu/settings UI.
- `fb71e41` (#161, Dec 22): added the shallow-water seabed/caustics block (up to 8 more
  procedural noise samples per pixel) and the 442-line `SeaBackdrop` distant-island reader,
  terraced island geometry and re-baked shore mask.
- `4b82475` (#154, Dec 22): animation/music pass grew `harbor_set` (+303) and
  `harbor_diorama` (+383) with animated crew, boats and scenery.
- `e42acc2` (#178, Dec 23): the single largest jump — 132 files, +14,107/−2,362 lines:
  new `boat_model.gd`, `island_set`/`town_set` rewrites, `skarra_ground/flora/works`,
  `upgrade_dressing`, `world_batch`, `world_labels`, cutaway rooms, main-menu and panel
  redesigns. Many individual meshes/materials/labels were created before #252 batching,
  raising both draw calls and CPU setup work. Plus new `ground_dabs` texture and rod/wind shaders.
- `e48abc3` (#179, Dec 23): one-button fishing gauge and picture-card popups rewrote
  `hud_modal.gd` (+650 changed) and `fishing_hud.gd` (356 changed), adding overlay redraw work.
- `816b914` (#182, Dec 23): crew at work (`crew_jobs.gd`, +143 `harbor_diorama`, +82
  `harbor_set`), the lighthouse sweep SpotLight and `light_beam.gdshader` beam/flare —
  extra night/High draws and lighting cost.
The water noise optimization from #251 (original branch commit `2c6d77f`) was squashed into
`#257` (`c3d6663`, Dec 27), which also added presets, slept the hidden harbor during
fishing, batched draw calls and cut idle UI redraws (measured +50%). This branch finishes
#251: `season_land.gdshader` now skips
per-season branches and the `glow_tex` fetch when `glow_energy <= 0` (identical pixels),
and `harbor_water.gdshader` early-outs pixels beyond 141 m view depth (fog 100% covers
them in every weather/zoom) and under the baked land mask (shore_mask G > 0.5), and skips
the glint `pow` when `glint_mask` is zero.

**Branch measurements (RTX 4050, 1280×720, vsync off, 2026-12-27).** Clean paired
day/night/winter/fishing runs on this WSLg host are pending an idle machine: shader
compilation leaves a fresh desktop process ~20 s from launch to sampling, and on
Mesa/D3D12 the `m11_night` High/Medium (and `fishing` High) frames intermittently stall
during concurrent headless test runs (the base `c3d6663` shaders stall the same way), while
the headless extended bench suite passes every mode. Completed observations on this
branch (not a clean pair, CPU load varied): `m11` High 14.0–14.5 fps / 230 draws / 1445 nodes /
182.6k primitives; `m11_winter` High 13.0 fps / 309 draws; `m11_night` Low 26.3 fps / 116 draws;
`fishing` Medium 38.5 fps / 129 draws. Exact paired command once the machine is idle:
`node tools/perf-bench.mjs --benches=m11,m11_night,m11_winter,fishing --presets=high --runs=2 --warmup-runs=1 --label=before` on the base commit, then the same with `--label=after --compare=<before>/results.json` on this branch.

**Follow-up 75% optimization pass (#247, #251, 2026-12-28).** Paired Windows runs
(RTX 3050 6GB Laptop GPU, OpenGL 3 Compatibility, 1280×720, High preset, vsync off,
120 Hz desktop ceiling) targeting the remaining GPU/CPU/HUD hotspots:
- `harbor_water.gdshader`: specular `facing > 0.72` early-out before `pow()` in `light()`
  (skips both `pow` calls on ~95%+ of water pixels, single lobe on `simple_water`),
  reused `fbm_a.r`/`fbm_b.g` for ripple dashes (-1 full-screen fetch/pixel), and collapsed
  shallow seabed noise fetches; `SeaSurface` mesh reduced from 32×32 to 24×24 quads.
- `season_land.gdshader`: replaced `sin()` hash with ALU-only hash and reused `patches`
  for winter snow grain (halving winter per-pixel noise cost).
- Night lighting (`harbor_set.gd`, `town_set.gd`, `saltbridge_set.gd`, `kestrel_set.gd`):
  set `light_cull_mask = 1` on inland/town/lighthouse/branch lights (and all pier lights
  on Low) so they no longer trigger full-screen light passes on the 220×220 sea mesh.
- Scene geometry & load (`skarra_works.gd`, `skarra_flora.gd`, `sea_backdrop.gd`):
  box setts/kerbs, simplified flora clusters and thinned horizon pines cut scene triangles
  by ~21–26% (182.8k → 144.0k in `m11`) and CPU scene build time by ~41%.
- `HudIcons` (`hud_icons.gd`) & `HarborHUD`: 32×32 `PackedByteArray` rasterization +
  cached star polygons cut total HUD warmup from 1,757 ms to 521 ms (-70.4%) and
  eliminated idle gameplay hitches.

| Bench (High, 1280×720) | fps_avg (before → after) | 1% low (before → after) | p99 ms (before → after) | freeze ms (before → after) | tris (before → after) |
| --- | --- | --- | --- | --- | --- |
| `m11_hud` | 72.9 → **116.3** (+59.5%) | 12.8 → **80.0** (+525%) | 77.9 → **12.5** (-84%) | 278.9 → **41.1** (-85%) | 193.5k → **154.6k** (-20%) |
| `m11_winter_3d` | 108.0 → **120.0** (cap) | 58.3 → **120.0** (+106%) | 17.2 → **8.3** (-52%) | 22.3 → **10.5** (-53%) | 172.4k → **141.7k** (-18%) |
| `m11_storm_3d` | 113.7 → **119.9** (cap) | 80.2 → **116.6** (+45%) | 12.5 → **8.6** (-31%) | 16.7 → **10.3** (-38%) | 185.3k → **146.4k** (-21%) |
| `m11_night` | 115.6 → **117.2** | 82.0 → **119.2** (+45%) | 12.2 → **8.4** (-31%) | 14.6 → 122.0 | 160.5k → **124.7k** (-22%) |
| `m11` | 111.2 → **121.2** (cap) | 75.0 → **85.7** (+14%) | 13.3 → **11.7** (-12%) | 16.1 → 19.9 | 182.8k → **144.0k** (-21%) |
| `fishing` | 116.4 → **118.6** | 77.6 → **82.5** (+6%) | 12.9 → **12.1** | 17.0 → **14.5** (-15%) | 37.9k → **35.2k** (-7%) |

**Release pass (#109, #306, measured 2026-12-31).** RTX 3050 laptop. Desktop: High, vsync off.
Web: headless Chrome on the Intel iGPU, Low, two runs each. `m11_walk` is a tour of the Tier 4
harbor on foot with the HUD on.

| Bench | Desktop 1920×1080 fps avg / 1% low | Draws | Web 1280×720 fps avg / 1% low | Web freeze ms | Draws |
| --- | --- | --- | --- | --- | --- |
| `m11_walk` | 239 / 159 | 264 | 57.5 / 43.3 | 347 | 207 |
| `m11_walk_night` | not run | - | 56.7 / 31.8 | 121 | 190 |
| `m11` | not run | - | 51.9 / 31.4 | 45 | 182 |
| `m11_hud` | 240 / 120 | 355 | 49.2 / 28.1 | 56 | 297 |
| `fishing` | 160 / 69 | 205 | 58.0 / 38.0 | 55 | 252 |

Desktop holds its budget, also in winter, storm and night with the HUD on (283-360 draws, 189+ fps).
Management panels are not part of the 400-draw limit: the tour of all 13 peaks at 1404 draws and still
runs at 222 fps on desktop. They are the next thing to look at if the web build has to get faster. **The web build on this iGPU still averages 49-58 fps, short of 60**;
runs swing by about 10 fps, and this headless setup has measured slower than a normal browser
window before (see the Tier 4 gate). Desktop on the iGPU was not measured again. Fixed on the way:
the first landed fish froze the browser for 0.6-0.7 s (the catch card's own 3D scene compiled its
shader then; `FishingHUD` now draws it once while it is built), and the map marks took 147 draw
calls (`MapMarks` draws them from one sheet). Diorama benches now start sampling after the HUD has
built its panels, so `m11_hud` numbers from before are not comparable. The fishing bench reports
`freeze_at`.

### 15.4 Save

- Schema **v2** with a migration from v1 (`user://harbor_save_v1.json` →
  `harbor_save_v2.json`): v1 staff become level-1 crew, the single boat becomes
  boat #1, Goals map to Prologue quests, missing fields get defaults.
- Several save slots + autosave slot; chapter-start autosave.
- Save test: round-trip every module (`to_dict` → `from_dict` → equal).
- M16 keeps schema v2: branch harbors and shipments are extra keys, and an M15
  save that already opened Saltbridge gets its harbor on load.

### 15.5 Tests

- Keep the headless verification scripts; add one per milestone
  (`verify_m7_fixes.gd` … ).
- Headless **5-year auto-play** balance run (extends the M2 1-year run): reach
  each ending with a scripted strategy; check money curve, stock curves and
  quest completion.
- **Exit-leak check** (bug B2) in CI.

---

## 16. Bugs and fixes (to do first, M7 — fixed)

### B1. You can send the crew out with no crew ([#9](https://github.com/hafizardd/harbor-hook/issues/9))

- **Where:** `game/sim/harbor_sim.gd:234` `plan_trip()` takes
  `skipper = "crew"` and only checks for an active trip, the ground, the lock
  and money. It never checks `hired_staff`. The HUD "Send Crew" button
  (`game/scripts/harbor_hud.gd:629-631`) is only disabled for locked grounds or
  an active trip. `_recompute_crew_skill()` also starts at a baseline of 0.68,
  so a crew of nobody fishes at 68% skill.
- **Also affected:** `scripts/sim_debug.gd:71`, `tools/capture.gd:23`, and the
  tests that call `plan_trip(..., "crew")` without hiring first.
- **Fix:**
  1. Add `HarborSim.can_launch_trip(boat_id, skipper_id, crew_ids) ->
     {ok, reasons[]}` with the rules in §10.1, and make `plan_trip` call it.
  2. `crew_skill` with no hired skipper = 0 (owner skippering uses the hand
     fishing path instead).
  3. Plan Trip panel: skipper picker (Owner / hired skippers) and deckhand
     picker; disabled Send button with the reason as tooltip; "Hire crew"
     shortcut button when nobody is available.
  4. Mark crew busy while at sea; release on landing.
  5. Reorder tutorial goals: "Hire your first crew member" comes **before**
     "Send the boat on a crew trip" (today the order is reversed in
     `get_goals()`).
  6. Update `sim_debug.gd`, `capture.gd` and tests to hire first.
- **Regression test:** new sim with no staff → `plan_trip(..., "crew")`
  returns `ok: false` with "Needs a skipper"; after hiring a skipper → ok; that
  skipper cannot be picked for a second trip while at sea.

### B2. Leaked GPU resources and objects at exit ([#10](https://github.com/hafizardd/harbor-hook/issues/10))

Log (Windows, Godot 4.8-stable, OpenGL 3.3, RTX 3050):
`Pages in use exist at exit in PagedAllocator` (geometry instances),
`2 RID allocations of type Mesh/Material leaked`, `1 Shader never freed`,
`1 Texture leaked`, `2 RendererSceneCull Instance leaked`,
`8 ObjectDB instances were leaked at exit`.

- **Likely causes** (to confirm with `--verbose`):
  1. **Static caches** that hold GPU resources past shutdown:
     `HarborArt._mat_cache`, `_model_cache`, `_blob_tex`
     (`game/scripts/harbor_art.gd:26-28`) and `HudIcons._cache`
     (`game/ui/hud_icons.gd:7`). Static variables live until the script class
     is torn down, which is after the RenderingServer frees its storage, so
     their materials, textures and shaders show up as leaks.
  2. **Orphan nodes:** 2 leaked scene instances + meshes means two
     `MeshInstance3D` (or a model) were created with `.new()` / `instantiate()`
     and never added to the tree, or were removed with `remove_child()` and
     never freed. Candidates: the owner model swap in
     `harbor_spike.gd:91`, the preview model in `main_menu.gd:201`, helper
     nodes built by `HarborArt.box()` / `cylinder()` that a caller drops, the
     main menu `SubViewport` world when the scene changes.
  3. `MainMenu.pending_launch` (static Dictionary) — harmless data, but clear it
     on use.
- **Fix:**
  1. Reproduce: `godot --path game --verbose` from a terminal, open the menu,
     start a game, quit. Note the leaked classes. Call
     `Node.print_orphan_nodes()` in a debug build just before quit.
  2. Add `HarborArt.clear_caches()` and `HudIcons.clear_cache()` (set
     dictionaries to `{}` and textures to `null`).
  3. New `App` autoload: set `get_tree().auto_accept_quit = false`, handle
     `NOTIFICATION_WM_CLOSE_REQUEST`, and route every quit (menu Quit button,
     window close, tests) through `App.quit()`, which clears the caches, frees
     orphaned helpers, waits one frame, then calls `get_tree().quit()`.
  4. Fix every orphan found in step 1: `queue_free()` after `remove_child()`,
     or add to the tree.
  5. Audit `static var` across the project; ban static Resource caches without
     a `clear` function (note in a CONTRIBUTING section of the README).
- **Regression test:** `tests/verify_exit_clean.gd` boots the main menu and the
  harbor scene for 120 frames, calls `App.quit()`, and CI fails if stderr
  contains `leaked at exit`, `Pages in use exist at exit` or `were never
  freed`. Headless uses a dummy renderer, so also run it locally with the
  OpenGL driver before each release.

### B3. Other cleanup found during review ([#11](https://github.com/hafizardd/harbor-hook/issues/11))

- **Dirty `.import` files** (17 files under `game/assets/` and `game/icon.svg`)
  show as modified on every checkout with LF→CRLF warnings. Add a
  `.gitattributes` (`* text=auto eol=lf`, plus `*.png binary`, `*.glb
  binary`, `*.ogg binary`) and re-commit the import files once.
- **Tutorial order** (part of B1).
- **Bug sweep checklist** before each milestone: play one full in-game year at
  3× speed; save, quit, load mid-trip; resize the window to 1280×720 and
  2560×1440; check the web build console for errors.

---

## 17. Shipped so far (M0–M11)

| Milestone | Result |
| --- | --- |
| M0 | Camera spike, cut-away wall hiding, web export gate (8 MB Brotli) |
| M1 | Gray-box 2D fishing (3 bands, cast, steer, bite, reel, grades, auto-fish), `CatchResult` contract |
| M2 | Plain-data `HarborSim`: calendar, trip pipeline, spoil clock, demand and saturation, quote parity, 1-year headless gate |
| M3 | Live diorama: rooms, crates by grade, smoker, boat departures, 6 staff, click picking, HUD |
| M4 | 5 events, festival contest, goals tutorial, year-end review, save/load v1 |
| M5 | Procedural SFX, main menu with name + 3 looks, Continue |
| M6 | GitHub Actions release CI (web + Windows) |
| Visual overhaul (PR #8) | Kenney models, perspective camera, day cycle, water shader, HUD restyle, fishing view redraw, 3D menu backdrop |
| M7 (v4) | B1–B3 fixed (crew rules, exit leaks, line endings); `HarborSim` split into modules; `App` / `Settings` / `SceneRouter` autoloads; save v2 + v1 migration + 3 slots and autosave; HUD panels; CI runs every test with an exit-leak check; issue templates |
| M8 (v4) | 3D hand fishing: aim/cast, lure retrieve, fish agents and schools, tension fight, net/gaff landing, result card, assists, pier/boat/trip modes, water-reading clues; player gate deferred to M18 |
| M9 (v4) | Fish redesign + journal: 34-name roster + 6 legendaries, 8 ground sets (3 playable), 32 rod-catchable fish, release-only porbeagle, locked lobster, size variants and 1/150 morphs, code-built meshes + swim shader, 200 generated cards, journal with set rewards/titles/lures |
| M10 (v4) | Upgrades + angler perks: rod/reel/line tiers, 7 lures with wear/loss, live/cut bait at the Bait Station, 6 boat parts, owner XP and the Logbook angler tree, hand-caught premiums, trip report; balance gate passed (3.26× hand vs auto) |
| M11 (v4) | Island map + harbor tiers: Skarra Isle terrain/beach/rock shelf/town slope, east-headland lighthouse, baked shoreline mask + foam/water tint, Lyngvik 10-house MultiMesh town + 10 restoration states + dusk windows, plots A–H data, 7 new cut-away buildings, tiers 1–4 with cost/rep/chapter gate + 5/7/10-day construction/reveal, Harbor Board HUD (map, ladder, requirements, shelf, live card, reveal modal), Camera Views buttons + 1–3 bookmark keys, per-tier navmesh staff with avoidance, Tier 4 perf gate (272 3D / 387 with HUD draws, 470 fps desktop) |
| M12 (v4) | Crew 2.0 + fleet + sea chart: levels 1–10 with XP/fatigue/morale/wages, role perks at 3/6/9 for all 6 roles (`crew_perks.json`) wired into trip/processing/sales formulas, 16 traits + pair conflicts/synergies (`traits.json`, 1 revealed before hire), Mechanic & Cook support roles, single-place assignments (free/room/rest/training/sea), weekly hiring board + Boat Club trainees, Training Shed courses, 4 hull classes + second-hand listings + condition/wear/repair (`boats.json`), concurrent trips (`trips[]` keyed by `boat_id`, 3+ parallel verified) + save migration, standing orders (5 unattended trips verified), 7 crew events (`events.json`), bespoke nautical parchment Sea Chart overlay (`M`) with live animated boat chips, and multi-boat diorama berths |
| M14 (v4) | Weather, ecology & aquarium: 6 weather states (`weather.json`) with seasonal/ground weights and deterministic 1–3 day forecast (radio / lighthouse / Old Ebbe / clerk Forecaster perk), `WeatherVFX` rain/spray particles, `wind_sway.gdshader` flags & chimney smoke drift, `TimeOfDay` fog/sky/wave/lightning blending, species weather likes, heatwave spoilage, storm events & mitigation in trip reports; `SimEcology` per-ground/species logistic regrowth, overfishing (<40%), resting (30d → 2×), absent (<8%), live `sea_health` ending meter, Sea Chart forecast pills & Dr. Haddad stock overlay; `SimAquarium` (3→12 tanks, live-well gate, boredom freshness, trophy wall auto-mount, Processor/Cook auto-upkeep, ticket visitors/revenue in finances), live 3D swimming tank fish, and `AquariumPanel` |
| M15 (v4) | Story Ch2–Finale, legends & endings: enriched `town_projects.json` with costs, `restore_project()` API, TownPanel restoration buttons, ending threshold guide & all 10 live project bonuses (including new `market_hall` buyer, `-30%` ice budget, `+15%` hull hold, `-10%` gear / `-15%` lures / daily lure repair, `+50%` festival prizes, daily cafe & ferry income); Ch2 "The Dark Headland" (`S7` buyout, `S8` lighthouse lit, night fishing, Seal Rocks), Ch3 "The Empty Shelf" (scripted Northgate depletion, `S9`, survey 3 grounds, rest-or-fish choice, aquarium, Northern Banks), Ch4 "The Ferry Home" (`S10`, Ferry Pier, `SimBranches` Saltbridge unlock, mainland sales, The Deep); `legends.json` (6 named legendaries, debug spawning, multi-phase `run`/`sulk`/`final_dash` fights, golden ripple clue, `legend` stinger, logbook clue & Aquarium Trophy Wall badges); Finale Council Vote (`S11`, `S12` A/B/C epilogues, buyout confirm dialog, Harbor King swing vote, credits over Fish Journal); Endless Mode (Year 6+), New Game+ (keeps journal, records, XP, perks, titles), bank loan safety net (30d < −$500 + scheduled repayment + Calder repeat offer); 5-year auto-play balance gate (`verify_m15_balance`) reaching Endings A, B and C |
| M16 (v4) | Branch harbors: Saltbridge and Kestrel Rock as playable dioramas (3 plots, 2 grounds, own buyers, crew, boats and stock), harbor switching from the Sea Chart, ferry freight for crates and crew with the spoil clock running, Clerk 5+ harbor manager with standing rules and weekly reports, M15 save migration, unattended-season gate (`verify_m16_sim`, `verify_m16_world`) |
| M17 (v4) | Animation + music pass: `CharacterAnimator` `AnimationTree` state machine across all 32 Kenney clips (Idle/Walk/Sprint/Carry/Work/Sit/Celebrate/Sad/Drive/HoldRod, 8–15 s idle variety, 3-tier distance LOD); retargeted `fishing_anims.tres` library (`fish_hold_rod`, `fish_cast`, `fish_reel`, `fish_net`, `fish_gaff`) + live procedural bone blending and bone-attached net/gaff props in `FishingView`; bone-attached crate hauling from berth to Cold Store on landed trips and station work loops in `HarborDiorama` and `BranchDiorama`; world animation pass (boat wakes, mooring rope tension, swinging Tier 2/4 cranes with hanging crates, Tier 3 quay cargo cart, dual lighthouse beam + warm flare, wind-driven laundry line and Net Loft net, perching and fish-stealing gulls, hammering construction builders); `HudMotion` UI motion pass (coin fly-to-counter, crate grade flip, quest banner spring, crew/owner level-up star bursts, interactive 3D `FishMeshBuilder` turntables in catch result card and Fish Journal) with `ui/reduce_motion` in `Settings`; `Music` autoload on `AudioStreamInteractive` (+ dual-player crossfade fallback) covering all 9 states and 5 stingers with web lazy-loading, 5-bus audio layout (`Master`/`Music`/`Ambience`/`SFX`/`UI`), 9 CC-BY 4.0 Nordic folk/coastal tracks (5.07 MB total, ≤ 8 MB budget) + Kenney CC0 stingers/SFX credited in `game/assets/CREDITS.md`; 6-layer `HarborAmbience` (`waves`, `gulls`, `rain`, `wind`, `town_chatter`, `rope_creak`) scaling with zoom/weather/time + sampled SFX and UI-bus procedural ticks |
| M19 | Pre-release polish: scrolling Settings page, Pause that stops daylight, crew and boats, harbor menu with save-and-leave (`Esc`), retrieve chips that name input, effect and best style, capped water glints at dusk, Sea Chart button icon, demand rolls that survive a save and load |
| M20 | Playtest tune-up ([#162](https://github.com/hafizardd/harbor-hook/issues/162)): left-aligned menu, skipper setup and slot pickers, modal harbor menu, one story quest at a time with accepted side quests, Quest Complete card, jump-to-action buttons, 3-step Plan Trip, Sell All, tighter fights with Year 1 rare fish, visible rod/boat/building upgrades, rebuilt Skarra terrain and town life. Rules in §18 |

---

## 18. Milestones (v4, 8–10 h/week)

Each milestone is an `epic` issue (linked below) with its sub-issues; the
[GitHub milestone](https://github.com/hafizardd/harbor-hook/milestones) tracks
progress and is the live roadmap (this table is the plan, GitHub is the status). Parking-lot ideas are issues labeled `idea`
(#110–#116) with no milestone.

Order: fix bugs and split the sim first, then the riskiest feature (3D fishing)
behind its own gate, then the world, then story content on top of working
systems. Each milestone ends with a headless test, a web export check and a
short playtest.

| # | Milestone | Weeks | Contents | Gate |
| --- | --- | --- | --- | --- |
| **M7** ([#117](https://github.com/hafizardd/harbor-hook/issues/117)) | Fixes + foundations | 2 | B1, B2, B3; split `HarborSim` into modules; `App`, `Settings`, `SceneRouter` autoloads; save v2 + migration; split HUD panels | All v3 tests pass on the new modules; exit-leak check clean; no crew trip without crew |
| **M8** ([#118](https://github.com/hafizardd/harbor-hook/issues/118)) | 3D fishing spike → full | 4 | §7: cast, lure, fish agents, fight, land, result card, assists, pier + boat modes; keep `CatchResult` | Stranger lands 5 fish in 5 min; 60 fps web; fight rated the fun part |
| **M9** ([#119](https://github.com/hafizardd/harbor-hook/issues/119)) | Fish redesign + journal | 2 | §9: 34-name roster + 6 legendaries, 8 ground sets, morphs + swim shader, card renderer, journal panel | All species readable at a glance in the water and on cards |
| **M10** ([#120](https://github.com/hafizardd/harbor-hook/issues/120)) | Upgrades + perks | 2 | §8: rod/reel/line, lures, bait station, boat parts, owner XP and perks | Hand fishing earns ≥ 20% more per in-game day than auto in a mid-game save (but is optional) |
| **M11** ([#121](https://github.com/hafizardd/harbor-hook/issues/121)) | Island map + tiers | 3 | §5.1–5.3: island mesh, cove plots, 4 tiers, construction, navmesh, shoreline foam | Tier 4 diorama ≤ 400 draw calls, 60 fps |
| **M12** ([#122](https://github.com/hafizardd/harbor-hook/issues/122)) | Crew 2.0 + fleet + sea chart | 3 | §10, §5.4, §12.4: levels, perks, traits, roles, fatigue; boats, hulls, crew slots; chart view | 3 boats can sail at once; no rule bypass |
| **M13** ([#123](https://github.com/hafizardd/harbor-hook/issues/123)) | Quests + dialogue + Prologue/Ch1 | 3 | §11, dialogue runner, notice board, friendship, storyboard sheet, Prologue + Ch1 content | New player finishes the Prologue without help |
| **M14** ([#124](https://github.com/hafizardd/harbor-hook/issues/124)) | Weather, ecology, aquarium | 3 | §12.1–12.3 | Overfishing one ground visibly hurts it; resting recovers it |
| **M15** ([#125](https://github.com/hafizardd/harbor-hook/issues/125)) | Story Ch2–Finale + endings | 4 | §4.3–4.6, restoration projects, cutscenes, 3 endings, endless mode | Scripted auto-play reaches each ending |
| **M16** ([#126](https://github.com/hafizardd/harbor-hook/issues/126)) | Branch harbors | 3 | §5.5: Saltbridge, Kestrel Rock, ferry freight, harbor manager | Branch runs a season unattended without losses from bugs |
| **M17** ([#127](https://github.com/hafizardd/harbor-hook/issues/127)) | Animation + music pass | 3 | §13, §14 phase 1 (free tracks), sampled SFX | Every staff action has a clip; music follows all states |
| **M18** ([#128](https://github.com/hafizardd/harbor-hook/issues/128)) | Balance, playtest, release | 3 | 5-year balance run, 2 external playtest rounds, web demo (Y1), Windows build, store page; §14 phase 2 starts | §19 gates pass |
| **M19** ([#137](https://github.com/hafizardd/harbor-hook/issues/137)) | Pre-release bugs + polish | — | Every bug and improvement found before release (first: #133–#136) | All issues closed and tests pass before the web demo (#106) and Windows build (#107) ship |
| **M20** ([#162](https://github.com/hafizardd/harbor-hook/issues/162)) | Playtest tune-up + visual polish | — | #163–#177: menus and saves, quests and guidance, fishing challenge, visible upgrades, terrain and town life | Sub-issues closed, screenshots at both sizes, ≤ 400 draw calls, tests pass |

M8 shipped on 2026-12-14 with its player gate deferred: the 3–5 player playtest
runs in M18's two external rounds ([#105](https://github.com/hafizardd/harbor-hook/issues/105)).
The automated checks and the fishing perf gate (#18, §15.3) passed. The
protocol and results sheet stay in `docs/playtest-m8.md`, so the M18 rounds can
pick them up unchanged.

M9 shipped on 2026-12-14. The catalogue carries every PLAN §9.2 name: 32
rod-catchable fish, the porbeagle as catch-and-release only, and the lobster as
journal data until pots arrive, plus the six §9.3 legendaries as data-only
entries with spawn conditions. All eight grounds are in data; the first three
are playable until the island map (M11) and branch harbors (M16). Art is
original code-built geometry (the Quaternius pack is a shape reference only;
CC0, not shipped), one Compatibility swim shader, and 200 generated cards. The
fish journal pages every species and pays each ground set once with know-how,
reputation, a title and, for three sets, a lure. The "readable at a glance"
gate was checked in 1280×720 and 2560×1440 captures; the external player gate
stays in M18's two rounds.

M10 shipped on 2026-12-14. The Net Loft sells four rod/reel/line tiers (the
master rod is Gunnar's 10-species quest reward), the seven §8.2 lures with
wear, snag/snap loss and live/cut bait from the Bait Station, and the six boat
parts with travel, storm, sonar, ice-box/live-well, winch and lights effects.
The Logbook adds the angler tree (level 1–20, four branches, paid respec) and
the full journal rework; Market buyers pay the hand-caught premium, owner
skipper trips lift crew morale, and a trip report explains the landing. The
30-day gate is `verify_m10_balance`: hand $2,940 vs auto $901 (3.26×), with
auto still profitable; the one-year M2 smart run ends at $4,569 vs −$1,321 for
blind auction dumping. The contract-slot perk is an M13 hook.

M11 shipped on 2026-12-15. Skarra Isle now frames the cove with a code-built
low-poly island (west beach, east rock shelf/headland with the moved
lighthouse, town slope, MultiMesh pines/rocks/bushes and distant islets); the
water shader uses a baked 512×512 shore-distance mask (`tools/bake_shore_mask.gd`)
for shallow/deep tint and shoreline foam. Lyngvik has 10 MultiMesh houses, a
church, lane/lamps, dusk-lit windows and the 10 §4.5 restoration projects with
closed/open states (`SimTown`; full bonuses arrive in M13/M15). Plots A–H live
in `data/plots.json`: A–D hold the existing Office, Net Loft, Cold Store and
Smokehouse at their old spots; E–F open at Dock, G at Harbor, H at Port; the 7
new buildings (Bait Station, Crew Mess, Training Shed, Sales Counter, Boat Shed,
Aquarium, Cannery) spawn cut-away rooms from plot data via `sim.build_on_plot`
(one instance each; Bait Station keeps its M10 crafting effect). Tiers 1–4 cost
$3,000/$12,000/$35,000 and 5/7/10 construction days, require rep 1.5/2.5/3.5 and
Chapters 1/2/4 (chapter checks are forward-compatible with M13: an empty
`story.chapter` counts as met now); construction shows scaffolding/workers/dust,
then pop-in tier set pieces, a Harbor Upgraded modal and a camera reveal. The
Harbor Board (H; evolved from the Build panel) adds a drawn parchment cove map
with interactive plot pins, a 4-medallion tier ladder, live requirement checks,
construction progress, building shelf and town ribbon; a live Harbor card and
tier reveal modal (queued behind any open event modal) join the HUD, and a
Camera Views card gives the bookmarks a mouse path beside keys 1–3. Camera bounds
expand per tier; staff walk a per-tier NavigationRegion3D navmesh with
NavigationAgent3D avoidance around plots. A batching/shadow pass
(`HarborArt.merge_static`) and cheaper water shader took Tier 4 from ~730 draws
and 45–53 fps to 272 3D draws (387 with full HUD) at 470/443 fps on the RTX 3050
desktop (an Intel iGPU desktop run measured 105/~68 fps) at 1280×720 with vsync
off; the headless-Chrome Intel web bench measured 275 draws and 50.5 fps, in
line with the M8 fishing bench (48.2 fps) on the same harness (target Electron
run was 59.7 fps). Web builds default to Low effects (shadows/bloom off) with
High selectable. All 21 headless scripts pass: `verify_m11_sim` (472),
`verify_m11_hud` (324), `verify_m11_art`, `verify_m11_world` (346) and
`verify_m11_perf` (98), plus the OpenGL exit-leak check.

M14 shipped on 2026-12-21 on branch `feat/m14-weather-ecology-aquarium`. Weather (`game/data/weather.json`, `SimWeather`) simulates six deterministic states (`clear`, `cloudy`, `fog`, `rain`, `windy`, `storm`) with seasonal weights, ground bias, 1–3 day forecast accuracy (radio 1, lighthouse/Old Ebbe 2, clerk `forecaster` perk 3), species activity likes, wind drift, rocking, fishing day length, summer heatwave spoilage on basic cold stores, and hull/skipper-mitigated storm events explicitly reported in trip reports. Visuals add `WeatherVFX` (`GPUParticles3D` rain/spray within web budgets), `wind_sway.gdshader` on pier pennants, wind-bent smokehouse smoke, and `TimeOfDay` fog/sky/wave/lightning blending plus 7 new procedural `HudIcons` (`weather_*`, `aquarium`). Ecology (`SimEcology`) tracks per-ground, per-species stock with logistic regrowth, species-specific `r`, heavy crew vs light hand pressure, resting 30 days (`2×` regrowth), absent species below 8%, and live `sea_health` fed into `SimStory.get_ending_meters()`. The Sea Chart adds header weather/forecast pills and a Dr. Haddad/Ch2-unlocked Stock overlay with chart health rings and per-species inspector bars. The Trophy Aquarium (`SimAquarium`, `AquariumPanel`) unlocks 3→12 tanks, live-well fish stocking/swapping, boredom decay, legendary Trophy Wall auto-mounting, manual/crew (Processor or Cook) upkeep, weather/season/restoration/care visitor revenue, live 3D swimming fish inside the diorama cutaway tank, and finance reporting in the Aquarium ledger, Cash tooltip, and Market panel. All 28 headless tests pass (`verify_m14_sim` 64 checks, `verify_m14_hud` 3,301 checks, `verify_m11_perf` 98 checks) alongside clean OpenGL screenshots.

M16 shipped on 2026-12-22 on branch `feat/m16-branch-harbors`. `SimHarbor` holds
one harbor's cold store, crew, boats and layout; `HarborSim.with_harbor()` points
the existing rules at it, so every harbor ticks each day and every panel works at
a branch. `SimBranches` (charters, manager rules, weekly reports), `SimFreight`
(routes, crates and crew on the ferry) and `SimBranchLayout` read
`data/branches.json`. `BranchDiorama` draws the live parts over `SaltbridgeSet`
or `KestrelSet`. The HUD adds a harbor chip, the Harbors & Freight panel (`B`),
`V` for the next harbor, and ports, ferry lanes and remote boats on the Sea
Chart. Gate: `verify_m16_sim` runs both branches unattended for a full season and
a week on two seeds, with every fish accounted for each day and none spoiled;
`verify_m16_world` covers the scenes and the HUD. All 33 headless scripts pass.

M17 shipped on 2026-12-22 on branch `feat/m17-animation-music`. `CharacterAnimator`
(`game/scripts/character_animator.gd`) drives every Kenney Mini Character through an
`AnimationTree` `AnimationNodeStateMachine` (Idle, Walk, Sprint, Carry, Work, Sit,
Celebrate, Sad, Drive, HoldRod) with 8–15 s idle variety, 3-tier distance LOD,
and `BoneAttachment3D` prop mounting. `game/tools/build_fishing_anims.gd` generates
`game/assets/animations/fishing_anims.tres` (`fish_hold_rod`, `fish_cast`, `fish_reel`,
`fish_net`, `fish_gaff`), auto-retargeted across all three owner looks and layered
with live fight-state procedural bone bending plus bone-attached net/gaff props in
`FishingView`. Landing a catch dispatches ashore staff to sprint to the berth,
attach grade-colored crates to `arm-right`, and haul them to the Cold Store; work
loops cover desk, smokehouse, net loft, and branch manager stations. The world
animation pass adds boat wakes, taut mooring ropes, slewing Tier 2/4 cranes with
hanging crates, a Tier 3+ quay cargo cart, dual lighthouse beam with additive flare,
wind-driven Net Loft net and quay laundry line (`wind_sway.gdshader` vertex-color
batched), perching and fish-stealing gulls, and hammering construction crews —
staying inside all 98 `verify_m11_perf` structural budgets. `HudMotion` adds coin
fly-to-counter arcs, crate grade flips, quest completion banner springs, crew
portrait and angler level-up star bursts, and real 3D `FishMeshBuilder` fish card
turntables in both `FishingHUD` and `FishJournalPanel`, all honoring `Settings`'s
`ui/reduce_motion` toggle. The `Music` autoload (`game/autoload/music.gd`) uses
`AudioStreamInteractive` with dual-player crossfade fallback across all 9 states
and 5 stingers (with `menu` and `harbor_day` eager and the rest lazy-loaded for web)
over a 5-bus layout (`Master`, `Music`, `Ambience`, `SFX`, `UI`). Nine CC-BY 4.0
Nordic folk/coastal tracks (5.07 MB total, 96 kbps looping OGG Vorbis, under the
8 MB budget) and Kenney CC0 stingers/SFX are logged in `game/assets/CREDITS.md`.
`HarborAmbience` mixes 6 looping coastal layers (`waves`, `gulls`, `rain`, `wind`,
`town_chatter`, `rope_creak`) by zoom, weather, wind, night, and view, while
`HarborAudio` plays sampled SFX on `SFX` and procedural UI ticks on `UI`. Verified
by `verify_m17_anim` (85 checks), `verify_m17_audio` (148 checks), OpenGL
screenshots at 1280×720 and 2560×1440, a day-cycle review video (`capture_m17.gd`),
and the full 35-script test suite + OpenGL exit-leak check.

M19 is the last milestone before release: new bugs and improvement ideas go
there, and the release tasks in M18 wait for it. The first seven
(#133–#136, #150–#152) were fixed on 2026-12-22 on branch
`fix/m19-prerelease-polish`. Pause freezes the company (clock, daylight, crew,
boats, villagers) and (until §0j) left the sea, flags, gulls and weather moving, so a paused
harbor still looks alive. Checked by `verify_m19_sim`, `verify_m19_ui` and
`capture_m19.gd`.

**M20 rules (playtest tune-up, #163–#177).** These replace older text where they differ:

- **Slots are always chosen.** New Harbor, Continue and manual Save open
  `SaveSlotPicker` (slots 1–3, plus Autosave when loading). Overwriting asks first.
- **Modals own the screen.** While `EventModal` is open the clock is frozen and a
  full-screen backdrop blocks clicks, camera and hotkeys. Modals queue
  (`hud.queue_modal`), so they never replace each other or a cutscene.
- **Quests.** The story runs one main objective at a time and tracks itself. Side
  quests (requests, contracts, collections) unlock by chapter and do nothing until
  accepted. Story and accepted side quests finish with the Quest Complete card;
  milestones only use the banner. One focused quest shows on the HUD, and `QuestJump`
  takes the player to the panel, buyer, person or place it needs.
- **Selling.** Sell All sends each crate to its best buyer as prices drop, and holds
  crates an active quest needs. When only held crates are left, the same bar delivers
  them.
- **Fights.** Reworked in §0e: one button, one gauge, HP and distance.
  `tools/fight_bench.gd` measures landing rates by gear tier.
- **Year 1 rare fish.** `visitor_grounds` lets uncommon and rare species visit Harbor
  Shallows and the Outer Shelf at low odds; rod, reel, line and lure add `rare_luck`.
- **Upgrades are visible.** Rod tiers (`RodModel`), hulls and boat parts
  (`BoatModel`), Cold Store and Net Loft level 2 (`UpgradeDressing`), and
  before/after stats in every shop panel.
- **World.** Skarra has painted ground, paths, stairs and flora (`skarra_ground.gd`,
  `skarra_works.gd`, `skarra_flora.gd`). Villagers grow from 3 to 6 as the town
  reopens (§0j: the nine named people walk about too). World labels go through `WorldLabels`, so two never overlap.

Checked on 2026-12-22 with the full test suite, the exit-leak test on OpenGL, and
screenshots at 1280×720 and 2560×1440. The heaviest view (tier 4, four fitted boats,
town zoom, night, HUD on) measures 394 draw calls; all 16 zoom, rotation and
day/night views stay under 400.

Total ≈ 35 weeks (~8 months at 8–10 h/week). If time runs short, cut in this
order: branch harbors → aquarium → fleet beyond 2 boats → legendaries beyond 3.

**M18, the release build (#107, #109, 2026-12-31).** Version `1.0.0-rc.1`. The main menu and the
ending have a Credits page (`CreditsPage`, `data/credits.json`): a harbor noticeboard with a pinned
note for each maker, and the font and engine licenses one step deeper. Also, `tools/check-licenses.mjs`
checks in CI that every shipped file is credited. The release workflow exports Windows with icon
and version, then starts it on a fresh Windows machine (`tools/windows_smoke.ps1`). The Steam part
(store page, capsule art, screenshots, trailer) waits in its own issue.

---

## 19. Validation

- Observe 5–10 players, 45–60 min, without helping. Track: time to first catch,
  first sale, first crew trip; whether they fish by hand after the Prologue;
  whether they use lures and drag; whether they notice the spoil clock without
  text; whether they read and act on a townsfolk request; whether they can
  name the antagonist and the goal of the story at the end of Year 1.
- **Gates:** nobody fishes after the Prologue → hand rewards too weak or the
  fight isn't fun. Everyone always skippers → auto too weak. Everyone dumps at
  the auction → the spoil/sell choice isn't working. Players don't know what to
  do next → quest tracker or chapter goals unclear. Stock never drops below
  80% in a 5-year run → ecology too soft to matter.

## 20. Market and positioning

- The Executive (Aniki Games, Feb 2025, $14.99): praised for layered
  management; criticized for repetition, menus over visuals, one project at a
  time, opaque balance, harsh star decay, **abrupt ending**. v4's story and
  endings answer the last point directly.
- Fishing management is crowded (*Fishing Company Tycoon: Harbor to Market*,
  *AquaCo*, *Fishing Tycoon Simulator*). Ours: **diorama-first + 3D hand
  fishing you upgrade + spoil clock + a town and a story with endings + fish
  ecology that matters**.
- $10–15 premium; free web demo (Year 1); trailer beats: cast → fight → crate
  turns yellow → harbor tier reveal → lighthouse lights up.

## 21. Risks

| Risk | Mitigation |
| --- | --- |
| Scope tripled from v3 | Milestone gates; cut list in §18; each system data-driven so content is cheap once the system works |
| 3D fishing too heavy for web | M8 gate with a web export; fall back to a desktop-only full game and a web demo with fewer fish in view |
| Story content workload | 5 chapters × 3–5 quests; reuse diorama for cutscenes; dialogue in JSON |
| Sim module split breaks things | Facade keeps public API; all v3 tests must pass before new features |
| Asset licenses | CC0 / CC-BY only; one row per asset in CREDITS.md; check license at download time |
| Music quality / originality | Free tracks are placeholders; originals before Steam |
| Balance across 5 years | Headless auto-play to each ending; formulas shown in reports |
| Looking like a clone | Own story, island, cast, palette and UI; never copy the reference's UI art or text |
| Solo burnout | 2–4 week milestones, playtest each, stop rules |

## 22. Open questions (decide later)

- Town names, NPC names and look: placeholders above; confirm before M13.
- Commission or self-compose the original soundtrack (decide at M17).

---

## Sources

- Reference reviews: [Finger Guns](https://fingerguns.net/reviews/2025/02/16/the-executive-movie-industry-tycoon-review-pc-blah-blah-land/),
  [Bonus Action](https://bonus-action.com/review/the-executive-review-a-promising-sim-with-plot-holes/),
  [KeenGamer](https://www.keengamer.com/articles/reviews/pc-reviews/the-executive-movie-industry-tycoon-review-movie-moguls-making-moolah-pc/),
  [Steam page](https://store.steampowered.com/app/2315430),
  [Vaporlens review summary](https://vaporlens.app/app/2315430/the_executive_movie_industry_tycoon),
  [Metacritic](https://www.metacritic.com/game/the-executive-a-movie-industry-tycoon/),
  [Gamer Social Club](https://gamersocialclub.ca/2025/02/08/the-executive-movie-industry-tycoon-review)
- Competitors: [Fishing Company Tycoon coverage](https://www.playnews.gg/en/news/fishing-company-tycoon-shows-its-fishing-to-market-gameplay),
  [Steam app 5452400](https://store.steampowered.com/app/5452400),
  [Fishing Tycoon Simulator](https://store.steampowered.com/app/3570170)
- Design clarity: [Clarity in Game Dev Tycoon](https://dshen6.github.io/posts/clarity-in-game-dev-tycoon)
- Fish models: [Quaternius — Lowpoly Animated Fish (CC0)](https://quaternius.itch.io/lowpoly-animated-fish),
  [OpenGameArt mirror](https://opengameart.org/content/animated-fish)
- Adaptive music: [Godot docs — AudioStreamInteractive](https://docs.godotengine.org/en/4.3/classes/class_audiostreaminteractive.html)
- Music sources (verify per track): [OpenGameArt](https://opengameart.org),
  [FreePD](https://freepd.com), [Kenney assets](https://kenney.nl/assets),
  [incompetech](https://incompetech.com), [Pixabay Music](https://pixabay.com/music/)
- Exit leaks: [Godot forum — RID allocations leaked at exit](https://forum.godotengine.org/t/x-rid-allocations-of-type-type-were-leaked-at-exit/71252),
  [Godot forum — Pages in use at exit](https://forum.godotengine.org/t/pages-in-use-at-exit-when-closing/68827),
  [Godot forum — tracking a leaking instance](https://forum.godotengine.org/t/help-track-down-a-leaking-instance/85229)
- Tech: [Kenney: isometric sprites in Godot](https://www.kenney.nl/knowledge-base/learning/rendering-isometric-sprites-using-godot)

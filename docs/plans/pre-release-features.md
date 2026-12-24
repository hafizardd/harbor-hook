# Feature plans for #116, #114, #112, #111 and #110

Plans for the five parked ideas (PLAN.md §12.5), checked against the code on 2026-12-23.
#112, #111, #116 and #110 are built; the rest is not. Numbers are starting points for the balance pass.

## Order

| Step | Issue | Size | Why here |
| --- | --- | --- | --- |
| 1 | #112 Lobster and crab pots | L | New goods that cooking can use; changes the economy |
| 2 | #111 Cooking in Pella's café | L | Uses the pots' catch; changes the economy |
| 3 | #116 Seasonal decorations | M | Art only, no rules |
| 4 | #110 Photo mode | M | Best once the harbor has its final look |
| 5 | #114 English and Bahasa Indonesia | L | Last, when no more text is being added |

Then #104 (balance), #105 (playtests) and the release builds. Pots and cooking must come
**before** #104, or the balance work is done twice. All five ship before release (decided 2026-12-23).

One PR per issue (two for #114), built in a row as stacked PRs; the owner plays all five at
the end. After each: whole test suite, screenshots at 1280×720 and
2560×1440, and the matching missions from [the QA plan](../qa/test-plan.md).

---

## #112 Lobster and crab pots

**Player story:** I drop baited pots at a ground, get on with my days, and haul them up
later. Kestrel Rock is where the lobsters are.

**Already there:** the lobster has data, a mesh and a card, but `catchable` is `false`; its
Logbook text already waits for pots. There is no crab. Bait exists in `tackle.gd`.

**Rules**

- Buy pots at the Net Loft (about $40, up to 6 per harbor). Opens with an unlock task.
- Setting a string of 1 to 3 pots costs one bait each and needs a ground this harbor has
  open. Lobster only at Kestrel Rock, crab at Harbor Shallows and Outer Shelf.
- Ready after 3 days, best on days 3 to 5. From day 6 the catch drops; after day 10 the
  bait is gone and the pot is empty. Pots are never lost for waiting.
- A storm at that ground can wreck a pot (15% a day). The forecast warns first.
- Hauling makes ordinary crates, so spoilage, market, quests and freight just work. It lowers
  ground stock like any other catch.

**Build**

1. `data/pots.json`; crab in `species.json`, with a "pot only" field so neither rods nor
   crew trips roll it. Every place that lists catchable fish must respect that field.
2. `sim/modules/pots.gd`: `set_pots`, `haul`, `tick_day`, save fields with defaults. It
   lives in `SimHarbor`, so branches get it too. Result crates go through `ingest_catch_result`.
3. UI: pots row on the ground card of the Sea Chart (set, days, haul), pots for sale in the Net Loft, toast when ready.
4. Art: pot stack on the quay, colored buoys, crab mesh and card.
5. Logbook pages for both, with their own ground checklist rule.

**Tests:** days 2, 3, 5, 6, 10 and 11; no bait, no free pot, locked ground; storm;
save with pots out; branch pots while home is on screen; lobster never on a rod.

**Risk:** adding a species can change "catch all species here" rewards in old saves. Keep
pot species out of that checklist.

**Done when:** a lobster can be caught, logged and sold, and an old save loads unchanged.

---

## #111 Cooking in Pella's café

**Player story:** I bring Pella good fish, choose a dish, and she sells it for more than the
raw crate, and likes me more.

**Already there:** the café is a buyer (grade B or better, or smoked) and a town project that
reopens in Chapter 1. Pella has hearts. The smoker is a working example of "crate in, wait,
better goods out". "Cook" is a crew role that already means crew meals, so call this
feature **Pella's kitchen** everywhere.

**Rules**

- Opens when the café has reopened. Cooked in the café, not in your harbor.
- 8 recipes to start in `data/recipes.json`: 1 or 2 ingredients, by species or kind, with a
  lowest grade. 3 are known at the start; hearts 1 to 5 each teach one.
- You cook it yourself in a 10 to 20 second mini-game: hold to raise the heat, let go to cool,
  keep the gauge in the green. Same one button as the fishing fight, and the same assists.
- Once you have cooked a recipe well, Pella can make it for you at the normal price. Cooking
  by hand still pays more.
- One pot on the stove (two from 3 hearts). After cooking, a dish takes 1 day to sell.
- Pays the ingredients' quoted value × 1.25 to 1.6, by recipe, grade and how well it was
  cooked. A poor dish still pays a little more than the raw fish; fish is never lost. The menu wants
  variety: the same dish again within 7 days pays 15% less each time.
- A new dish gives 0.1 hearts, once per recipe.
- One "dish of the week" pays 20% more. It is drawn with the sim's saved random state.

**Build**

1. `sim/modules/kitchen.gd`: `quote_dish`, `start_dish`, `tick_day`, save fields. Home
   harbor only. Money goes through `sim.book("dishes", …)` so weekly reports add up.
2. Payment uses the café's own price quote, so all bonuses apply once and never twice.
3. UI: a Kitchen tab in the Town panel: recipe cards with fish pictures, a crate picker,
   days left, price shown before confirming. Reserved quest crates are marked.
4. The heat gauge reuses the fight gauge's drawing and rules where it can (`fishing_hud.gd`).
5. A short scene with Pella for the first dish; two requests that ask for a dish.
6. Art: steam from the café chimney and a dish on the terrace table while cooking.

**Tests:** perfect, poor and abandoned cooking; the gauge with every assist; Pella only cooks
learned recipes; closing the game mid-cook; wrong grade; crate sold or spoiled after picking; no crate; closed café; save with
a dish on the stove; dish of the week same after loading; no recipe that beats every other
way to sell by over 60%.

**Risk:** it could replace smoking and the market. One stove and the repeat penalty limit
it. Check in #104 that it stays under 20% of income.

**Done when:** all 8 dishes can be cooked and sold, and quotes match what is paid.

---

## #116 Seasonal harbor decorations

**Player story:** the harbor looks different when the season changes.

**Already there:** 30-day seasons, the festival on Autumn day 15, wind-moved bunting and
lanterns in `town_set.gd`, and `time_of_day` lights. Nothing in the scenery reads the season.

| Season | Look |
| --- | --- |
| Spring | Pennants and flower boxes, birch buds in fresh green |
| Summer | Striped parasols, drying nets, sunflowers |
| Autumn | Orange trees, pumpkins, corn sheaves; extra lanterns and bunting on days 10 to 16 |
| Winter | String lights, wreaths, snow on roofs and piles, frosted ground |

**Build**

1. `scripts/season_dressing.gd` holds one merged group per season and shows only one. It
   changes at the new day and after loading, and builds a group the first time it is needed.
2. Tree, ground and roof tint through material parameters, not new meshes.
3. Works on Skarra first, then a small set for both branches.
4. String lights are emissive and join the night lights; at most 2 real lights.
5. No switch in Settings. Low effects keeps the decorations but drops falling snow and leaves.

**Tests:** each season at day 1 and day 30; year change; load in each season; day 9, 10, 16
and 17 of autumn; return from a branch; exit-leak check.

**Budget:** at most 15 more draw calls, total at or under 400. Tier 4 with HUD was last
measured at 387, so **measure first**, and merge something if there is no room.

**Done when:** four clearly different screenshots at Tier 1 and Tier 4, inside the budget.

---

## #110 Photo mode

**Player story:** I stop the world, find a nice angle and save a picture.

**Already there:** `DioramaCamera` with pan, rotate and three zoom steps, a pause that freezes the
world, and key `K` is free.

**Rules**

- `K` or the harbor menu opens it in the harbor (and branches). Also from the catch card,
  with the fish held up. Not during dialogue, events or a fight.
- The world stops and all HUD hides. A thin bar at the top holds the controls (the frames keep
  their words at the bottom); `Tab` hides that too.
- Camera: pan, orbit, free zoom and tilt, inside the same bounds so the edge of the world
  never shows.
- Options: time of day, 6 filters, vignette, frame (none, postcard, square), logo on or off.
  Time of day is for the picture only and returns to the real hour.
- Save PNG with `Enter`: Pictures/Harbor Hook on Windows, a download in the browser.

**Build**

1. `scripts/photo_mode.gd` owns state: remembers camera, clock and HUD, and restores all of it on
   every way out, including quitting.
2. Filters: one full-screen shader for the Compatibility renderer, off outside photo mode.
3. Capture after a frame drawn without the bar. A disk error shows a toast.
4. Same bar and buttons as the HUD theme; every control works with mouse and keyboard.

**Tests:** hour, date, speed and camera are the same after leaving; opening while paused
stays paused; two photos in one second get two names; folder missing or read-only;
autosave is not triggered; 1024×768 to 2560×1440.

**Risk:** no depth-of-field: it is not available in the Compatibility renderer.

**Done when:** a picture from the harbor and one of a catch, on Windows and in the browser.

---

## #114 English and Bahasa Indonesia

**Player story:** I choose Bahasa Indonesia in Settings and the whole game follows.

**Already there:** nothing is prepared: no `tr()` call in the game code. About 3,100 texts
(16,600 words) in data files and code. Nunito already covers
Indonesian, which only uses basic Latin letters.

**PR 1: make text translatable (no visible change), as built**

1. The English text is the key, for code and data alike. English needs no file, and a
   missing translation shows the English line. (The first plan had keys such as
   `species.cod.name`; that would have added 3,100 names to keep in step.)
2. Plain texts on labels, buttons and tooltips are translated by Godot itself and follow a
   language switch. `Loc` (`game/scripts/loc.gd`) does the rest: `Loc.f("Sold %d %s", [n, fish])`
   for sentences with values, `Loc.t()` for text that is drawn or measured, `Loc.join()` for lists.
   A translation may move values (`%2$s`) or leave them out, such as the plural s.
3. `tools/i18n-collect.mjs` collects the texts into `game/locale/harbor.pot` (about 3,100).
   CI fails when one is missing, or when a translation has other values than the English line.
4. Saves keep ids and English names, and names are translated on screen. Sentences that
   were written into a save (a request's description, notes) stay in the language of that day.
5. Numbers stay as they are: `$1,200` and `2.5 kg` in both languages.
6. `verify_m27_language` plays the game in a made-up language, 40% longer and with other letters.
   It fails on any English word left on screen.

**PR 2: Indonesian, as built**

1. Glossary first: fish, gear, grades, tone. Names of people and places stay. Use *kamu*.
   Warm and casual, no slang. The owner approves the glossary before the rest is translated.
   Approved on 2026-12-24: [the glossary](../locale/glossary-id.md).
2. All texts are in `game/locale/id.po`. Open: the owner plays a chapter in Indonesian and checks it.
3. Language choice in Settings and on the main menu, applied at once. Until the player chooses,
   the game follows the computer when that is Indonesian, else English (`ui/language` in Settings).
4. Words painted on 3D signs are a `SignLabel`: they follow the language and shrink to fit the board.
5. One English word with two meanings needs two English texts ("Stock" the button is now "Fill").

**Tests:** both files have the same keys and placeholders; every panel opens in both
languages without cut-off text; a save made in one language loads in the other; switching
in mid-dialogue; missing text falls back to English.

**Risk:** the biggest job here, and it touches every UI file. Freeze new text first.

**Done when:** a full first day and one chapter play in Indonesian with no English left.

---

## Decisions

- **2026-12-23: all five ship before release**, in the order above. #104 and #105 wait for them.
- **2026-12-23, interview:**
  - Pots are set and hauled from the Sea Chart, without a boat.
  - Cooking is a heat-gauge mini-game; Pella repeats recipes you have mastered.
  - Boats and crew stay the main income. Pots and cooking earn about 10 to 20% each.
  - An event choice may put you in debt, but its card must warn first (built with the pots).
  - Seasons change the land clearly (trees, ground, roofs, snow), not only the props.
  - Photo mode gets all four extras: filters, time of day, postcard frame and logo, catch photo.
  - The web demo has both languages. Indonesian uses *kamu*, warm and casual.
  - No release date. Playtests (#105) run through a public web demo on itch.io.

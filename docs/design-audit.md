# Design audit: text, spacing, borders and corners (#310)

Every number for space, borders and corners in the UI scripts and
`harbor_theme.tres`, counted on 2026-12-30 with `node tools/check-ui-scale.mjs --count`.

| What | Different values before | Off the scale | Values now |
| --- | --- | --- | --- |
| Space (gaps, padding, margins) | 23 | 543 | 8: 0, 2, 4, 6, 8, 12, 16, 24 |
| Border | 5 | 4 | 4: 0, 1, 2, 3 |
| Corner | 17 | 114 | 7: 0, 2, 4, 6, 8, 12, 99 |
| Text size | 24 | 445 | 7: 12, 14, 16, 20, 24, 28, 56 |

Two numbers stay off the scale on purpose and say why on their line: the red
margin line of the Quest Journal, and Gunnar's note, which keeps clear of the dock.

## What changed

- One scale, checked in CI, so a new panel cannot bring numbers of its own.
- Every button has the same face: 6 px above the words and 8 below, swapped when
  pressed, so the words sink with the button. Four panels had a copy of the code
  for small buttons; it is now `HarborKit.compact_button()`.
- "Income/d", "fish/d" and "Std hull" are written out.

Before on the left, after on the right:

![Crew and Town](mockups/design-audit/panels.jpg)
![Popups](mockups/design-audit/popups.jpg)

## Approved and built

The user approved these three on 2026-12-30. The pictures show the harbor before
on the left and after on the right.

1. **Text sizes.** Six sizes, and 56 for the game's name. Nothing is under 12 px,
   where 157 texts were before. Plan Trip is 76 px wider, so its table and crew
   have room. Net Loft and Boat Shed gave up a few pixels of picture so they still
   fit without scrolling at 1280x720.
   ![Plan Trip](mockups/design-audit/built-text.jpg)
2. **Popup titles and main buttons.** Popups, menus, notes and the result cards
   use Alfa Slab One and `#C24412` like the panels. There is one orange in the
   interface now. The game's name on the title screen stays as it was: it is the logo.
3. **Trophy Aquarium and Harbors & Freight** have the wooden frame, title and tabs
   of the other panels.
   ![Panels](mockups/design-audit/built-frames.jpg)

No icon changed.

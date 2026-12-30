# Design audit: spacing, borders and corners (#310)

Every number for space, borders and corners in the UI scripts and
`harbor_theme.tres`, counted on 2026-12-30 with `node tools/check-ui-scale.mjs --count`.

| What | Different values before | Off the scale | Values now |
| --- | --- | --- | --- |
| Space (gaps, padding, margins) | 23 | 543 | 8: 0, 2, 4, 6, 8, 12, 16, 24 |
| Border | 5 | 4 | 4: 0, 1, 2, 3 |
| Corner | 17 | 114 | 7: 0, 2, 4, 6, 8, 12, 99 |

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

## Waiting for approval

These change how the game looks, so they are proposals and are not built:

1. **Text sizes.** The code uses 15 sizes, from 10 to 56 px, and 76 of the sizes
   written in it are under 12 px. Proposed: 12, 14, 16, 20, 24 and 28 (56 for the
   game's title). The smallest text gets bigger; Plan Trip then needs a little more room.
   ![Text sizes](mockups/design-audit/proposal-1-text-sizes.jpg)
2. **Popup titles and main buttons.** Panels use Alfa Slab One and `#C24412`;
   popups, menus and notes use Nunito and a brighter orange. Proposed: the
   lettering and the orange of the panels everywhere.
   ![Popups](mockups/design-audit/proposal-2-popups.jpg)
3. **Trophy Aquarium and Harbors & Freight** are the last two panels without a
   harbor object around them. Proposed: the wooden frame, title and tabs of the others.
   ![Panels](mockups/design-audit/proposal-3-panels.jpg)

No icon needs to change.

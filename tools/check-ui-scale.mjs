#!/usr/bin/env node
// One scale for spacing, borders and corners in the UI (#310). Reads the
// literals in the UI scripts and the theme and fails on one that is not on it.
//   node tools/check-ui-scale.mjs          list what is off the scale, exit 1
//   node tools/check-ui-scale.mjs --fix    move it to the nearest step
//   node tools/check-ui-scale.mjs --count  how often each value is used
// Numbers drawn by hand (`draw_*`) are pictures, not layout, and are left out.
import { readFileSync, readdirSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'

export const SCALE = {
  space: [0, 2, 4, 6, 8, 12, 16, 24],
  border: [0, 1, 2, 3],
  radius: [0, 2, 4, 6, 8, 12, 99], // 99 is a pill or a circle
}
const MARK = '# off-scale:' // on the line, with the reason

// Helpers that take layout numbers: argument index -> what it is.
const HELPERS = {
  surface_style: { 1: 'space', 2: 'space' },
  make_pinned_paper: { 1: 'space', 2: 'space' },
  selected_frame_style: { 1: 'radius' },
  make_hit_button: { 0: 'radius' },
  compact_button: { 1: 'space', 2: 'space', 3: 'space' },
  _slim_chrome_style: { 0: 'space', 1: 'space' },
  _tighten_button_style: { 2: 'space', 3: 'space' },
  _cached_flat_style: { 2: 'radius', 3: 'space', 4: 'space', 5: 'space' },
  _flat: { 1: 'radius', 2: 'space', 3: 'space' },
  _paper_block: { 0: 'space', 1: 'space' },
  _empty_pad_style: { 0: 'space', 1: 'space' },
  _make_id_card: { 4: 'space', 5: 'space' },
  _make_box: { 2: 'radius', 3: 'space', 4: 'space', 5: 'border', 6: 'border' },
  _make_pill: { 2: 'radius', 3: 'space', 4: 'space', 5: 'border', 6: 'border' },
  box_style: { 2: 'border', 3: 'radius' },
}
// Same name, other meaning elsewhere.
const ONLY_IN = { _paper: { file: 'net_loft_panel.gd', args: { 0: 'space', 1: 'space' } }, _row: { file: 'branch_panel.gd', args: { 1: 'space' } } }

const NUM = String.raw`(-?\d+(?:\.\d+)?)`
const DIRECT = [
  ['space', new RegExp(String.raw`("(?:[hv]_)?separation", *)${NUM}(?=\))`, 'g')],
  ['space', new RegExp(String.raw`("margin_(?:left|right|top|bottom)", *)${NUM}(?=\))`, 'g')],
  ['space', new RegExp(String.raw`(content_margin_(?:left|right|top|bottom) *= *)${NUM}(?=\s*(?:#|$))`, 'gm')],
  ['space', new RegExp(String.raw`(set_content_margin(?:_all)?\((?:SIDE_\w+, *)?)${NUM}(?=\))`, 'g')],
  ['space', new RegExp(String.raw`("(?:frame|body)_pad(?:_[xy])?"(?:,|:) *)${NUM}(?=[,)}])`, 'g')],
  ['space', new RegExp(String.raw`((?:pad_x|pad_y|p_pad): float = )${NUM}(?=[,)])`, 'g')],
  ['border', new RegExp(String.raw`(border_width_(?:left|right|top|bottom) *= *)${NUM}(?=\s*(?:#|$))`, 'gm')],
  ['border', new RegExp(String.raw`(set_border_width(?:_all)?\((?:SIDE_\w+, *)?)${NUM}(?=\))`, 'g')],
  ['radius', new RegExp(String.raw`(corner_radius_\w+ *= *)${NUM}(?=\s*(?:#|$))`, 'gm')],
  ['radius', new RegExp(String.raw`(set_corner_radius(?:_all)?\((?:CORNER_\w+, *)?)${NUM}(?=\))`, 'g')],
]

function files() {
  const out = ['game/scripts/harbor_hud.gd', 'game/scripts/main_menu.gd', 'game/scripts/fishing/fishing_hud.gd', 'game/ui/harbor_theme.tres']
  for (const dir of ['game/ui', 'game/ui/panels'])
    for (const f of readdirSync(dir)) if (f.endsWith('.gd') && f !== 'dev_overlay.gd') out.push(join(dir, f).replaceAll('\\', '/'))
  return out.sort()
}

export function nearest(kind, v, hint = '') {
  if (kind === 'radius') return v > 16 ? 99 : { 3: 4, 5: 6, 7: 8, 9: 8, 10: 8, 11: 12 }[v] ?? 12
  if (kind === 'border') return v > 3 ? 3 : v
  if (v === 10 && /left|right/.test(hint)) return 12
  const s = SCALE.space
  return s.reduce((best, x) => (Math.abs(x - v) < Math.abs(best - v) || (Math.abs(x - v) === Math.abs(best - v) && x % 4 === 0 && x > 0) ? x : best), 24)
}

const onScale = (kind, v) => SCALE[kind].includes(v) || (kind === 'space' && v < 0 && v >= -8) // a negative gap overlaps on purpose

// [start, end, text] of every top-level argument of the call opening at `open`.
function args(src, open) {
  const out = []
  let depth = 0
  let start = open + 1
  let quote = ''
  for (let i = open; i < src.length; i++) {
    const c = src[i]
    if (quote) {
      if (c === quote && src[i - 1] !== '\\') quote = ''
      continue
    }
    if (c === '"') quote = c
    else if ('([{'.includes(c)) depth++
    else if (')]}'.includes(c)) {
      if (--depth === 0) {
        out.push([start, i, src.slice(start, i)])
        return out
      }
    } else if (c === ',' && depth === 1) {
      out.push([start, i, src.slice(start, i)])
      start = i + 1
    }
  }
  return out
}

function literals(file, src) {
  const found = []
  for (const [kind, re] of DIRECT)
    for (const m of src.matchAll(re)) found.push({ kind, at: m.index + m[1].length, text: m[2], hint: m[1] })
  const helpers = { ...HELPERS }
  for (const [name, spec] of Object.entries(ONLY_IN)) if (file.endsWith(spec.file)) helpers[name] = spec.args
  for (const [name, spec] of Object.entries(helpers))
    for (const m of src.matchAll(new RegExp(String.raw`(?<![\w])${name}\(`, 'g'))) {
      if (/func\s+$/.test(src.slice(Math.max(0, m.index - 12), m.index))) continue
      const list = args(src, m.index + m[0].length - 1)
      for (const [i, kind] of Object.entries(spec)) {
        const a = list[i]
        if (a && /^\s*-?\d+(\.\d+)?\s*$/.test(a[2])) found.push({ kind, at: a[0] + a[2].search(/\S/), text: a[2].trim(), hint: name + i })
      }
    }
  return found.filter(({ at }) => {
    const end = src.indexOf('\n', at)
    return !src.slice(at, end < 0 ? undefined : end).includes(MARK)
  })
}

const fix = process.argv.includes('--fix')
const counts = { space: {}, border: {}, radius: {} }
let off = 0
for (const file of files()) {
  let src = readFileSync(file, 'utf8')
  const bad = []
  for (const lit of literals(file, src)) {
    const v = Number(lit.text)
    counts[lit.kind][v] = (counts[lit.kind][v] ?? 0) + 1
    if (!onScale(lit.kind, v)) bad.push(lit)
  }
  off += bad.length
  if (fix && bad.length) {
    bad.sort((a, b) => b.at - a.at)
    for (const { kind, at, text, hint } of bad)
      src = src.slice(0, at) + String(nearest(kind, Number(text), hint)) + (text.includes('.') ? '.0' : '') + src.slice(at + text.length)
    writeFileSync(file, src)
  } else for (const { kind, at, text } of bad) console.log(`${file}:${src.slice(0, at).split('\n').length}: ${kind} ${text} is not one of ${SCALE[kind].join(', ')}`)
}
if (process.argv.includes('--count')) for (const [k, c] of Object.entries(counts)) console.log(k, Object.entries(c).sort((a, b) => a[0] - b[0]).map(([v, n]) => `${v}:${n}`).join(' '))
console.log(fix ? `Moved ${off} values onto the scale.` : off ? `${off} values are off the scale.` : 'UI_SCALE_OK')
process.exit(off && !fix ? 1 : 0)

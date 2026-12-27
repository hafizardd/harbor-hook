## Before / after (required for world, shader or UI performance changes)

Run `node tools/perf-bench.mjs` on the base commit and on this branch with the same
resolution, preset and GPU (2 measured runs after 1 warmup), then paste the comparison:

| Benchmark | Preset | Before fps / 1% low | After fps / 1% low | Before p99 ms | After p99 ms | Draw calls before → after | Nodes before → after |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `m11` | high | | | | | | |
| `m11_night` | high | | | | | | |
| `fishing` | high | | | | | | |

## Checklist

- [ ] `tools/run_godot_tests.sh` passes with no script errors, warnings or leaks.
- [ ] `tools/perf-bench.mjs` passes the budgets (≤ 400 draw calls, ≤ 400 ms freeze, ≤ 5000 nodes).
- [ ] Visual changes checked in a real-renderer screenshot (or benchmark shader diff has none).
- [ ] `node tools/sync-agent-skills.mjs --check` and `node tools/i18n-collect.mjs --check` pass.
- [ ] `PLAN.md` (§15.3 measurements) and the dev skill are updated when perf behavior changes.
- [ ] Report what was run, what passed, and what was skipped or noisy.

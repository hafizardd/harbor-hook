#!/usr/bin/env bash
# Runs the headless suite in parallel shards. Each shard has its own profile, so
# tests never touch the player's saves or each other's files.
#   GODOT=/path/to/godot tools/qa_suite.sh <out_dir> [shards=3] [test-name ...]
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:?usage: qa_suite.sh <out_dir> [shards] [test ...]}"
N="${2:-3}"
shift; [ "$#" -gt 0 ] && shift
tests=("$@")
if [ "${#tests[@]}" -eq 0 ]; then
  for f in "$ROOT"/game/tests/verify_*.gd; do tests+=("$(basename "$f" .gd)"); done
fi
pids=()
for ((i = 0; i < N; i++)); do
  shard=()
  for ((j = i; j < ${#tests[@]}; j += N)); do shard+=("${tests[$j]}"); done
  [ "${#shard[@]}" -eq 0 ] && continue
  mkdir -p "$OUT/profile_$i" "$OUT/logs"
  profile="$OUT/profile_$i"
  command -v cygpath >/dev/null && profile="$(cygpath -w "$profile")"
  APPDATA="$profile" XDG_DATA_HOME="$profile" LOG_DIR="$OUT/logs" \
    nice -n 15 "$ROOT/tools/run_godot_tests.sh" "${shard[@]}" >"$OUT/shard_$i.txt" 2>&1 &
  pids+=($!)
done
code=0
for p in "${pids[@]}"; do wait "$p" || code=1; done
cat "$OUT"/shard_*.txt
exit $code

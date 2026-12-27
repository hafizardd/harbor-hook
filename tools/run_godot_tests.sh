#!/usr/bin/env bash
# Runs every headless Godot verification script in game/tests/ and fails when
#  - a script exits non-zero or times out,
#  - a script error is printed, or
#  - Godot reports a leak at exit (bug #10): "leaked at exit",
#    "Pages in use exist at exit", "were never freed", "ObjectDB instances
#    were leaked".
#
# Usage: tools/run_godot_tests.sh [test-name ...]
#   GODOT=/path/to/godot   Godot 4.8 binary (default: godot on PATH)
#   GODOT_ARGS=...         extra args, e.g. "--rendering-driver opengl3" for a
#                          local run with a real renderer (drop --headless)
#   TEST_TIMEOUT=300       seconds per script
set -u

GODOT="${GODOT:-godot}"
GODOT_ARGS="${GODOT_ARGS:---headless}"
TEST_TIMEOUT="${TEST_TIMEOUT:-300}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LOG_DIR="${LOG_DIR:-$ROOT/game/.godot/test-logs}"
LEAK_PATTERN='leaked at exit|Pages in use exist at exit|were never freed|ObjectDB instances were leaked'
ERROR_PATTERN='SCRIPT ERROR|Parse Error|Compile Error'

mkdir -p "$LOG_DIR"
cd "$ROOT/game" || exit 2

# Auto-refresh stale or missing Godot import cache (#262) so pulling updated
# .import files never causes silent missing GLB models or cascading null errors.
IMPORT_STAMP=".godot/.import_stamp"
check_stale_imports() {
  if [ ! -d ".godot/imported" ] || [ ! -f ".godot/global_script_class_cache.cfg" ]; then
    echo "missing .godot/imported or class cache"
    return 0
  fi
  local imp line dest
  while IFS= read -r imp; do
    line=$(grep -m1 '^dest_files=\[' "$imp" 2>/dev/null || true)
    [ -z "$line" ] && continue
    # Extract first quoted res:// path from dest_files=["res://..."]
    dest="${line#*\"res://}"
    dest="${dest%%\"*}"
    [ -z "$dest" ] && continue
    if [ ! -f "$dest" ]; then
      echo "$imp -> missing $dest"
      return 0
    fi
    if [ ! -f "$IMPORT_STAMP" ] || [ "$imp" -nt "$IMPORT_STAMP" ]; then
      if [ "$imp" -nt "$dest" ]; then
        echo "$imp updated since last import"
        return 0
      fi
    fi
  done < <(find . -name '*.import' -not -path './.godot/*')
  return 1
}

if [ "${SKIP_IMPORT_CHECK:-0}" != "1" ]; then
  stale_reason=$(check_stale_imports || true)
  if [ -n "$stale_reason" ]; then
    echo "=== refreshing stale import cache ($stale_reason)"
    import_log="$LOG_DIR/_import.log"
    timeout "$TEST_TIMEOUT" "$GODOT" --headless --import --path . >"$import_log" 2>&1
    import_code=$?
    if [ "$import_code" -ne 0 ]; then
      echo "FAIL: Godot import refresh failed with exit code $import_code (log: $import_log)"
      tail -20 "$import_log" || true
      exit 1
    fi
    touch "$IMPORT_STAMP"
  fi
fi

if [ "$#" -gt 0 ]; then
  tests=("$@")
else
  tests=()
  for f in tests/verify_*.gd; do tests+=("$(basename "$f" .gd)"); done
fi

failed=()
for name in "${tests[@]}"; do
  name="${name%.gd}"
  log="$LOG_DIR/$name.log"
  echo "=== $name"
  # shellcheck disable=SC2086
  timeout "$TEST_TIMEOUT" "$GODOT" $GODOT_ARGS --path . -s "res://tests/$name.gd" >"$log" 2>&1
  code=$?
  grep -E "_OK|_FAILED|COMPARISON" "$log" || true
  problems=""
  [ "$code" -eq 124 ] && problems="timed out after ${TEST_TIMEOUT}s"
  [ "$code" -ne 0 ] && [ "$code" -ne 124 ] && problems="exit code $code"
  if grep -qE "$ERROR_PATTERN" "$log"; then
    problems="${problems:+$problems; }script errors"
    grep -E "$ERROR_PATTERN" "$log" | head -5
  fi
  if grep -qE "$LEAK_PATTERN" "$log"; then
    problems="${problems:+$problems; }leaks at exit"
    grep -E "$LEAK_PATTERN|Leaked instance" "$log" | head -10
  fi
  if [ -n "$problems" ]; then
    echo "FAIL $name: $problems (log: $log)"
    failed+=("$name")
  fi
done

echo
if [ "${#failed[@]}" -gt 0 ]; then
  echo "FAILED: ${failed[*]}"
  exit 1
fi
echo "All ${#tests[@]} Godot test scripts passed with a clean exit."

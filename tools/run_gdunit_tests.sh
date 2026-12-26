#!/usr/bin/env bash
# Trial runner for GdUnit4 suites in game/tests/gdunit/ (#233).
# Checks exit code, script/parse errors, and Godot exit-leak messages just like
# tools/run_godot_tests.sh.
#
# Usage: tools/run_gdunit_tests.sh [res://tests/gdunit/...]
set -u

GODOT="${GODOT:-godot}"
GODOT_ARGS="${GODOT_ARGS:---headless}"
TEST_TIMEOUT="${TEST_TIMEOUT:-300}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LOG_DIR="${LOG_DIR:-$ROOT/game/.godot/test-logs}"
TARGET="${1:-res://tests/gdunit}"
LEAK_PATTERN='leaked at exit|Pages in use exist at exit|were never freed|ObjectDB instances were leaked'
ERROR_PATTERN='SCRIPT ERROR|Parse Error|Compile Error'

mkdir -p "$LOG_DIR"
cd "$ROOT/game" || exit 2

log="$LOG_DIR/gdunit.log"
echo "=== gdunit ($TARGET)"
# shellcheck disable=SC2086
timeout "$TEST_TIMEOUT" "$GODOT" $GODOT_ARGS --path . \
  -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd \
  -a "$TARGET" \
  -rd res://.godot/gdunit-reports \
  -c >"$log" 2>&1
code=$?

cat "$log"

problems=""
[ "$code" -eq 124 ] && problems="timed out after ${TEST_TIMEOUT}s"
[ "$code" -ne 0 ] && [ "$code" -ne 124 ] && problems="exit code $code"
if grep -qE "$ERROR_PATTERN" "$log"; then
  problems="${problems:+$problems; }script errors"
fi
if grep -qE "$LEAK_PATTERN" "$log"; then
  problems="${problems:+$problems; }leaks at exit"
fi

if [ -n "$problems" ]; then
  echo "FAIL gdunit ($TARGET): $problems (log: $log)"
  exit 1
fi

echo "GdUnit4 suite ($TARGET) passed with a clean exit."

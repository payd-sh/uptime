#!/usr/bin/env bash
# Runs the "Read /health" step of .github/workflows/health.yml, exactly as it is written
# there, against made-up answers. Needs bash and jq: bash test/health.test.sh
set -uo pipefail
cd "$(dirname "$0")/.."

if ! command -v jq > /dev/null; then
  echo "this test needs jq"
  exit 1
fi

# The step's script: every line after "run: |", without its YAML indent.
step=$(tr -d '\r' < .github/workflows/health.yml |
  awk '/^        run: \|$/ { found = 1; next } found { sub(/^          /, ""); print }')
if ! grep -q '/health"' <<< "$step"; then
  echo "could not find the step's script in health.yml"
  exit 1
fi

# Stands in for curl, so nothing here reads a real host.
curl() { printf '%s' "$BODY"; }
export -f curl

failed=0

# expect <name> <the chain's extra field, or nothing> <exit code> [text the error line must hold]
expect() {
  local out code problem=""
  out=$(HOST=payd.test \
    BODY='{"ok":true,"chain":{"watching":true,"sweptSecondsAgo":12,"stale":false'"$2"'},"rates":{"paused":[]}}' \
    bash -e <(printf '%s\n' "$step") 2>&1)
  code=$?
  [ "$code" -eq "$3" ] || problem="exit code $code, not $3"
  if [ -n "${4:-}" ]; then
    grep '^::error ' <<< "$out" | grep -qF -- "$4" || problem="$problem; no error line holds: $4"
  elif grep -q '^::error ' <<< "$out"; then
    problem="$problem; an error line where none belongs"
  fi
  if [ -n "$problem" ]; then
    echo "FAIL  $1: ${problem#; }"
    sed 's/^/      /' <<< "$out"
    failed=1
  else
    echo "ok    $1"
  fi
}

expect "chain.unreachable is absent" '' 0
expect "chain.unreachable is empty" ',"unreachable":[]' 0
expect "chain.unreachable lists one chain" ',"unreachable":["BTC"]' 1 '["BTC"]'
expect "chain.unreachable lists two chains" ',"unreachable":["BTC","LTC"]' 1 '["BTC","LTC"]'

exit $failed

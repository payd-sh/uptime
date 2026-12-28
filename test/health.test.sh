#!/usr/bin/env bash
# Runs the "Read /health" step of .github/workflows/health.yml, exactly as it is written
# there, against made-up answers. Needs bash and jq: bash test/health.test.sh
. "$(dirname "$0")/lib.sh"

step=$(step health.yml "Read /health") || exit 1

# Stand in for curl and sleep, so nothing here reads a real host or waits. The step's second
# reading gets $AGAIN. The answer "down" is a host that does not answer.
curl() {
  local answer=$BODY
  if [ -e "$RUNNER_TEMP/read" ]; then
    answer=$AGAIN
  fi
  : > "$RUNNER_TEMP/read"
  [ "$answer" != down ] || return 22
  printf '%s' "$answer"
}
sleep() { echo "$1" >> "$RUNNER_TEMP/slept"; }
export -f curl sleep

# answers <name> <first answer> <second answer> <exit code> [text the error line must hold]
answers() {
  local out code problem="" slept
  rm -f "$work"/*
  out=$(HOST=payd.test BODY=$2 AGAIN=$3 RUNNER_TEMP=$work bash -e <(printf '%s\n' "$step") 2>&1)
  code=$?
  [ "$code" -eq "$4" ] || problem="exit code $code, not $4"
  if [ -n "${5:-}" ]; then
    grep '^::error ' <<< "$out" | grep -qF -- "$5" || problem="$problem; no error line holds: $5"
    grep '^- ' "$work/problems" 2> /dev/null | grep -qF -- "$5" || problem="$problem; nothing written for the issue holds: $5"
    [ "$(grep -c '^::error ' <<< "$out")" -eq 1 ] || problem="$problem; more than one error line"
  else
    ! grep -q '^::error ' <<< "$out" || problem="$problem; an error line where none belongs"
    [ ! -e "$work/problems" ] || problem="$problem; problems written where there are none"
  fi
  # A good first reading ends the step. A bad one is read again once, 4 minutes later.
  slept=$(cat "$work/slept" 2> /dev/null)
  if [ "$2" = "$GOOD" ]; then
    [ -z "$slept" ] || problem="$problem; waited after a good reading"
  elif [ "$4" -eq 1 ] || [ "$2" != "$3" ]; then
    [ "$slept" = 240 ] || problem="$problem; waited \"$slept\", not 240"
  fi
  verdict "$1" "$problem" "$out"
}

# expect <name> <the chain's extra field, or nothing> <exit code> [text the error line must hold]
expect() {
  local body='{"ok":true,"chain":{"watching":true,"sweptSecondsAgo":12,"stale":false'"$2"'},"rates":{"paused":[]}}'
  answers "$1" "$body" "$body" "$3" "${4:-}"
}

GOOD='{"ok":true,"chain":{"watching":true,"sweptSecondsAgo":12,"stale":false},"rates":{"paused":[]}}'
STARTING='{"ok":true,"chain":{"watching":true,"sweptSecondsAgo":null,"stale":true},"rates":{"paused":[]}}'

expect "chain.unreachable is absent" '' 0
expect "chain.unreachable is empty" ',"unreachable":[]' 0
expect "chain.unreachable lists one chain" ',"unreachable":["BTC"]' 1 '["BTC"]'
expect "chain.unreachable lists two chains" ',"unreachable":["BTC","LTC"]' 1 '["BTC","LTC"]'

answers "a good reading" "$GOOD" "$GOOD" 0
answers "payd has just started, then passes" "$STARTING" "$GOOD" 0
answers "the chain watch stays stale" "$STARTING" "$STARTING" 1 "the chain watch is stale"
answers "a host is down once" down "$GOOD" 0
answers "a host stays down" down down 1 "payd.test did not answer /health"
answers "a page that is not JSON" '<html>' '<html>' 1 "did not answer with a JSON object"
answers "JSON that is not an object" '"soon"' '"soon"' 1 "did not answer with a JSON object"
answers "ok is false" "${GOOD/true/false}" "${GOOD/true/false}" 1 "ok is not true"
answers "the chain watch is off" "${GOOD/'"watching":true'/'"watching":false'}" "${GOOD/'"watching":true'/'"watching":false'}" 1 \
  "the chain watch is off"
answers "no chain pass for 30 minutes" "${GOOD/12/1800}" "${GOOD/12/1800}" 1 "no chain pass for 30 minutes"
answers "a coin is paused" "${GOOD/'"paused":[]'/'"paused":["BTC"]'}" "${GOOD/'"paused":[]'/'"paused":["BTC"]'}" 1 \
  'a coin is paused: ["BTC"]'
answers "the second reading gives the reason" "$STARTING" down 1 "payd.test did not answer /health"

exit $failed

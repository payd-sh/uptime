#!/usr/bin/env bash
# Runs the steps that keep the health runs going, "Start the next run" in health.yml and
# "Start the runs if none is going" in restart.yml, against a made-up GitHub. Needs bash and
# jq: bash test/runs.test.sh
. "$(dirname "$0")/lib.sh"

next=$(step health.yml "Start the next run") || exit 1
restart=$(step restart.yml "Start the runs if none is going") || exit 1

# Stand in for gh and sleep. gh answers with $ANSWER, through the step's own --jq, and refuses
# to start a run $REFUSE times.
gh() {
  if [ "$1 $2" = "workflow run" ]; then
    echo "$*" >> "$RUNNER_TEMP/tried"
    [ "$(wc -l < "$RUNNER_TEMP/tried")" -gt "$REFUSE" ]
    return
  fi
  [ "$ANSWER" != broken ] || return 1
  # A run's own start time is no use: it can have waited behind another run since then.
  [ "$1" != api ] || [ "$2" = repos/o/r/actions/runs/1/jobs ] || return 1
  while [ "$1" != --jq ]; do shift; done
  jq -r "$2" <<< "$ANSWER"
}
sleep() { [ "$1" = 0 ] || echo "$1" >> "$RUNNER_TEMP/slept"; }
export -f gh sleep

# expect <name> <step> <GitHub's answer> <refusals> <exit code> <starts tried> <shortest wait> <longest wait> [text it prints]
expect() {
  local out code problem="" tried slept
  rm -f "$work"/*
  out=$(ANSWER=$3 REFUSE=$4 REPO=o/r REF=main RUN_ID=1 RUNNER_TEMP=$work bash -e <(printf '%s\n' "$2") 2>&1)
  code=$?
  [ "$code" -eq "$5" ] || problem="exit code $code, not $5"
  tried=$(grep -cxF 'workflow run health.yml -R o/r --ref main -f chain=true' "$work/tried" 2> /dev/null)
  [ "${tried:-0}" -eq "$6" ] || problem="$problem; ${tried:-0} starts tried, not $6"
  slept=$(awk '{ all += $1 } END { print all + 0 }' "$work/slept" 2> /dev/null || echo 0)
  { [ "$slept" -ge "$7" ] && [ "$slept" -le "$8" ]; } || problem="$problem; waited $slept seconds, not $7 to $8"
  if [ -n "${9:-}" ]; then
    grep -qF -- "$9" <<< "$out" || problem="$problem; did not print: $9"
  else
    ! grep -q '^::' <<< "$out" || problem="$problem; an annotation where none belongs"
  fi
  verdict "$1" "$problem" "$out"
}

# ago <seconds>: a run whose first job was made so long ago, and another a little later.
ago() { jq -nc --argjson s "$1" '{jobs: [$s - 3, $s | {created_at: (now - . | floor | todate)}]}'; }
# run <title> <status>: the list of health runs.
run() { jq -nc --arg t "$1" --arg s "$2" '[{displayTitle: "every 15 minutes", status: "completed"}, {displayTitle: $t, status: $s}]'; }

expect "the timer held the job" "$next" "$(ago 905)" 0 0 1 0 0
expect "the timer was a little short" "$next" "$(ago 880)" 0 0 1 10 20
expect "the environment has no timer" "$next" "$(ago 5)" 0 0 1 885 900 "::warning "
expect "the start time is unknown" "$next" broken 0 0 1 900 900 "::warning "
expect "GitHub refuses twice" "$next" "$(ago 905)" 2 0 3 40 40
expect "GitHub refuses every time" "$next" "$(ago 905)" 9 1 5 220 220 "::error "

for status in queued pending waiting in_progress requested; do
  expect "restart: a run is $status" "$restart" "$(run "every 15 minutes" $status)" 0 0 0 0 0 "The health runs are going."
done
expect "restart: all runs are over" "$restart" "$(run "every 15 minutes" completed)" 0 0 1 0 0 "::notice "
expect "restart: only a run by hand is going" "$restart" "$(run "by hand" in_progress)" 0 0 1 0 0 "::notice "
expect "restart: no run yet" "$restart" '[]' 0 0 1 0 0 "::notice "
expect "restart: GitHub does not answer" "$restart" broken 0 1 0 0 0

exit $failed

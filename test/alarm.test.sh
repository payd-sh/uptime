#!/usr/bin/env bash
# Runs the "Open or close the issue" step of .github/workflows/health.yml against made-up
# issues. Needs bash and jq: bash test/alarm.test.sh
. "$(dirname "$0")/lib.sh"

step=$(step health.yml "Open or close the issue") || exit 1

# Stands in for gh. It answers with $ISSUES, and writes down each change it is asked for and
# the text that came with it.
gh() {
  if [ "$1" = api ]; then
    echo "$2" >> "$RUNNER_TEMP/asked"
    printf '%s' "$ISSUES"
    return
  fi
  echo "$*" >> "$RUNNER_TEMP/did"
  while [ $# -gt 0 ]; do
    if [ "$1" = --body-file ]; then
      cat "$2" >> "$RUNNER_TEMP/said"
    fi
    shift
  done
}
export -f gh

# issue <title> <body>: an open issue, number 7.
issue() { jq -nc --arg title "$1" --arg body "$2" '[{number: 7, title: $title, body: $body}]'; }

# expect <name> <outcome> <problems, or nothing for no file> <open issues> <what gh was told, "|" between> [text it said]
expect() {
  local out code problem="" did
  rm -f "$work"/*
  [ -z "$3" ] || printf '%s\n' "$3" > "$work/problems"
  out=$(HOST=payd.test OUTCOME=$2 ISSUES=$4 REPO=o/r RUN=https://run.test/1 ALARM=someone RUNNER_TEMP=$work \
    bash -e <(printf '%s\n' "$step") 2>&1)
  code=$?
  [ "$code" -eq 0 ] || problem="exit code $code"
  did=$(sed -e "s#$work#TEMP#g" "$work/did" 2> /dev/null | paste -sd '|' -)
  [ "$did" = "$5" ] || problem="$problem; gh was told \"$did\", not \"$5\""
  if [ -n "${6:-}" ] && ! grep -qF -- "$6" "$work/said" 2> /dev/null; then
    problem="$problem; nothing said holds: $6"
  fi
  # Only issues that this workflow opened may count.
  grep -qF 'creator=github-actions%5Bbot%5D' "$work/asked" || problem="$problem; asked for anybody's issues"
  verdict "$1" "$problem" "$out"
}

title="payd.test fails its health check"
opened="issue create -R o/r --title $title --assignee someone --body-file TEMP/body"
stale="- the chain watch is stale"
seen=$'\n\nSeen in https://run.test/0\n'

expect "passes, nothing open" success "" '[]' ""
expect "passes, its issue is open" success "" "$(issue "$title" "$stale$seen")" \
  "issue close 7 -R o/r --comment payd.test passes again: https://run.test/1"
expect "passes, another host's issue is open" success "" "$(issue "other.test fails its health check" "$stale$seen")" ""
expect "fails, nothing open" failure "$stale" '[]' "$opened" "$stale"
expect "fails, and links the run" failure "$stale" '[]' "$opened" "Seen in https://run.test/1"
expect "fails, another host's issue is open" failure "$stale" "$(issue "other.test fails its health check" "$stale$seen")" "$opened"
expect "still fails, same reason" failure "$stale" "$(issue "$title" "$stale$seen")" ""
expect "still fails, same reason, line ends changed" failure "$stale" "$(issue "$title" "$stale"$'\r\n\r\n'"Seen in x")" ""
expect "still fails, another reason" failure "- payd.test did not answer /health" "$(issue "$title" "$stale$seen")" \
  "issue comment 7 -R o/r --body-file TEMP/body|issue edit 7 -R o/r --body-file TEMP/body" "did not answer"
expect "still fails, one reason more" failure "$stale"$'\n- ok is not true' "$(issue "$title" "$stale$seen")" \
  "issue comment 7 -R o/r --body-file TEMP/body|issue edit 7 -R o/r --body-file TEMP/body" "- ok is not true"
expect "the check broke before it could say why" failure "" '[]' "$opened" "- the check itself broke"

exit $failed

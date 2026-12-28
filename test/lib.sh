# What the tests share. Each one runs a workflow's step exactly as it is written there, with
# stand-ins for the commands that would reach a real host or GitHub. Needs bash and jq.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

if ! command -v jq > /dev/null; then
  echo "this test needs jq"
  exit 1
fi
# On Windows jq ends its lines with a carriage return unless it is told not to.
if [ "${OSTYPE:-}" = msys ]; then
  jq() { command jq -b "$@"; }
  export -f jq
fi

# step <workflow> <step name>: the step's script, without its YAML indent.
step() {
  local script
  script=$(tr -d '\r' < ".github/workflows/$1" | awk -v name="      - name: $2" '
    $0 == name { here = 1; next }
    here && /^        run: \|$/ { on = 1; next }
    on && /[^ ]/ && !/^          / { exit }
    on { sub(/^          /, ""); print }')
  if [ -z "$script" ]; then
    echo "could not find the step \"$2\" in $1" >&2
    exit 1
  fi
  printf '%s\n' "$script"
}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
failed=0

# verdict <name> <what is wrong, or nothing> <what the step printed>
verdict() {
  if [ -n "$2" ]; then
    echo "FAIL  $1: ${2#; }"
    sed 's/^/      /' <<< "$3"
    failed=1
  else
    echo "ok    $1"
  fi
}

#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/../.."
HARNESS=scripts/harness/harness.sh
PROFILE="${1:-default}"
RUNS="${RUNS:-7}"
PAGE="$($HARNESS url)settle.html"
[[ $RUNS =~ ^[1-9][0-9]*$ ]] || { echo "RUNS must be a positive integer" >&2; exit 2; }
export LC_NUMERIC=C
TIMEFORMAT='%3R'
failed=0

cli() {
    $HARNESS cli -p "$PROFILE" "$@"
}

id_of() {
    cli query "button \"$1\"" | awk 'NR == 1 { print $1 }'
}

center_of() {
    cli query "button \"$1\"" | awk 'NR == 1 { print $NF }' | tr ',' ' '
}

median() {
    sort -n | awk '{ value[NR] = $1 } END { print (NR % 2) ? value[(NR + 1) / 2] : int((value[NR / 2] + value[NR / 2 + 1]) / 2) }'
}

measure() {
    local name="$1" expected="$2"
    shift 2
    local times=() correct=0
    for run in $(seq "$RUNS"); do
        cli go "$PAGE" >/dev/null
        local resolved=()
        for word in "$@"; do
            case "$word" in
                @*) resolved+=("$(id_of "${word#@}")") ;;
                ^*) read -r x y <<<"$(center_of "${word#^}")"; resolved+=("$x" "$y") ;;
                %) resolved+=("text $run") ;;
                *) resolved+=("$word") ;;
            esac
        done
        local result reply seconds match
        result=$({ time cli "${resolved[@]}"; } 2>&1) || { echo "$result" >&2; exit 1; }
        seconds=${result##*$'\n'}
        reply=${result%$'\n'*}
        times+=("$((10#${seconds/./}))")
        match=${expected/\%/text $run}
        if [[ $reply == *$'\n'*"$match"* ]]; then
            correct=$((correct + 1))
        else
            failed=1
            printf '%s run %d: expected %s after the command summary, got:\n%s\n' "$name" "$run" "$match" "$reply" >&2
        fi
    done
    printf '%-28s median %5d ms  runs %s  correct %d/%d\n' "$name" "$(printf '%s\n' "${times[@]}" | median)" "${times[*]}" "$correct" "$RUNS"
}

$HARNESS cli status | grep -q "^$PROFILE  (open" || cli open "$PAGE" >/dev/null
if [[ ${LIVE:-0} == 1 ]]; then
    exec 3< <(exec "$HARNESS" cli -p "$PROFILE" screenshot --live)
    pid=$!
    trap 'kill "$pid" 2>/dev/null || true' EXIT
    read -r -t 10 live_path <&3 && [[ $live_path == *.live.jpg ]] || { echo "Live screenshot failed to start" >&2; exit 1; }
fi

measure "tap (changes page)" "Immediate change" tap @"Change now"
measure "tap (does nothing)" "no visible change" tap @"Do nothing"
measure "set field" "%" set Name %
measure "click x y" "Immediate change" click ^"Change now"
measure "tap (navigates)" "Harness Home" tap @"Open home"
measure "tap (fetch, 300 ms)" "Fetched 300 ms" tap @"Fetch then change in 300 ms"
measure "tap (fetch, 1 s)" "Fetched 1 s" tap @"Fetch then change in 1 s"
measure "tap (timer, 300 ms)" "Timed 300 ms" tap @"Change in 300 ms"
exit "$failed"

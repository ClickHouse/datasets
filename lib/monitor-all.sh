#!/usr/bin/env bash
# Runs every dataset's quality monitor and prints a summary.
#
#   lib/monitor-all.sh [--record] [dataset...]
#
# --record also appends the results to the datasets.monitoring table on the writer,
# so that anyone who attaches the database can see the health of every dataset.
# Exit code is non-zero if any monitor failed.

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
load_config

record=0; selected=()
for a in "$@"; do case "$a" in --record) record=1 ;; *) selected+=("$a") ;; esac; done
# With nothing named, fall back to DATASETS_CRON_DATASETS - the datasets this machine actually
# has - exactly as lib/cron.sh does, and only then to every monitor in the repository.
#
# THE FALLBACK EXISTS BECAUSE THE CRON LINE CANNOT CARRY THE LIST. Naming 105 datasets makes a
# 1,136-character command, and cron refuses a line that long with "Error: command too long" and
# then IGNORES THE WHOLE FILE - every other job in it silently stops being scheduled. Keep this
# command short.
if [ ${#selected[@]} -eq 0 ] && [ -n "${DATASETS_CRON_DATASETS:-}" ]; then
    mapfile -t selected < <(echo "$DATASETS_CRON_DATASETS" | tr ',' '\n' | sed '/^$/d')
fi
if [ ${#selected[@]} -eq 0 ]; then
    for d in "$REPO_ROOT"/*/monitor/run.sh; do selected+=("$(basename "$(dirname "$(dirname "$d")")")"); done
fi

failed=0
rows=()
for ds in "${selected[@]}"; do
    # `|| rc=$?`, not `; rc=$?`: under errexit a plain assignment from a failing command substitution
    # exits the script, so the first failing monitor used to end the run before anything was recorded -
    # which is exactly the run whose results matter most.
    out="$("$LIB_DIR/run.sh" "$ds" monitor --local 2>&1)" && rc=0 || rc=$?
    # tr leaves the final newline as a trailing space; the message is stored as-is, so trim it.
    msg="$(printf '%s\n' "$out" | grep -E 'CHECK FAILED|all checks passed|check\(s\) failed|ERROR' | tail -n 5 | tr '\n' ' ' | cut -c1-2000 | sed -E 's/[[:space:]]+$//')"
    if [ $rc -eq 0 ]; then printf 'OK    %s\n' "$ds"; else printf 'FAIL  %s: %s\n' "$ds" "$msg"; failed=$((failed+1)); fi
    rows+=("$(printf '%s\t%s\t%s' "$ds" "$([ $rc -eq 0 ] && echo 1 || echo 0)" "$(printf '%s' "$msg" | sed 's/\t/ /g; s/\\/\\\\/g')")")
done

if [ "$record" = 1 ]; then
    # `ch`, not `ch_query`: the latter closes stdin, and the rows arrive on it.
    printf '%s\n' "${rows[@]}" | ch --query "INSERT INTO \`$DB\`.monitoring (dataset, ok, message) FORMAT TSV" || warn "could not record monitoring results"
fi

echo "$failed of ${#selected[@]} monitors failed"
[ "$failed" -eq 0 ]

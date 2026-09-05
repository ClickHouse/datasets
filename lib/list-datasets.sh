#!/usr/bin/env bash
# Prints the markdown table of all datasets (used to keep README.md in sync): name, title, tables, update mode.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
printf '| Dataset | Description | Tables | Updates |\n|---|---|---|---|\n'
for d in "$REPO_ROOT"/*/; do
    d="${d%/}"; n="$(basename "$d")"
    [ -f "$d/README.md" ] && [ -f "$d/populate/run.sh" ] || continue
    title="$(sed -n '1s/^# //p' "$d/README.md")"
    tables="$(ls "$d"/*.sql 2>/dev/null | xargs -n1 basename | sed 's/\.sql$//; s/.*/`&`/' | paste -sd, | sed 's/,/, /g')"
    if [ -f "$d/update/run.sh" ]; then
        mode="$(script_meta "$d/update/run.sh" mode)"; sched="$(script_meta "$d/update/run.sh" schedule)"
        case "$mode" in daemon) upd="continuous" ;; cron) upd="cron \`$sched\`" ;; *) upd="manual" ;; esac
    else upd="static"; fi
    printf '| [%s](%s/) | %s | %s | %s |\n' "$n" "$n" "$title" "$tables" "$upd"
done

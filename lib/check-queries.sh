#!/usr/bin/env bash
# Checks that every example query in the repository still resolves against the live schema.
#
#   lib/check-queries.sh [<dataset>...]      (default: every dataset)
#
# EXPLAIN QUERY TREE, not execution. It runs the analyser - so it catches a renamed column, a
# dropped table, a typo and an identifier that is not in scope - and reads no data, which
# matters when one of these examples is a GROUP BY over twelve billion rows.
#
# It exists because `courtlistener/queries/01_what_is_loaded.sql` shipped broken and was found
# by a person running it. Its last line was
#
#     ORDER BY rows DESC;
#
# on a UNION ALL, where `rows` is an alias from the first branch and is not in scope for the
# union. ClickHouse answers `Unknown expression identifier`. Wrapping the union in
# `SELECT * FROM (...)` fixes it, and this script would have caught it.
#
# A query ending in FORMAT <something> has the clause stripped: EXPLAIN returns one text
# column and would be rejected by, say, FORMAT PNG - which asos/queries/06_density_map.sql
# legitimately uses to draw a map.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
load_config

datasets=("$@")
if [ ${#datasets[@]} -eq 0 ]; then
    mapfile -t datasets < <(cd "$REPO_ROOT" && for d in */; do d="${d%/}"; [ -d "$d/queries" ] && echo "$d"; done)
fi

checked=0; failed=0
for ds in "${datasets[@]}"; do
    for f in "$REPO_ROOT/$ds"/queries/*.sql; do
        [ -e "$f" ] || continue
        # FORMAT, and anything after it, which is a SETTINGS clause on the image examples.
        sql="$(grep -v '^--' "$f" | tr '\n' '\001' \
               | sed -E 's/;[[:space:]]*\x01*$//; s/\x01*[[:space:]]*FORMAT[[:space:]]+[A-Za-z0-9_]+.*$//' \
               | tr '\001' '\n')"
        [ -n "${sql//[[:space:]]/}" ] || continue
        checked=$((checked + 1))
        # --database, because an example names its tables the way the website does: unqualified.
        if ! err="$(ch_query "EXPLAIN QUERY TREE $sql" --database "$DB" 2>&1 >/dev/null)"; then
            failed=$((failed + 1))
            printf '%s\n  %s\n' "${f#"$REPO_ROOT"/}" "$(head -2 <<<"$err" | tr '\n' ' ' | cut -c1-200)" >&2
        fi
    done
done

log "$checked example quer$([ "$checked" = 1 ] && echo y || echo ies) checked, $failed broken"
[ "$failed" -eq 0 ]

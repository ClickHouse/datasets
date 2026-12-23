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
#
# One file is one example on the website, so a file with two statements is an error too. It has to
# be looked for: EXPLAIN is put in front of the first statement only, and the second one just runs.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
load_config

datasets=("$@")
if [ ${#datasets[@]} -eq 0 ]; then
    mapfile -t datasets < <(cd "$REPO_ROOT" && for d in */; do d="${d%/}"; [ -d "$d/queries" ] && echo "$d"; done)
fi

# EXPLAIN QUERY TREE evaluates scalar subqueries, so an example that picks a row to compare
# against - `cosineDistance(embedding, (SELECT embedding FROM t WHERE id = 12345))` - fails
# against an empty table with "Scalar subquery returned empty result" rather than with
# anything wrong in the query. A dataset with no rows cannot be checked this way and is
# skipped, with a line saying so: an unloaded dataset is already a known problem and is
# tracked in docs/completeness-audit.md, not here.
has_rows() {
    [ "$(ch_query "SELECT count() > 0 FROM system.tables
                   WHERE database = '$DB' AND name LIKE '$1%' AND coalesce(total_rows, 0) > 0")" = 1 ]
}

# True if anything but comments follows a line that ends a statement.
has_second_statement() {
    awk '/^[[:space:]]*(--.*)?$/ { next }
         ended { found = 1; exit }
         /;[[:space:]]*(--.*)?$/ { ended = 1 }
         END { exit !found }' "$1"
}

checked=0; failed=0
skipped=0
for ds in "${datasets[@]}"; do
    # Needs no data, so it comes before the check for rows.
    for f in "$REPO_ROOT/$ds"/queries/*.sql; do
        [ -e "$f" ] || continue
        if has_second_statement "$f"; then
            failed=$((failed + 1))
            printf '%s\n  more than one statement: split it, one file is one example\n' "${f#"$REPO_ROOT"/}" >&2
        fi
    done
    if ! has_rows "$ds"; then
        skipped=$((skipped + 1))
        continue
    fi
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

log "$checked example quer$([ "$checked" = 1 ] && echo y || echo ies) checked, $failed broken, $skipped dataset(s) skipped for having no rows"
[ "$failed" -eq 0 ]

#!/usr/bin/env bash
# Verifies datasets exactly the way a third-party reader sees them: attaches the tables
# anonymously from the public endpoint into a throwaway `clickhouse local`, counts the rows of
# every table and runs every example query. Neither credentials nor the writer are used, so a
# failure here is a failure for everyone reading the collection.
#
#   lib/verify.sh [<dataset>...]    verify these datasets (default: every one; those nobody has
#                                  populated are reported as "not loaded" rather than as failures)
#   lib/verify.sh --queries-only    skip the row counts
#   lib/verify.sh --keep            keep the temporary clickhouse-local directories
#
# Exits non-zero if any table or query fails; prints one line per dataset. Naming a dataset says you
# expect it to have data, so an empty table is then a failure.

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
load_config

keep=0; queries_only=0; datasets=()
while [ $# -gt 0 ]; do
    case "$1" in
        --keep) keep=1 ;;
        --queries-only) queries_only=1 ;;
        -h|--help) sed -n '2,12p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) datasets+=("$1") ;;
    esac
    shift
done
named=${#datasets[@]}
if [ "$named" -eq 0 ]; then
    mapfile -t datasets < <(cd "$REPO_ROOT" && for d in */; do d="${d%/}"; ls "$d"/*.sql >/dev/null 2>&1 && echo "$d"; done)
fi

root="${TMPDIR:-/tmp}/datasets-verify.$$"
mkdir -p "$root"
[ "$keep" = 1 ] || trap 'rm -rf "$root"' EXIT

failed=0
for ds in "${datasets[@]}"; do
    [ -d "$REPO_ROOT/$ds" ] || { echo "$ds: no such dataset"; failed=1; continue; }
    dir="$root/$ds"; mkdir -p "$dir"
    "$REPO_ROOT/attach.sh" table "$ds" > "$dir/attach.sql" 2>"$dir/attach.err" || {
        echo "$ds: cannot generate attach statements: $(cat "$dir/attach.err")"; failed=1; continue; }

    # One clickhouse-local database directory, reused by every following query.
    local_ch() { clickhouse local --path "$dir/db" "$@"; }

    if ! local_ch --multiquery < "$dir/attach.sql" >"$dir/attach.out" 2>&1; then
        echo "$ds: ATTACH failed: $(tail -n2 "$dir/attach.out" | tr '\n' ' ')"; failed=1; continue
    fi

    problems=(); tables=0; empty=0
    if [ "$queries_only" = 0 ]; then
        while read -r t; do
            [ -n "$t" ] || continue
            tables=$((tables + 1))
            n="$(local_ch --query "SELECT count() FROM \`$t\`" 2>"$dir/$t.err")" || {
                problems+=("$t: $(tail -n1 "$dir/$t.err")"); continue; }
            [ "$n" != 0 ] || { empty=$((empty + 1)); problems+=("$t: empty"); }
        done < <(grep -oE '^ATTACH (TABLE|DICTIONARY) `default`\.[a-z0-9_]+' "$dir/attach.sql" | sed -E 's/.*`default`\.//')
    fi

    # A dataset nobody has populated attaches fine and reads as empty, which is not a failure - it is
    # the normal state of most of the repository. Say so and move on, unless it was named explicitly
    # (then the caller expects data) or only some of its tables are missing (then a load went wrong).
    if [ "$named" -eq 0 ] && [ "$tables" -gt 0 ] && [ "$empty" -eq "$tables" ] && [ ${#problems[@]} -eq "$empty" ]; then
        echo "$ds: not loaded"; continue
    fi

    # An example query is allowed to join to another dataset - `bgp` to `rpki_roas`, `frb` to
    # `bls_observations`, `uk_postcodes` to `geonames` - because the website serves one database
    # and a reader running the example has all of it. This harness attaches one dataset at a
    # time, so without this those examples fail here and nowhere else.
    #
    # The table each name belongs to is read from the repository's own layout: every table has a
    # `<dataset>/<table>.sql`, so the file that exists is the answer.
    extra=()
    while read -r t; do
        [ -n "$t" ] || continue
        # `|| true` is load-bearing. common.sh runs with `set -euo pipefail`, and under
        # pipefail this pipeline takes its status from `ls`, which fails whenever the glob
        # matches nothing - so the assignment returned non-zero and `set -e` ended the whole
        # verification, silently, printing nothing at all. It matched nothing often: the token
        # comes from grepping the example queries for "from <word>", and a comment reading
        # "v1 is drawn from 1..5" yields `1`. Found 2026-11-12, after h2o verified as nothing.
        d2="$(cd "$REPO_ROOT" && ls -d ./*/"$t".sql 2>/dev/null | head -1 || true)"
        d2="${d2#./}"; d2="${d2%%/*}"
        # `if`, not a bare `[ ... ] && [ ... ] && extra+=(...)`: that chain ending false is
        # itself a failing command, which `set -e` would also treat as fatal.
        if [ -n "$d2" ] && [ "$d2" != "$ds" ]; then extra+=("$d2"); fi
    done < <(cat "$REPO_ROOT/$ds"/queries/*.sql 2>/dev/null \
             | grep -ioE '\b(from|join)[[:space:]]+`?[a-z0-9_]+`?' \
             | awk '{print $2}' | tr -d '`' | sort -u)
    if [ ${#extra[@]} -gt 0 ]; then
        for d2 in $(printf '%s\n' "${extra[@]}" | sort -u); do
            "$REPO_ROOT/attach.sh" table "$d2" >> "$dir/attach-extra.sql" 2>/dev/null || true
        done
        [ ! -s "$dir/attach-extra.sql" ] || local_ch --multiquery < "$dir/attach-extra.sql" >/dev/null 2>&1 || true
    fi

    nq=0
    for q in "$REPO_ROOT/$ds"/queries/*.sql; do
        [ -e "$q" ] || continue
        nq=$((nq + 1))
        local_ch --multiquery < "$q" >/dev/null 2>"$dir/q.err" || problems+=("$(basename "$q"): $(tail -n1 "$dir/q.err")")
    done

    if [ ${#problems[@]} -eq 0 ]; then
        echo "$ds: ok ($nq queries)"
    else
        failed=1
        echo "$ds: ${#problems[@]} problem(s)"
        printf '  - %s\n' "${problems[@]}"
    fi
done
exit $failed

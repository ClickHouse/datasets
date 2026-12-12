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

# Every line this prints also goes to logs/verify.log. A full pass takes ten hours or more and
# is usually started detached, where stdout is a terminal nobody is watching or /dev/null; a run
# on 2026-11-15 verified all 163 datasets and left no trace of the result anywhere, because the
# temporary directories it reads from are deleted on exit too.
mkdir -p "$REPO_ROOT/logs"
VERIFY_LOG="$REPO_ROOT/logs/verify.log"
say() { printf '%s\n' "$@"; printf '%s\n' "$@" >> "$VERIFY_LOG"; }
# Appended, not truncated, so a crashed run leaves what it had got through - but headed with the
# time and the scope, because without that a stale line from last week reads exactly like a fresh
# failure. Partial runs are the normal case here; a full pass takes ten hours.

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

VERIFY_BINARY="${VERIFY_BINARY:-$([ -x /usr/local/bin/clickhouse-reader ] && echo /usr/local/bin/clickhouse-reader || echo clickhouse)}"

root="${TMPDIR:-/tmp}/datasets-verify.$$"
mkdir -p "$root"
[ "$keep" = 1 ] || trap 'rm -rf "$root"' EXIT

printf '\n=== %s: %d dataset(s)%s ===\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "${#datasets[@]}" \
    "$([ "$named" -eq 0 ] && echo ', the whole collection' || echo '')" >> "$VERIFY_LOG"

failed=0
for ds in "${datasets[@]}"; do
    [ -d "$REPO_ROOT/$ds" ] || { say "$ds: no such dataset"; failed=1; continue; }
    dir="$root/$ds"; mkdir -p "$dir"
    "$REPO_ROOT/attach.sh" table "$ds" > "$dir/attach.sql" 2>"$dir/attach.err" || {
        say "$ds: cannot generate attach statements: $(cat "$dir/attach.err")"; failed=1; continue; }

    # One clickhouse-local database directory, reused by every following query.
    # The cap is the point of the flag: this runs on the machine that loads the collection, and
    # clickhouse-local with no limit will take all of it. One unbounded GROUP BY on wikidata
    # reached 100 GB on 2026-11-16 and the kernel started killing the loaders around it. A query
    # that cannot answer within the cap is a query the collection should not be offering as an
    # example, so failing it here is the right answer rather than a false alarm.
    #
    # The reader's binary when there is one, because the examples are written for the reader:
    # `FORMAT Chart` exists only in builds from 2026-12 on, newer than the one the loaders use.
    local_ch() { "$VERIFY_BINARY" local --path "$dir/db" \
        --max_memory_usage "${VERIFY_MAX_MEMORY:-32000000000}" \
        --max_bytes_before_external_group_by "${VERIFY_SPILL:-16000000000}" \
        --max_bytes_before_external_sort "${VERIFY_SPILL:-16000000000}" "$@"; }

    if ! local_ch --multiquery < "$dir/attach.sql" >"$dir/attach.out" 2>&1; then
        say "$ds: ATTACH failed: $(tail -n2 "$dir/attach.out" | tr '\n' ' ')"; failed=1; continue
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
        say "$ds: not loaded"; continue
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
        # Per query, not a shared q.err: `2>` truncates, so with one file a query that failed was
        # erased by the next one that succeeded, and the evidence of a real failure vanished.
        qerr="$dir/$(basename "$q").err"
        local_ch --multiquery < "$q" >/dev/null 2>"$qerr" || problems+=("$(basename "$q"): $(tail -n1 "$qerr")")
    done

    if [ ${#problems[@]} -eq 0 ]; then
        say "$ds: ok ($nq queries)"
    else
        failed=1
        say "$ds: ${#problems[@]} problem(s)"
        say "$(printf '  - %s\n' "${problems[@]}")"
    fi
done
exit $failed

#!/usr/bin/env bash
# Verifies datasets exactly the way a third-party reader sees them: attaches the tables
# anonymously from the public endpoint into a throwaway `clickhouse local`, counts the rows of
# every table and runs every example query. Neither credentials nor the writer are used, so a
# failure here is a failure for everyone reading the collection.
#
#   lib/verify.sh [<dataset>...]    verify these datasets (default: all that have data in the bucket)
#   lib/verify.sh --queries-only    skip the row counts
#   lib/verify.sh --keep            keep the temporary clickhouse-local directories
#
# Exits non-zero if any table or query fails; prints one line per dataset.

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
if [ ${#datasets[@]} -eq 0 ]; then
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

    problems=()
    if [ "$queries_only" = 0 ]; then
        while read -r t; do
            [ -n "$t" ] || continue
            n="$(local_ch --query "SELECT count() FROM \`$t\`" 2>"$dir/$t.err")" || {
                problems+=("$t: $(tail -n1 "$dir/$t.err")"); continue; }
            [ "$n" != 0 ] || problems+=("$t: empty")
        done < <(grep -oE '^ATTACH (TABLE|DICTIONARY) `default`\.[a-z0-9_]+' "$dir/attach.sql" | sed -E 's/.*`default`\.//')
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

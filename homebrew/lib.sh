# Homebrew: 16,588 build recipes, and how often each one was installed.
#
# This is a RECIPE corpus, not a source corpus. A formula is a Ruby file saying where an
# upstream tarball lives and how to build it on macOS; the code it builds belongs to somebody
# else and lives in `debian`, `pypi` and the rest of the collection. What makes Homebrew worth
# having anyway is that it publishes its install counts, which no other package manager in
# this collection does.
#
# Five sources, 51 MB in total, so the whole load is seconds rather than hours:
#
#   formulae.brew.sh/api/formula.json       8,741 formulae with full metadata
#   formulae.brew.sh/api/cask.json          7,847 casks
#   formulae.brew.sh/api/analytics/...      5 categories x 30/90/365 days
#   codeload .../homebrew-core/tar.gz       the Ruby, 9 MB
#   codeload .../homebrew-cask/tar.gz       the Ruby, 2 MB
#
# THE TWO SOURCES CROSS-CHECK EACH OTHER. formula.json and the tap tarball are built minutes
# apart from the same repository, so a formula the API lists whose file is not in the tarball
# is normal in ones and twos - `archgw` was the one on 2026-11-23 - and a sign of a stale
# mirror in the dozens. That comparison is the validation, rather than the loader checking
# its own output against itself.
#
# Daily. The analytics move every day and the whole thing costs 51 MB, which is less than one
# package of most of the other corpora.

HOMEBREW_API="${HOMEBREW_API:-https://formulae.brew.sh/api}"
HOMEBREW_CODELOAD="${HOMEBREW_CODELOAD:-https://codeload.github.com/Homebrew}"
HOMEBREW_UA="${HOMEBREW_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
export HOMEBREW_API HOMEBREW_CODELOAD HOMEBREW_UA

HOMEBREW_TABLES=(homebrew_formulae homebrew_casks homebrew_analytics homebrew_files homebrew_lines)

homebrew_run() {
    local work="$WORK_DIR/build" missing t
    rm -rf "$work"; mkdir -p "$work"

    log "building from the API and the two taps"
    python3 -I "$DATASET_DIR/build.py" --out "$work" >&2 || die "the build failed"

    for t in formulae casks analytics files lines; do
        [ -s "$work/$t.jsonl" ] || die "$t.jsonl is empty; refusing to load"
    done

    # Against the published API, not against our own output.
    missing="$(python3 -I -c "
import json, sys
paths = {json.loads(l)['path'] for l in open(sys.argv[1], encoding='utf-8')
         if json.loads(l)['tap'] == 'homebrew/core'}
n = sum(1 for l in open(sys.argv[2], encoding='utf-8')
        if json.loads(l)['ruby_source_path'] and json.loads(l)['ruby_source_path'] not in paths)
print(n)
" "$work/files.jsonl" "$work/formulae.jsonl")"
    log "$missing formula(e) the API lists have no file in the tap snapshot"
    [ "${missing:-99999}" -le "${HOMEBREW_MAX_MISSING:-25}" ] \
        || die "$missing formulae are missing from the tap; one of the two sources is stale"

    local s_formulae s_casks s_analytics s_files s_lines
    s_formulae="$(create_staging homebrew_formulae)"
    s_casks="$(create_staging homebrew_casks)"
    s_analytics="$(create_staging homebrew_analytics)"
    s_files="$(create_staging homebrew_files)"
    s_lines="$(create_staging homebrew_lines)"

    ch_insert_file "$s_formulae" "$work/formulae.jsonl" JSONEachRow
    ch_insert_file "$s_casks" "$work/casks.jsonl" JSONEachRow
    ch_insert_file "$s_analytics" "$work/analytics.jsonl" JSONEachRow
    ch_insert_file "$s_files" "$work/files.jsonl" JSONEachRow
    ch_insert_file "$s_lines" "$work/lines.jsonl" JSONEachRow

    replace_from_staging homebrew_lines "$s_lines"
    replace_from_staging homebrew_files "$s_files"
    replace_from_staging homebrew_analytics "$s_analytics"
    replace_from_staging homebrew_casks "$s_casks"
    replace_from_staging homebrew_formulae "$s_formulae"

    rm -rf "$work"
    log "loaded $(table_rows homebrew_formulae) formulae, $(table_rows homebrew_casks) casks, $(printf "%'d" "$(table_rows homebrew_lines)") lines"
}

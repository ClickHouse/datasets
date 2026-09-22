REPO_URL="https://github.com/ClickHouse/ClickHouse"
SKIP_PATHS='generated\.cpp|^(contrib|docs?|website|libs/(libcityhash|liblz4|libdivide|libvectorclass|libdouble-conversion|libcpuid|libzstd|libfarmhash|libmetrohash|(?:lib)?poco|libwidechar_width))/'

git_prepare() {
    cd "$WORK_DIR"
    if [ ! -d ClickHouse/.git ]; then log "cloning $REPO_URL (this takes a while)"; git clone -q "$REPO_URL"; fi
    cd ClickHouse
    git reset -q --hard HEAD && git checkout -q master && git pull -q --ff-only
    rm -f "$WORK_DIR/first-parent.tsv"
}

# git_first_parent_chain -> "<effective epoch>\t<commit>", oldest first, cached for the run
#
# A commit's date is not the repository's date. `git rev-list --before` searches every commit
# reachable from master, including the ones inside merged branches, and picks by timestamp - so a
# single committer whose clock was wrong sends it to a completely different tree. ClickHouse has
# exactly one such commit: f5bce0b6c34 is dated 2025-08-27, sits inside a branch merged in mid-2026
# and carries the mid-2026 tree, so "what did master look like on 2025-08-27" answered with June
# 2026, and clickhouse_files held a snapshot 6,000 files too large for ten months.
#
# The first-parent chain is the sequence of merges into master - the actual timeline - and a running
# maximum over its dates makes that timeline monotonic, which is what "as of this day" has to mean.
git_first_parent_chain() {
    local f="$WORK_DIR/first-parent.tsv"
    [ -s "$f" ] || git log --first-parent --format='%H %ct' master \
        | tac | awk 'BEGIN { OFS = "\t" } { if ($2 > hi) hi = $2; print hi, $1 }' > "$f"
    echo "$f"
}

# git_commit_as_of <YYYY-MM-DD> -> what master pointed at at the end of that day, or nothing
git_commit_as_of() {
    local until; until="$(date -u -d "$1 23:59:59" +%s)"
    awk -F'\t' -v u="$until" '$1 <= u { c = $2 } END { if (c) print c }' "$(git_first_parent_chain)"
}

# Rebuilds the three git-import tables from the current checkout.
git_import_all() {
    log "running clickhouse-git-import (about an hour)"
    rm -f commits.tsv file_changes.tsv line_changes.tsv
    clickhouse git-import --skip-paths "$SKIP_PATHS" --skip-commits-with-messages '^Merge branch ' >/dev/null
    for t in commits file_changes line_changes; do
        s="$(create_staging "clickhouse_$t")"
        ch_insert_file "$s" "$t.tsv" TSV --input_format_allow_errors_num 100
        replace_from_staging "clickhouse_$t" "$s"
        log "clickhouse_$t: $(table_rows "clickhouse_$t") rows"
    done
    rm -f commits.tsv file_changes.tsv line_changes.tsv
}

# scc_snapshot <YYYY-MM-DD> [table]: file statistics of the tree as of that day, appended to
# clickhouse_files - or to another table, which is how a day that was recorded wrongly is replaced.
scc_snapshot() {
    local d="$1" table="${2:-clickhouse_files}" commit
    commit="$(git_commit_as_of "$d")"
    [ -n "$commit" ] || return 0
    git checkout -q "$commit"
    # Checked, because a checkout that quietly did not happen measures whatever tree was there
    # before and files it under today's date.
    [ "$(git rev-parse HEAD)" = "$commit" ] || die "checkout of $commit for $d did not take"
    # scc's columns are matched by the header rather than by position, and unknown ones are skipped:
    # 3.5.0 added a tenth column (Uloc) after this was written, and a positional read simply broke.
    # Its second column is called Provider but holds the path.
    scc --format csv-stream 2>/dev/null | grep '.' \
        | ch --input_format_with_names_use_header 1 --input_format_skip_unknown_fields 1 \
             --format_csv_allow_single_quotes 0 --format_csv_allow_double_quotes 1 \
             --query "INSERT INTO \`$DB\`.\`$table\`
                      SELECT toDateTime('$d 00:00:00'), Language, Provider, Filename, Lines, Code, Comments, Blanks, Complexity, Bytes
                      FROM input('Language String, Provider String, Filename String, Lines UInt32, Code UInt32, Comments UInt32, Blanks UInt32, Complexity UInt32, Bytes UInt64')
                      FORMAT CSVWithNames"
}

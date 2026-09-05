REPO_URL="https://github.com/ClickHouse/ClickHouse"
SKIP_PATHS='generated\.cpp|^(contrib|docs?|website|libs/(libcityhash|liblz4|libdivide|libvectorclass|libdouble-conversion|libcpuid|libzstd|libfarmhash|libmetrohash|(?:lib)?poco|libwidechar_width))/'

git_prepare() {
    cd "$WORK_DIR"
    if [ ! -d ClickHouse/.git ]; then log "cloning $REPO_URL (this takes a while)"; git clone -q "$REPO_URL"; fi
    cd ClickHouse
    git reset -q --hard HEAD && git checkout -q master && git pull -q --ff-only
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

# scc_snapshot <YYYY-MM-DD>: file statistics of the tree as of that day, appended to clickhouse_files.
scc_snapshot() {
    local d="$1" commit
    commit="$(git rev-list -n 1 --before "$d 23:59:59" master)"
    [ -n "$commit" ] || return 0
    git checkout -q "$commit"
    scc --format csv-stream 2>/dev/null | grep '.' \
        | ch --input_format_with_names_use_header 0 --format_csv_allow_single_quotes 0 --format_csv_allow_double_quotes 1 \
             --query "INSERT INTO \`$DB\`.clickhouse_files SELECT toDateTime('$d 00:00:00'), * FROM input('language String, path String, filename String, lines UInt32, code UInt32, comments UInt32, blanks UInt32, complexity UInt32, bytes UInt64') FORMAT CSVWithNames"
}

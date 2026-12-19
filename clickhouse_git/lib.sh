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


# pr_diffs_update: clickhouse_pr_file_changes, the per-file diff of every pull request, from
# refs/pull/<n>/head. Run inside the clone. A pull request is diffed again only when its head, its
# merge commit or its base branch changes, so a daily run diffs the few hundred that moved. The
# first run fetches ~12 k commits of deleted branches by hash (~3.5 h, once) and diffs ~105 k pull
# requests (~3.5 h); it is resumable: pr/rows.tsv and pr/done.tsv keep what is finished until the
# swap, pr/unfetchable.tsv what GitHub refused.
PR_COLUMNS="number, head_sha, head_time, merge_base, merge_commit, base_ref, change_type, path, old_path, binary, lines_added, lines_deleted"
PR_ROW_STRUCTURE="number UInt32, head_sha String, head_time DateTime, merge_base String, merge_commit String, base_ref String, change_type String, path String, old_path String, binary Bool, lines_added UInt32, lines_deleted UInt32"

pr_diffs_update() {
    local d="$WORK_DIR/pr" table=clickhouse_pr_file_changes s
    local -x LC_ALL=C
    mkdir -p "$d"
    log "fetching pull request heads"
    git fetch -q origin '+refs/pull/*/head:refs/pull/*/head'
    git for-each-ref --format='%(refname)%09%(objectname)' 'refs/pull/*/head' \
        | sed -E 's|^refs/pull/([0-9]+)/head|\1|' > "$d/heads.tsv"
    git for-each-ref --format='%(refname:lstrip=3)' refs/remotes/origin > "$d/branches.tsv"
    # State, base branch and merge commit come from the GitHub crawl (clickhouse_github). A pull
    # request it has not read yet is compared against master, and diffed again once it has been.
    ch_query "SELECT number, state, base_ref, merge_commit, data.baseRefOid::String
              FROM \`$DB\`.clickhouse_github_issues FINAL
              WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest' AND NOT deleted FORMAT TSV" > "$d/meta.tsv"
    # The merge commits and base commits the diffs need. One that is only on a branch since deleted
    # is not in the clone - every merged cherry-pick pull request: the robot's backport/X.Y/<n>
    # branches go once the backport is merged - but GitHub still serves it by hash. Fetched once;
    # whatever GitHub no longer has stays missing, and the next rule in the list below is used.
    pr_commits() {
        awk -F'\t' -v branches="$d/branches.tsv" '
            BEGIN { while ((getline b < branches) > 0) have[b] = 1 }
            $2 == "MERGED" && $4 != "" { print $4 }
            !($3 in have) && $5 != "" { print $5 }' "$d/meta.tsv" | sort -u
    }
    pr_present() { git cat-file --batch-check='%(objectname) %(objecttype)' | awk '$2 == "commit" { print $1 }'; }
    pr_commits | pr_present > "$d/commits.tsv"
    pr_commits | comm -23 - <(sort "$d/commits.tsv") | comm -23 - <(sort -u "$d/unfetchable.tsv" 2>/dev/null) > "$d/missing.tsv"
    if [ -s "$d/missing.tsv" ]; then
        log "fetching $(wc -l < "$d/missing.tsv") merge and base commits of deleted branches by hash"
        # One hash per fetch: GitHub refuses a whole batch ("not our ref") for one commit it has
        # lost, and loses about two in three of these. --negotiation-tip keeps the client from
        # offering all ~110 k refs it has, which made a single fetch take minutes rather than 1.5 s.
        # Each lands under refs/prbase/ so that gc does not prune it again.
        xargs -P 8 -n 1 sh -c 'git fetch -q --no-write-fetch-head --negotiation-tip=refs/remotes/origin/master \
                origin "$1:refs/prbase/$1" 2>/dev/null || echo "$1"' _ < "$d/missing.tsv" >> "$d/unfetchable.tsv"
        pr_commits | pr_present > "$d/commits.tsv"
        log "$(comm -23 "$d/missing.tsv" <(sort "$d/commits.tsv") | wc -l) of them GitHub no longer has"
    fi
    ch_query "SELECT DISTINCT number, head_sha, merge_commit, base_ref FROM \`$DB\`.\`$table\` FORMAT TSV" > "$d/have.tsv"
    touch "$d/rows.tsv" "$d/done.tsv"

    # wanted: number, head, merge_commit, base_ref, base - how every pull request is to be diffed now.
    # The base, first that exists: the first parent of the merge commit; the base branch; the base
    # commit GitHub last reported (baseRefOid), for a base branch since deleted; master, if that is
    # the base branch or the crawl has not read the pull request yet. Otherwise there is no base
    # and no rows: the robot's cherry-pick pull requests into backport/X.Y/<n> branches, merged,
    # their branches deleted and the commits gone from GitHub (the backport pull request into X.Y
    # carries the same change). Not the release branch a backport/X.Y/<n> base was cut from: a
    # cherry-pick branch starts at the original merge commit on master, so against X.Y its diff is
    # all of master since the branch point - 88,000 files for a 33-line backport.
    ch_local --query "
        WITH (SELECT groupArray(c) FROM file('$d/commits.tsv', TSV, 'c String')) AS commits,
             (SELECT groupArray(b) FROM file('$d/branches.tsv', TSV, 'b String')) AS branches
        SELECT h.number, h.head,
               if(m.state = 'MERGED' AND has(commits, m.merge_commit), m.merge_commit, '') AS mc,
               m.base_ref,
               multiIf(mc != '', mc || '^1',
                       has(branches, m.base_ref), 'origin/' || m.base_ref,
                       m.base_oid != '' AND has(commits, m.base_oid), m.base_oid,
                       m.base_ref IN ('', 'master'), 'origin/master',
                       '')
        FROM file('$d/heads.tsv', TSV, 'number UInt32, head String') AS h
        LEFT JOIN file('$d/meta.tsv', TSV, 'number UInt32, state String, base_ref String, merge_commit String, base_oid String') AS m USING (number)
        ORDER BY h.number DESC FORMAT TSV" > "$d/wanted.tsv"
    # todo: neither in the table nor diffed by an earlier, interrupted run (or found to have no base).
    # Errors are tried again every time; there are few, and a missing object can arrive with the
    # next fetch.
    ch_local --query "
        SELECT * FROM file('$d/wanted.tsv', TSV, 'number UInt32, head String, mc String, base_ref String, base String')
        WHERE (number, head, mc, base_ref) NOT IN (SELECT number, head, mc, base_ref FROM file('$d/done.tsv', TSV, 'number UInt32, head String, mc String, base_ref String, status String, files UInt32') WHERE status IN ('ok', 'no base'))
          AND (number, head, mc, base_ref) NOT IN (SELECT number, head, mc, base_ref FROM file('$d/have.tsv', TSV, 'number UInt32, head String, mc String, base_ref String'))
        FORMAT TSV" > "$d/todo.tsv"
    # For smoke tests only: diff the newest N of them.
    if [ -n "${CLICKHOUSE_GIT_PR_LIMIT:-}" ]; then
        head -n "$CLICKHOUSE_GIT_PR_LIMIT" "$d/todo.tsv" > "$d/todo.tsv.tmp"; mv "$d/todo.tsv.tmp" "$d/todo.tsv"
    fi
    log "$(wc -l < "$d/wanted.tsv") pull requests, $(wc -l < "$d/todo.tsv") to diff"
    if [ -s "$d/todo.tsv" ]; then
        python3 "$DATASET_DIR/pr_diffs.py" --repo "$(pwd)" --rows "$d/rows.tsv" --done "$d/done.tsv" \
            --jobs "${CLICKHOUSE_GIT_PR_JOBS:-8}" < "$d/todo.tsv"
    fi
    if [ ! -s "$d/rows.tsv" ] && [ ! -s "$d/todo.tsv" ]; then log "$table: nothing changed"; return 0; fi

    # The new rows that are still current: a head that moved during an interrupted run left rows
    # for the old head behind in rows.tsv.
    ch_local --query "
        SELECT r.* FROM file('$d/rows.tsv', TSV, '$PR_ROW_STRUCTURE') AS r
        WHERE (number, head_sha, merge_commit, base_ref) IN (SELECT number, head, mc, base_ref FROM file('$d/wanted.tsv', TSV, 'number UInt32, head String, mc String, base_ref String, base String'))
        FORMAT TSV" > "$d/new.tsv"
    # The rows to keep: current, and not diffed again in this run.
    ch_local --query "
        SELECT number, head, mc, base_ref FROM file('$d/wanted.tsv', TSV, 'number UInt32, head String, mc String, base_ref String, base String')
        WHERE number NOT IN (SELECT DISTINCT number FROM file('$d/new.tsv', TSV, '$PR_ROW_STRUCTURE'))
        FORMAT TSV" > "$d/keep.tsv"

    # Old rows are copied through the column list rather than as they are, so file_extension and
    # kind are computed again: a change to their DEFAULT reaches every row on the next run.
    s="$(create_staging "$table")"
    ch --multiquery --query "
        CREATE TEMPORARY TABLE keep (number UInt32, head_sha String, merge_commit String, base_ref String);
        INSERT INTO keep FROM INFILE '$d/keep.tsv' FORMAT TSV;
        INSERT INTO \`$DB\`.\`$s\` ($PR_COLUMNS) SELECT $PR_COLUMNS FROM \`$DB\`.\`$table\`
            WHERE (number, head_sha, merge_commit, base_ref) IN keep;"
    [ ! -s "$d/new.tsv" ] || ch --query "INSERT INTO \`$DB\`.\`$s\` ($PR_COLUMNS) FORMAT TSV" < "$d/new.tsv"
    local old new
    old="$(table_rows "$table")"; new="$(table_rows "$s")"
    # A diff never shrinks the table by much in a day. If it did, something upstream broke (the
    # fetch, the crawl) and yesterday's table is the better one.
    [ "$new" -ge $(( old * 9 / 10 )) ] || die "$table: staging has $new rows against $old live, not swapping"
    replace_from_staging "$table" "$s"
    rm -f "$d/rows.tsv" "$d/new.tsv" "$d/keep.tsv"
    # What is in the table is known from the table. done.tsv keeps only what leaves no rows - no
    # base, an empty diff - so that those are not diffed again every day, and a table that loses
    # rows gets them back on the next run instead of being told they are done.
    awk -F'\t' '$5 == "no base" || ($5 == "ok" && $6 == 0)' "$d/done.tsv" > "$d/done.tsv.tmp"
    mv "$d/done.tsv.tmp" "$d/done.tsv"
    log "$table: $(table_rows "$table") rows, $(ch_query "SELECT uniqExact(number) FROM \`$DB\`.\`$table\`") pull requests"
}

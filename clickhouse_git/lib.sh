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



################################################################################
# Pull requests: clickhouse_pr_file_changes, clickhouse_pr_line_changes, clickhouse_pr_commits.
# Run every minute by clickhouse_git/prs, from a bare clone of its own: the update's checkout is
# busy for an hour a day with git-import and checkouts, and two gits in one repository collide.
#
# What to diff comes from clickhouse_github_issues, which the clickhouse_github crawl keeps current
# within a minute or two: every pull request whose (head_sha, merge commit, base branch) differs
# from what the tables hold is diffed again, newest activity first, in batches; each batch replaces
# only the partitions (thousands of pull request numbers) of the pull requests in it. The first
# run diffs all ~105 k pull requests (hours; later ticks exit on the lock meanwhile).
################################################################################
PR_FILE_COLUMNS="number, head_sha, head_time, merge_base, merge_commit, base_ref, change_type, path, old_path, binary, lines_added, lines_deleted"
PR_LINE_COLUMNS="number, head_sha, merge_commit, base_ref, file_change_type, path, old_path, sign, line_number_old, line_number_new, hunk_num, hunk_start_line_number_old, hunk_start_line_number_new, hunk_lines_added, hunk_lines_deleted, hunk_context, line, indent, line_type"
PR_COMMIT_COLUMNS="number, head_sha, merge_commit, base_ref, hash, author, time, message, files_added, files_deleted, files_renamed, files_modified, lines_added, lines_deleted, hunks_added, hunks_removed, hunks_changed"
PR_DONE_STRUCTURE="number UInt32, head String, mc String, base_ref String, status String, files UInt32, commits UInt32, time UInt32"

pr_prepare() {
    PR_REPO="$WORK_DIR/ClickHouse.git"
    if [ ! -d "$PR_REPO" ]; then
        local seed="$STATE_DIR/update/ClickHouse"
        rm -rf "$PR_REPO.tmp"
        if [ -d "$seed/.git" ]; then
            # Hard links to the update's objects (git clone --local): minutes rather than the
            # half hour of a clone from GitHub. --mirror copies its origin/* branches as they are.
            log "making the pull request clone from $seed"
            git clone -q --mirror "$seed" "$PR_REPO.tmp"
        else
            log "cloning $REPO_URL for pull requests (this takes a while)"
            git clone -q --bare "$REPO_URL" "$PR_REPO.tmp"
        fi
        git -C "$PR_REPO.tmp" config --unset-all remote.origin.mirror || true
        git -C "$PR_REPO.tmp" remote set-url origin "$REPO_URL"
        git -C "$PR_REPO.tmp" config --replace-all remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
        mv "$PR_REPO.tmp" "$PR_REPO"
    fi
    # No automatic gc. A fetch starts it detached, and the detached repack inherits the run's lock
    # descriptor: on 2026-12-19 a cruft repack of this 29 GB clone held the lock for 40 minutes at
    # 26 GB of memory, and every minute's tick exited "another instance is running". Instead, an
    # incremental repack once a day, here, in the foreground.
    git -C "$PR_REPO" config gc.auto 0
    git -C "$PR_REPO" config maintenance.auto false
    if [ "$(state_get prs-maintenance 0)" -lt "$(( $(date +%s) - 86400 ))" ]; then
        log "repacking the pull request clone"
        git -C "$PR_REPO" maintenance run --quiet --task=loose-objects --task=incremental-repack
        state_set prs-maintenance "$(date +%s)"
    fi
}

# pr_fetch_by_hash <file of hashes> <dir>: what is not in the clone yet, one hash per fetch
# (GitHub refuses a whole batch for one hash it has lost, and loses most of those on deleted
# branches), 32 at a time. --negotiation-tip keeps the client from offering every ref it has,
# which makes a single fetch take minutes instead of a second or two. Each lands under
# refs/prbase/ so that gc does not prune it. What GitHub refuses goes to unfetchable.tsv, and is
# not asked for again.
pr_fetch_by_hash() {
    local list="$1" d="$2"
    git -C "$PR_REPO" cat-file --batch-check='%(objectname) %(objecttype)' < "$list" \
        | awk '$2 != "commit" { print $1 }' | sort -u | comm -23 - <(sort -u "$d/unfetchable.tsv") > "$d/missing.tsv"
    [ -s "$d/missing.tsv" ] || return 0
    log "fetching $(wc -l < "$d/missing.tsv") commits by hash"
    # Only GitHub's own refusal counts: a failure of the network must not make a commit missing for good.
    # 32 at a time and at most a minute each: the time is GitHub's, not this machine's, and some
    # fetches hang for minutes - eight at a time spent ~20 minutes of every backfill batch here.
    # A timeout is not a refusal; that hash is asked for again next time.
    xargs -P 32 -n 1 sh -c 'out=$(timeout 60 git -C "$0" fetch -q --no-write-fetch-head --negotiation-tip=refs/remotes/origin/master \
            origin "$1:refs/prbase/$1" 2>&1) || case "$out" in *"not our ref"*) echo "$1" ;; esac' "$PR_REPO" \
        < "$d/missing.tsv" >> "$d/unfetchable.tsv"
}

pr_update() {
    local d="$WORK_DIR/pr" b first previous="" batches=0
    local -x LC_ALL=C
    mkdir -p "$d"
    touch "$d/done.tsv" "$d/unfetchable.tsv" "$d/redo.tsv"
    while :; do
        # wanted: what every pull request is now, according to the crawl.
        ch_query "SELECT number, head_sha, if(state = 'MERGED', merge_commit, ''), base_ref,
                         data.baseRefOid::String, toUnixTimestamp(updated_at), state
                  FROM \`$DB\`.clickhouse_github_issues FINAL
                  WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest' AND NOT deleted AND head_sha != ''
                  FORMAT TSV" > "$d/wanted.tsv"
        # What the tables have is what clickhouse_pr_commits has: it is replaced last, so a run
        # killed between the three swaps diffs those pull requests again. One with no commits is
        # remembered in done.tsv instead.
        ch_query "SELECT DISTINCT number, head_sha, merge_commit, base_ref FROM \`$DB\`.clickhouse_pr_commits
                  FORMAT TSV" > "$d/have.tsv"
        # todo: in the order of the batches - pull requests active in the last day first, then by
        # number. But while more than a batch is waiting (a backfill), by number only: a batch
        # replaces whole partitions at ~6 s per partition and table, and activity is spread over
        # all of them - the fifty pull requests that turn active in the time of one batch made it
        # 20-50 partitions, 5-15 minutes of swaps, instead of 2 or 3. Activity waits until the
        # backlog is gone.
        # Not in the tables, and not known to have no commits (no base; nothing but merges).
        # Errors are tried again after an hour, not every minute. redo.tsv, pull request numbers
        # one per line, is diffed again whatever the tables have - for a change of the rules; each
        # leaves it once its rows are replaced.
        ch_local --query "
            SELECT number, head, mc, base_ref, base_oid, state
            FROM file('$d/wanted.tsv', TSV, 'number UInt32, head String, mc String, base_ref String, base_oid String, updated UInt32, state String')
            WHERE (number IN (SELECT n FROM file('$d/redo.tsv', TSV, 'n UInt32'))
                   OR ((number, head, mc, base_ref) NOT IN (SELECT number, head, mc, base_ref FROM file('$d/have.tsv', TSV, 'number UInt32, head String, mc String, base_ref String'))
                       AND (number, head, mc, base_ref) NOT IN (
                            SELECT number, head, mc, base_ref FROM file('$d/done.tsv', TSV, '$PR_DONE_STRUCTURE')
                            WHERE status = 'no base' OR (status = 'ok' AND commits = 0))))
              AND (number, head, mc, base_ref) NOT IN (
                    SELECT number, head, mc, base_ref FROM file('$d/done.tsv', TSV, '$PR_DONE_STRUCTURE')
                    WHERE status LIKE 'error%' AND time > toUnixTimestamp(now()) - 3600)
            ORDER BY updated > toUnixTimestamp(now() - INTERVAL 1 DAY) DESC, number DESC
            FORMAT TSV" > "$d/todo.tsv"
        [ -s "$d/todo.tsv" ] || break
        if [ "$(wc -l < "$d/todo.tsv")" -gt "${CLICKHOUSE_GIT_PR_BATCH:-2000}" ]; then
            sort -t $'\t' -k1,1nr "$d/todo.tsv" > "$d/todo.tsv.tmp" && mv "$d/todo.tsv.tmp" "$d/todo.tsv"
        fi
        # For smoke tests only: stop after N batches.
        [ -z "${CLICKHOUSE_GIT_PR_MAX_BATCHES:-}" ] || [ "$((batches += 1))" -le "$CLICKHOUSE_GIT_PR_MAX_BATCHES" ] || break
        # A batch whose rows do not reach the tables would be diffed again for ever.
        first="$(head -n 1 "$d/todo.tsv")"
        [ "$first" != "$previous" ] || die "pull request $(cut -f1 <<<"$first") was diffed but is still not in the tables"
        previous="$first"
        b="$d/batch"; rm -rf "$b"; mkdir -p "$b"
        # Every branch, before every batch: an open pull request's base is the tip of one of them,
        # and a head that merged a newer master than the clone has came out with master's changes
        # in its diff (207 files for 136618, which changes 2, once the clone's master was 9 hours
        # old in a backfill). Pruned: a deleted branch must not linger as a base. The clone started
        # with the update checkout's remote-tracking refs, which still had robot backport/X.Y/<n>
        # branches long deleted on GitHub - merged pull requests compared against those stale tips
        # came out as 70,000 files instead of 10.
        git -C "$PR_REPO" fetch -q --prune origin
        head -n "${CLICKHOUSE_GIT_PR_BATCH:-2000}" "$d/todo.tsv" > "$b/todo.tsv"
        log "$(wc -l < "$d/todo.tsv") pull requests to diff; diffing $(wc -l < "$b/todo.tsv")"

        # Heads. A backfill takes all of refs/pull at once (~25 min the first time); a minute's few
        # are fetched by name, and whatever is still missing - a head force-pushed away since the
        # crawl read it - by hash.
        cut -f2 "$b/todo.tsv" | git -C "$PR_REPO" cat-file --batch-check='%(objectname) %(objecttype)' \
            | awk '$2 != "commit" { print $1 }' > "$b/missing-heads.tsv"
        if [ "$(wc -l < "$b/missing-heads.tsv")" -gt 500 ]; then
            log "fetching the heads of all pull requests"
            git -C "$PR_REPO" fetch -q origin '+refs/pull/*/head:refs/pull/*/head'
        elif [ -s "$b/missing-heads.tsv" ]; then
            grep -F -f "$b/missing-heads.tsv" "$b/todo.tsv" | cut -f1 | sed 's|.*|+refs/pull/&/head:refs/pull/&/head|' \
                | xargs -r git -C "$PR_REPO" fetch -q --negotiation-tip=refs/remotes/origin/master origin 2>/dev/null || true
        fi
        # Merge commits, and base commits of base branches that are gone (the robot's
        # backport/X.Y/<n> branches are deleted once the backport is merged).
        git -C "$PR_REPO" for-each-ref --format='%(refname:lstrip=3)' refs/remotes/origin > "$b/branches.tsv"
        { cut -f2 "$b/todo.tsv"
          cut -f3 "$b/todo.tsv"
          awk -F'\t' -v branches="$b/branches.tsv" 'BEGIN { while ((getline x < branches) > 0) have[x] = 1 }
                                                    $6 != "OPEN" || !($4 in have) { print $5 }' "$b/todo.tsv"
        } | { grep . || true; } > "$b/needed.tsv"
        pr_fetch_by_hash "$b/needed.tsv" "$d"
        git -C "$PR_REPO" cat-file --batch-check='%(objectname) %(objecttype)' < "$b/needed.tsv" \
            | awk '$2 == "commit" { print $1 }' > "$b/commits.tsv"

        # The base, first that exists: for a pull request that is closed or merged, the base commit
        # GitHub last reported (baseRefOid) - its branch has moved on or is gone - which is what
        # GitHub's own counts are against; then the first parent of the merge commit, unless the
        # merge commit is the head itself - GitHub fast-forwarded the base branch to a head that
        # had merged the base in, and its first parent is the branch's own previous commit (555
        # files for pull request 107565, which changes 1). The two agree for 389 of 389 sampled
        # merged pull requests; where they differ, baseRefOid is right: criss-cross merges (542
        # files against mc^1 for 67141, 4 on GitHub and against baseRefOid). For an open pull
        # request the tip of its base branch; then baseRefOid; master, if that is the base
        # branch. Otherwise there is no base and no rows:
        # the robot's cherry-pick pull requests
        # into deleted backport/X.Y/<n> branches whose commits GitHub no longer has (the backport
        # pull request into X.Y carries the same change). Not the release branch a backport/X.Y/<n>
        # base was cut from: a cherry-pick branch starts at the original merge commit on master, so
        # against X.Y its diff is all of master since the branch point - 88,000 files for 33 lines.
        ch_local --query "
            WITH (SELECT groupArray(c) FROM file('$b/commits.tsv', TSV, 'c String')) AS commits,
                 (SELECT groupArray(x) FROM file('$b/branches.tsv', TSV, 'x String')) AS branches
            SELECT number, head, mc, base_ref,
                   multiIf(state != 'OPEN' AND base_oid != '' AND has(commits, base_oid), base_oid,
                           mc != '' AND mc != head AND has(commits, mc), mc || '^1',
                           has(branches, base_ref), 'origin/' || base_ref,
                           base_oid != '' AND has(commits, base_oid), base_oid,
                           base_ref = 'master', 'origin/master',
                           '')
            FROM file('$b/todo.tsv', TSV, 'number UInt32, head String, mc String, base_ref String, base_oid String, state String')
            FORMAT TSV" > "$b/in.tsv"
        python3 "$DATASET_DIR/pr_diffs.py" --repo "$PR_REPO" --rows "$b/files.tsv" --lines "$b/lines.tsv" \
            --commits "$b/commits-rows.tsv" --done "$b/done.tsv" --jobs "${CLICKHOUSE_GIT_PR_JOBS:-8}" < "$b/in.tsv"

        # Replaced: the pull requests that got an answer (rows, or definitely none). One that failed
        # keeps the rows it had, out of date, until it is diffed again.
        awk -F'\t' '$5 == "ok" || $5 == "no base" { print $1 }' "$b/done.tsv" > "$b/processed.tsv"
        if [ -s "$b/processed.tsv" ]; then
            pr_replace clickhouse_pr_line_changes "$PR_LINE_COLUMNS" "$b/lines.tsv" "$b/processed.tsv"
            pr_replace clickhouse_pr_file_changes "$PR_FILE_COLUMNS" "$b/files.tsv" "$b/processed.tsv"
            # Last: it is what says a pull request is done (see have.tsv).
            pr_replace clickhouse_pr_commits "$PR_COMMIT_COLUMNS" "$b/commits-rows.tsv" "$b/processed.tsv"
        fi
        # What leaves no commits, and errors, are remembered; what is in the tables is known from them.
        cat "$d/done.tsv" "$b/done.tsv" \
            | awk -F'\t' '$5 == "no base" || ($5 == "ok" && $7 == 0) || $5 ~ /^error/' > "$d/done.tsv.tmp"
        mv "$d/done.tsv.tmp" "$d/done.tsv"
        if [ -s "$d/redo.tsv" ]; then
            grep -vxF -f "$b/processed.tsv" "$d/redo.tsv" > "$d/redo.tsv.tmp" || true
            mv "$d/redo.tsv.tmp" "$d/redo.tsv"
        fi
        log "$(grep -c . "$b/processed.tsv" || true) pull requests updated, $(grep -c $'\terror' "$b/done.tsv" || true) errors"
    done
}

# pr_replace <table> <columns> <new rows> <processed numbers>: the partitions of the processed pull
# requests, rebuilt from their other pull requests' rows and the new ones. A partition left with
# no rows at all is dropped, which replace_partitions_from_staging would not do.
pr_replace() {
    local t="$1" cols="$2" rows="$3" processed="$4" s parts p
    parts="$(awk '{ print int($1 / 1000) }' "$processed" | sort -un | paste -sd,)"
    s="$(create_staging "$t")"
    ch --multiquery --query "
        CREATE TEMPORARY TABLE processed (number UInt32);
        INSERT INTO processed FROM INFILE '$processed' FORMAT TSV;
        INSERT INTO \`$DB\`.\`$s\` ($cols) SELECT $cols FROM \`$DB\`.\`$t\`
            WHERE intDiv(number, 1000) IN ($parts) AND number NOT IN processed;"
    [ ! -s "$rows" ] || ch --query "INSERT INTO \`$DB\`.\`$s\` ($cols) FORMAT TSV" < "$rows"
    local staged; staged="$(ch_query "SELECT DISTINCT partition_id FROM system.parts WHERE database = '$DB' AND table = '$s' AND active")"
    # Not compacted first: at most two parts per partition, the kept rows and the new ones, and
    # waiting for merges of thirty partitions took nine minutes a table.
    COMPACT_STAGING_MAX_PARTS=1000000 replace_partitions_from_staging "$t" "$s"
    for p in ${parts//,/ }; do
        grep -qx "$p" <<<"$staged" || ch_query "ALTER TABLE \`$DB\`.\`$t\` DROP PARTITION ID '$p' $DROP_LIMITS" 2>/dev/null || true
    done
}

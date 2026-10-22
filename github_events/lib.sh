# GitHub events, from two archives that have to be merged.
#
# GH ARCHIVE STOPPED BEING COMPLETE. Event fidelity has been degrading since about the start of
# 2026 (igrigorik/gharchive.org#310, #320, #323) and by October the loss is most of the data:
# for 2026-10-21 hour 0, data.gharchive.org serves 11.5 MB where OpenDigger serves 433 MB.
# Measured over six sample hours the ratio runs 2.7x in early September to 41x in mid-October.
#
# So there are two sources, with the same filename convention and the same JSON:
#
#   gharchive    https://data.gharchive.org/YYYY-MM-DD-H.json.gz          2011-02 onwards
#   opendigger   https://gharchive.open-digger.cn/YYYY-MM-DD-H.json.gz    2026-09-06 onwards
#
# OPENDIGGER IS SERVED FROM ONE SMALL MACHINE AND MUST BE TREATED GENTLY. Its maintainer moved it
# off object storage onto an ECS instance capped at 5 Mbit/s for everyone, because the egress bill
# was unsustainable, and said the cap is not temporary (#323, 2026-10-22). Measured from here the
# same day: 2,727 and 3,330 bytes per second, sustained. ONE CONNECTION AT A TIME, and do not
# raise GHE_OD_JOBS - the pipe is shared with every other consumer of this archive and it is
# already saturated. At that rate a 433 MB hourly file is a day and a half, which is why a
# per-file time budget exists and why an hour may be loaded from GH Archive alone and topped up
# later rather than blocking the table.
#
# THE MERGE KEY IS THE EVENT id, AND GH ARCHIVE WINS TIES ON PURPOSE. Both archives poll the same
# public Events API, so the same event has the same id in both. Deduplication keeps one row per
# id and attributes it to gharchive when both had it, which makes source = 'opendigger' mean
# exactly "GH Archive is missing this event" - the measurement the merge is for.
#
# THE OLD FORMAT HAS NO EVENT id. 2012 through 2014 use actor_attributes/repository and carry no
# id field at all (February 2011 does, and everything from 2015 does). Those rows get id = 0 and
# are not deduplicated, which costs nothing: the second archive starts in September 2026.
#
# THE S3 MIRROR ONLY GOES BACK TO 2015. The ClickHouse mirror used by the monthly backfill holds
# 2015-01 onwards (8,760 files a year, 2015 through 2026); 2011-2014 are only at data.gharchive.org
# and are fetched hour by hour, which is why GHA_FROM defaults to 2015 for the mirror path.

GHA="https://data.gharchive.org"
GHA_MIRROR="https://clickhouse-public-datasets.s3.amazonaws.com/gharchive/original"
GHE_OD="${GHE_OD:-https://gharchive.open-digger.cn}"
# The first hour OpenDigger published. Nothing before this exists there.
GHE_OD_FROM="${GHE_OD_FROM:-2026-09-06 00:00:00}"
# Seconds to let one OpenDigger file take before giving up and loading the hour without it.
# Generous because the server is slow, bounded because the loader must not wedge.
GHE_OD_TIMEOUT="${GHE_OD_TIMEOUT:-5400}"
# Never more than one connection to OpenDigger. See above.
GHE_OD_JOBS=1

# The JSON structure read from GH Archive files (both the old 2011-2014 format and the current one).
#
# EVERY NUMERIC ID IS READ AS Nullable(String) AND CAST LATER. GitHub sends the event id as a JSON
# string and every other id as a number, and a few of the old files disagree with themselves about
# which; reading them all as strings and converting with toUInt64OrZero is the only spelling that
# survives both. gravatar_id and node_id are deliberately not read - the first is an empty string
# on every modern event, the second is base64 of the type and the number already here.
GHA_STRUCT="
    id Nullable(String), type Nullable(String),
    actor Tuple(login Nullable(String), id Nullable(String)), actor_attributes Tuple(login Nullable(String)),
    repo Tuple(name Nullable(String), id Nullable(String)),
    repository Tuple(owner Nullable(String), name Nullable(String), id Nullable(String)),
    org Tuple(login Nullable(String), id Nullable(String)),
    created_at DateTime,
    payload Tuple(
        updated_at Nullable(DateTime), action Nullable(String), ref Nullable(String), ref_type Nullable(String),
        number Nullable(Int64), size Nullable(Int64), distinct_size Nullable(Int64),
        push_id Nullable(String), repository_id Nullable(String),
        forkee Tuple(id Nullable(String)),
        assignee Tuple(login Nullable(String), id Nullable(String)),
        assignees Array(Tuple(login Nullable(String), id Nullable(String))),
        comment Tuple(updated_at Nullable(DateTime), id Nullable(String), body Nullable(String), path Nullable(String), position Nullable(String), line Nullable(String),
            user Tuple(login Nullable(String), id Nullable(String)), diff_hunk Nullable(String), original_position Nullable(String), commit_id Nullable(String), original_commit_id Nullable(String),
            in_reply_to_id Nullable(String), pull_request_review_id Nullable(String)),
        issue Tuple(updated_at Nullable(DateTime), closed_at Nullable(DateTime), id Nullable(String), body Nullable(String), user Tuple(login Nullable(String), id Nullable(String)), number Nullable(Int64), title Nullable(String),
            labels Array(Tuple(name Nullable(String), id Nullable(String))), state Nullable(String), locked Nullable(String),
            assignee Tuple(login Nullable(String), id Nullable(String)), assignees Array(Tuple(login Nullable(String), id Nullable(String))),
            milestone Tuple(id Nullable(String)),
            comments Nullable(Int64), author_association Nullable(String)),
        pull_request Tuple(updated_at Nullable(DateTime), closed_at Nullable(DateTime), merged_at Nullable(DateTime), merged_commit_sha Nullable(String), id Nullable(String), body Nullable(String),
            user Tuple(login Nullable(String), id Nullable(String)), number Nullable(Int64), title Nullable(String),
            labels Array(Tuple(name Nullable(String), id Nullable(String))), state Nullable(String), locked Nullable(String),
            assignee Tuple(login Nullable(String), id Nullable(String)), assignees Array(Tuple(login Nullable(String), id Nullable(String))),
            milestone Tuple(id Nullable(String)),
            comments Nullable(Int64), review_comments Nullable(Int64), author_association Nullable(String),
            requested_reviewers Array(Tuple(login Nullable(String), id Nullable(String))), requested_teams Array(Tuple(name Nullable(String), id Nullable(String))),
            head Tuple(ref Nullable(String), sha Nullable(String), repo Tuple(id Nullable(String))),
            base Tuple(ref Nullable(String), sha Nullable(String), repo Tuple(id Nullable(String))),
            merged Nullable(String), mergeable Nullable(String), rebaseable Nullable(String), maintainer_can_modify Nullable(String), mergeable_state Nullable(String),
            merged_by Tuple(login Nullable(String), id Nullable(String)), commits Nullable(Int64), additions Nullable(Int64), deletions Nullable(Int64), changed_files Nullable(Int64)),
        review Tuple(id Nullable(String), body Nullable(String), author_association Nullable(String), state Nullable(String),
            user Tuple(login Nullable(String), id Nullable(String))),
        release Tuple(id Nullable(String), body Nullable(String), tag_name Nullable(String), name Nullable(String),
            author Tuple(login Nullable(String), id Nullable(String))),
        member Nullable(String))"

# The enum members the table actually has, generated from github_events.sql and used below to
# map anything GitHub invents next onto the fallback member instead of failing the insert.
# Keep in step with the schema - the monitor counts fallback rows so drift shows up as a number.
GHA_ENUM_EVENT_TYPE="['CommitCommentEvent', 'CreateEvent', 'DeleteEvent', 'ForkEvent', 'GollumEvent', 'IssueCommentEvent', 'IssuesEvent', 'MemberEvent', 'PublicEvent', 'PullRequestEvent', 'PullRequestReviewCommentEvent', 'PushEvent', 'ReleaseEvent', 'SponsorshipEvent', 'WatchEvent', 'GistEvent', 'FollowEvent', 'DownloadEvent', 'PullRequestReviewEvent', 'ForkApplyEvent', 'Event', 'TeamAddEvent']"
GHA_ENUM_ACTION="['none', 'created', 'added', 'edited', 'deleted', 'opened', 'closed', 'reopened', 'assigned', 'unassigned', 'labeled', 'unlabeled', 'review_requested', 'review_request_removed', 'synchronize', 'started', 'published', 'update', 'create', 'fork', 'merged', 'forked', 'updated', 'dismissed', 'resolved', 'unresolved', 'pinned', 'unpinned', 'locked', 'unlocked', 'transferred', 'milestoned', 'demilestoned', 'converted_to_draft', 'ready_for_review', 'auto_merge_enabled', 'auto_merge_disabled', 'enqueued', 'dequeued', 'typed', 'untyped', 'prereleased', 'released', 'deleted_branch', 'renamed', 'converted', 'reviewed']"
GHA_ENUM_REF_TYPE="['none', 'branch', 'tag', 'repository', 'unknown']"
GHA_ENUM_STATE="['none', 'open', 'closed']"
GHA_ENUM_AUTHOR_ASSOCIATION="['NONE', 'CONTRIBUTOR', 'OWNER', 'COLLABORATOR', 'MEMBER', 'MANNEQUIN', 'FIRST_TIME_CONTRIBUTOR', 'FIRST_TIMER']"
GHA_ENUM_MERGEABLE_STATE="['unknown', 'dirty', 'clean', 'unstable', 'draft', 'blocked', 'behind', 'has_hooks']"
GHA_ENUM_REVIEW_STATE="['none', 'approved', 'changes_requested', 'commented', 'dismissed', 'pending']"

# gha_enum <expression> <column> - the expression, clamped to the column's enum members.
gha_enum() {
    local known fb
    known="$(eval echo \"\$GHA_ENUM_$(echo "$2" | tr a-z A-Z)\")"
    case "$2" in
        event_type) fb='Event' ;;
        action) fb='none' ;;
        ref_type) fb='none' ;;
        state) fb='none' ;;
        author_association) fb='NONE' ;;
        mergeable_state) fb='unknown' ;;
        review_state) fb='none' ;;
        *) die "no enum fallback defined for $2" ;;
    esac
    printf "transform(COALESCE(%s, '%s'), %s, %s, '%s')" "$1" "$fb" "$known" "$known" "$fb"
}
# gha_select <table function> <file_time expression> <source>
#
# The 80 columns of github_events, in the table's own order - ch_insert_local inserts positionally.
#
# EVERY ID GOES THROUGH toUInt64OrZero. The event id arrives as a JSON string, the rest as JSON
# numbers, the old format omits most of them, and an absent id has to become 0 rather than NULL
# because the columns are not Nullable. One spelling handles all four cases.
gha_select() {
    cat <<SQL
SELECT
    ifNull(toUInt64OrZero(id), 0) AS id,
    '$3' AS source,
    $2 AS file_time,
    $(gha_enum 'type' event_type) AS event_type,
    ifNull(COALESCE(actor.login, actor_attributes.login), '') AS actor_login,
    ifNull(toUInt64OrZero(actor.id), 0) AS actor_id,
    ifNull(COALESCE(repo.name, repository.owner || '/' || repository.name), '') AS repo_name,
    ifNull(toUInt64OrZero(COALESCE(repo.id, repository.id)), 0) AS repo_id,
    ifNull(org.login, '') AS org_login,
    ifNull(toUInt64OrZero(org.id), 0) AS org_id,
    ifNull(created_at, toDateTime(0)) AS created_at,
    ifNull(COALESCE(payload.updated_at, payload.comment.updated_at, payload.issue.updated_at, payload.pull_request.updated_at), toDateTime(0)) AS updated_at,
    $(gha_enum 'payload.action' action) AS action,
    ifNull(toUInt64OrZero(payload.comment.id), 0) AS comment_id,
    ifNull(toUInt64OrZero(payload.comment.in_reply_to_id), 0) AS comment_in_reply_to_id,
    ifNull(toUInt64OrZero(payload.comment.pull_request_review_id), 0) AS comment_review_id,
    ifNull(COALESCE(payload.review.body, payload.comment.body, payload.issue.body, payload.pull_request.body, payload.release.body), '') AS body,
    ifNull(payload.comment.path, '') AS path,
    toInt32OrZero(ifNull(payload.comment.position, '')) AS position,
    toInt32OrZero(ifNull(payload.comment.line, '')) AS line,
    ifNull(payload.ref, '') AS ref,
    $(gha_enum 'payload.ref_type' ref_type) AS ref_type,
    ifNull(COALESCE(payload.comment.user.login, payload.issue.user.login, payload.pull_request.user.login), '') AS creator_user_login,
    ifNull(toUInt64OrZero(COALESCE(payload.comment.user.id, payload.issue.user.id, payload.pull_request.user.id)), 0) AS creator_user_id,
    ifNull(toUInt64OrZero(payload.issue.id), 0) AS issue_id,
    ifNull(toUInt64OrZero(payload.pull_request.id), 0) AS pull_request_id,
    ifNull(COALESCE(payload.issue.number, payload.pull_request.number, payload.number), 0) AS number,
    ifNull(COALESCE(payload.issue.title, payload.pull_request.title), '') AS title,
    arrayMap(x -> tupleElement(x, 'name'), payload.issue.labels || payload.pull_request.labels) AS labels,
    arrayMap(x -> toUInt64OrZero(tupleElement(x, 'id')), payload.issue.labels || payload.pull_request.labels) AS label_ids,
    ifNull(toUInt64OrZero(COALESCE(payload.issue.milestone.id, payload.pull_request.milestone.id)), 0) AS milestone_id,
    $(gha_enum 'COALESCE(payload.issue.state, payload.pull_request.state)' state) AS state,
    toUInt8(ifNull(COALESCE(payload.issue.locked, payload.pull_request.locked), '') IN ('true', '1')) AS locked,
    ifNull(COALESCE(payload.issue.assignee.login, payload.pull_request.assignee.login), '') AS assignee,
    ifNull(toUInt64OrZero(COALESCE(payload.issue.assignee.id, payload.pull_request.assignee.id)), 0) AS assignee_id,
    arrayMap(x -> tupleElement(x, 'login'), payload.issue.assignees || payload.pull_request.assignees) AS assignees,
    arrayMap(x -> toUInt64OrZero(tupleElement(x, 'id')), payload.issue.assignees || payload.pull_request.assignees) AS assignee_ids,
    ifNull(COALESCE(payload.issue.comments, payload.pull_request.comments), 0) AS comments,
    $(gha_enum 'COALESCE(payload.review.author_association, payload.issue.author_association, payload.pull_request.author_association)' author_association) AS author_association,
    ifNull(COALESCE(payload.issue.closed_at, payload.pull_request.closed_at), toDateTime(0)) AS closed_at,
    ifNull(payload.pull_request.merged_at, toDateTime(0)) AS merged_at,
    ifNull(payload.pull_request.merged_commit_sha, '') AS merge_commit_sha,
    arrayMap(x -> tupleElement(x, 'login'), payload.pull_request.requested_reviewers) AS requested_reviewers,
    arrayMap(x -> toUInt64OrZero(tupleElement(x, 'id')), payload.pull_request.requested_reviewers) AS requested_reviewer_ids,
    arrayMap(x -> tupleElement(x, 'name'), payload.pull_request.requested_teams) AS requested_teams,
    arrayMap(x -> toUInt64OrZero(tupleElement(x, 'id')), payload.pull_request.requested_teams) AS requested_team_ids,
    ifNull(payload.pull_request.head.ref, '') AS head_ref,
    ifNull(payload.pull_request.head.sha, '') AS head_sha,
    ifNull(toUInt64OrZero(payload.pull_request.head.repo.id), 0) AS head_repo_id,
    ifNull(payload.pull_request.base.ref, '') AS base_ref,
    ifNull(payload.pull_request.base.sha, '') AS base_sha,
    ifNull(toUInt64OrZero(payload.pull_request.base.repo.id), 0) AS base_repo_id,
    toUInt8(ifNull(payload.pull_request.merged, '') IN ('true', '1')) AS merged,
    toUInt8(ifNull(payload.pull_request.mergeable, '') IN ('true', '1')) AS mergeable,
    toUInt8(ifNull(payload.pull_request.rebaseable, '') IN ('true', '1')) AS rebaseable,
    $(gha_enum 'payload.pull_request.mergeable_state' mergeable_state) AS mergeable_state,
    ifNull(payload.pull_request.merged_by.login, '') AS merged_by,
    ifNull(toUInt64OrZero(payload.pull_request.merged_by.id), 0) AS merged_by_id,
    ifNull(payload.pull_request.review_comments, 0) AS review_comments,
    toUInt8(ifNull(payload.pull_request.maintainer_can_modify, '') IN ('true', '1')) AS maintainer_can_modify,
    ifNull(payload.pull_request.commits, 0) AS commits,
    ifNull(payload.pull_request.additions, 0) AS additions,
    ifNull(payload.pull_request.deletions, 0) AS deletions,
    ifNull(payload.pull_request.changed_files, 0) AS changed_files,
    ifNull(payload.comment.diff_hunk, '') AS diff_hunk,
    toUInt32OrZero(ifNull(payload.comment.original_position, '')) AS original_position,
    ifNull(payload.comment.commit_id, '') AS commit_id,
    ifNull(payload.comment.original_commit_id, '') AS original_commit_id,
    ifNull(payload.size, 0) AS push_size,
    ifNull(payload.distinct_size, 0) AS push_distinct_size,
    ifNull(toUInt64OrZero(payload.push_id), 0) AS push_id,
    ifNull(startsWith(payload.member, '{') ? JSONExtractString(payload.member, 'login') : payload.member, '') AS member_login,
    ifNull(startsWith(payload.member, '{') ? JSONExtractUInt(payload.member, 'id') : 0, 0) AS member_id,
    ifNull(payload.release.tag_name, '') AS release_tag_name,
    ifNull(payload.release.name, '') AS release_name,
    ifNull(toUInt64OrZero(payload.release.id), 0) AS release_id,
    ifNull(toUInt64OrZero(payload.release.author.id), 0) AS release_author_id,
    $(gha_enum 'payload.review.state' review_state) AS review_state,
    ifNull(toUInt64OrZero(payload.review.id), 0) AS review_id,
    ifNull(toUInt64OrZero(payload.forkee.id), 0) AS forkee_id
FROM $1
SQL
}

GHA_SETTINGS="date_time_input_format = 'best_effort', input_format_allow_errors_ratio = 0.01, input_format_allow_errors_num = 1000, input_format_skip_unknown_fields = 1, input_format_import_nested_json = 1, input_format_null_as_default = 1"

# gha_hour_file <YYYY-MM-DD HH:00:00> -> 2015-01-01-0.json.gz
gha_hour_file() { sql_scalar "formatDateTime(toDateTime('$1'), '%Y-%m-%d') || '-' || toString(toHour(toDateTime('$1'))) || '.json.gz'"; }

# ghe_file <YYYY-MM-DD HH:00:00> -> 2015-01-01-0.json.gz  (both archives name files the same way)
ghe_file() { sql_scalar "formatDateTime(toDateTime('$1'), '%Y-%m-%d') || '-' || toString(toHour(toDateTime('$1'))) || '.json.gz'"; }

# ghe_has_opendigger <YYYY-MM-DD HH:00:00> - 1 if OpenDigger should have this hour.
ghe_has_opendigger() { sql_scalar "toDateTime('$1') >= toDateTime('$GHE_OD_FROM')"; }

# ghe_fetch_opendigger <hour> <dest> - one file, one connection, bounded.
#
# RETURNS NON-ZERO RATHER THAN DYING, because a failure here must not stop the hour. The server
# is a single 5 Mbit/s machine shared by every consumer of this archive (see the header), so a
# timeout is the expected case, not an exception: the caller loads the hour from GH Archive alone
# and marks it pending for a later top-up.
ghe_fetch_opendigger() {
    local t="$1" dest="$2" f started elapsed bytes
    f="$(ghe_file "$t")"
    started="$(date +%s)"
    if ! curl -sS -L --max-time "$GHE_OD_TIMEOUT" --fail "$GHE_OD/$f" -o "$dest" 2>/dev/null; then
        elapsed=$(( $(date +%s) - started ))
        rm -f "$dest"
        warn "opendigger $f: no file after ${elapsed}s (budget ${GHE_OD_TIMEOUT}s)"
        return 1
    fi
    # A truncated gzip is the other way this fails, and it fails silently: the JSON reader stops
    # early and the hour looks thin rather than broken.
    if ! gzip -t "$dest" 2>/dev/null; then
        bytes="$(stat -c%s "$dest" 2>/dev/null || echo 0)"
        warn "opendigger $f: $bytes bytes and not a complete gzip; discarding"
        rm -f "$dest"
        return 1
    fi
    log "opendigger $f: $(printf "%'d" "$(stat -c%s "$dest")") bytes in $(( $(date +%s) - started ))s"
}

# ghe_merged_select <hour> <gharchive file> [opendigger file]
#
# THE UNION IS ASYMMETRIC ON PURPOSE. Every GH Archive row is kept; an OpenDigger row is kept only
# when GH Archive does not already have that event id. So a row's `source` is 'opendigger' exactly
# when GH Archive lost the event, which is the measurement this dataset exists to make - and the
# ledger's overlap figure falls out of the three counts without a second pass.
#
# `id = 0 OR id NOT IN (...)` rather than just the NOT IN, because an event with no id must never
# be matched against another event with no id. OpenDigger starts in September 2026 and everything
# then has an id, so this is a guard rather than a live case - but a silent 1-to-many collision on
# id 0 would delete most of an hour.
ghe_merged_select() {
    local t="$1" gha="${2:-}" od="${3:-}" gsel osel
    [ -n "$gha" ] || [ -n "$od" ] || die "ghe_merged_select called with no files"
    if [ -n "$od" ]; then
        osel="$(gha_select "file('$od', JSONEachRow, '$GHA_STRUCT')" "toDateTime('$t')" opendigger)"
    fi
    # Only OpenDigger has this hour: nothing to deduplicate against.
    [ -n "$gha" ] || { printf '%s\n' "$osel"; return; }
    gsel="$(gha_select "file('$gha', JSONEachRow, '$GHA_STRUCT')" "toDateTime('$t')" gharchive)"
    [ -n "$od" ] || { printf '%s\n' "$gsel"; return; }
    cat <<SQL
$gsel
UNION ALL
SELECT * FROM ($osel)
WHERE id = 0 OR id NOT IN (
    SELECT toUInt64OrZero(id) FROM file('$gha', JSONEachRow, 'id Nullable(String)') WHERE id IS NOT NULL
)
SQL
}

# ghe_count <file> - events in one hourly file.
ghe_count() {
    clickhouse local --query "SELECT count() FROM file('$1', JSONEachRow, 'id Nullable(String)')" 2>/dev/null || echo 0
}

# ghe_ledger <hour> <sources csv> <gha events> <od events> <merged> <pending> <gha bytes> <od bytes> <query id>
#
# overlap is derived rather than counted: merged = gha + od - overlap by construction, so the one
# number the insert already reports gives the other for free.
ghe_ledger() {
    local t="$1" srcs="$2" g="$3" o="$4" m="$5" pending="$6" gb="$7" ob="$8" qid="$9" overlap
    overlap=$(( g + o - m ))
    [ "$overlap" -ge 0 ] || overlap=0
    ch_query "INSERT INTO \`$DB\`.github_events_hours
        (file_time, sources, gharchive_events, opendigger_events, overlap_events, merged_events,
         opendigger_pending, gharchive_bytes, opendigger_bytes, insert_query_id, loaded_at)
        VALUES (toDateTime('$t'), [$srcs], $g, $o, $overlap, $m, $pending, $gb, $ob, '$qid', now())" >/dev/null
}

# ghe_load_hour <hour> - fetch both archives, merge, insert, record. Returns non-zero if GH
# Archive itself is missing, which is the caller's signal to wait or to skip.
ghe_load_hour() {
    local t="$1" f gha od qid rows gcount ocount gbytes obytes srcs pending year
    f="$(ghe_file "$t")"
    year="$(sql_scalar "formatDateTime(toDateTime('$t'), '%Y')")"
    gha="$WORK_DIR/gha-$f"; od="$WORK_DIR/od-$f"
    rm -f "$gha" "$od"

    # NEITHER ARCHIVE IS REQUIRED, AND THAT IS THE POINT. GH Archive is the one that has been
    # losing data, so an hour it never published is exactly an hour OpenDigger may still have;
    # treating GH Archive as mandatory would discard the better source. The hour fails only when
    # both come back empty.
    gcount=0; gbytes=0; ocount=0; obytes=0; pending=0; srcs=""
    if url_exists "$GHA/$f"; then
        fetch "$GHA/$f" "$gha"
        gbytes="$(stat -c%s "$gha")"
        r2_upload "$gha" "$(r2_raw_prefix "gharchive/$year/$f")"
        gcount="$(ghe_count "$gha")"
        srcs="'gharchive'"
    else
        rm -f "$gha"
    fi

    if [ "$(ghe_has_opendigger "$t")" = 1 ]; then
        if ghe_fetch_opendigger "$t" "$od"; then
            obytes="$(stat -c%s "$od")"
            ocount="$(ghe_count "$od")"
            srcs="${srcs:+$srcs, }'opendigger'"
            # Mirrored too: this bucket serves anonymously with no egress charge, which is the
            # thing OpenDigger's maintainer asked for in igrigorik/gharchive.org#323.
            r2_upload "$od" "$(r2_raw_prefix "opendigger/$year/$f")"
        else
            pending=1
        fi
    fi
    [ "$gcount" -gt 0 ] || [ "$ocount" -gt 0 ] || { rm -f "$gha" "$od"; return 1; }

    qid="ghe-$(sql_scalar "formatDateTime(toDateTime('$t'), '%Y%m%d%H')")-$(date -u +%s)"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local github_events \
            "$(ghe_merged_select "$t" "$([ "$gcount" -gt 0 ] && echo "$gha")" "$([ "$ocount" -gt 0 ] && echo "$od")")" \
            --date_time_input_format best_effort --input_format_allow_errors_ratio 0.01 \
            --input_format_allow_errors_num 1000 --input_format_skip_unknown_fields 1 \
            --input_format_import_nested_json 1 --input_format_null_as_default 1; then
        warn "$f: the insert failed"
        drop_parts_of github_events "$qid"
        rm -f "$gha" "$od"
        return 2
    fi
    rows="$(inserted_rows "$qid")"
    rm -f "$gha" "$od"

    # Every event from at least one archive must land. Anything else means the union dropped rows.
    if [ "${rows:-0}" -lt "$gcount" ] || [ "${rows:-0}" -gt $(( gcount + ocount )) ]; then
        warn "$f: $rows rows inserted, expected between $gcount and $(( gcount + ocount )); undoing"
        drop_parts_of github_events "$qid"
        return 2
    fi

    ghe_ledger "$t" "$srcs" "$gcount" "$ocount" "$rows" "$pending" "$gbytes" "$obytes" "$qid"
    if [ "$ocount" -gt 0 ]; then
        log "$f: $(printf "%'d" "$rows") events (gharchive $(printf "%'d" "$gcount"), opendigger $(printf "%'d" "$ocount"), $(printf "%'d" $(( gcount + ocount - rows ))) in both)"
    else
        log "$f: $(printf "%'d" "$rows") events (gharchive only$([ "$pending" = 1 ] && echo ', opendigger pending'))"
    fi
}

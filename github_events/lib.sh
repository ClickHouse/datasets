# GitHub events, from the hourly archive and from the firehose directly.
#
# GH ARCHIVE STOPPED BEING COMPLETE. Event fidelity has been degrading since about the start of
# 2026 (igrigorik/gharchive.org#310, #312, #320, #323) and by October the loss is most of the
# data: for 2026-10-21 hour 0, data.gharchive.org serves 11.5 MB where a complete capture of the
# same hour runs to several hundred. The archive is still the only source of history, so it
# stays - but for anything current this dataset collects the firehose itself.
#
# TWO SOURCES THAT DO DIFFERENT JOBS:
#
#   gharchive  hourly .json.gz, 2011-02 onwards, incomplete from 2026   -> history
#   firehose   api.github.com/events, polled continuously                -> now
#
# They land in the same table and are deduplicated on the event id, so an hour the archive
# publishes later cannot double up with what the collector already captured. `source` says which.
#
# WHAT THE FIREHOSE ACTUALLY IS, measured rather than assumed (2026-10-23):
#
#   - 100 events a page and THREE PAGES, and that is the server's limit rather than a choice
#     made here. Page 4 answers HTTP 422, "In order to keep the API fast for everyone,
#     pagination is limited for this resource", and per_page does not raise it: asking for 300
#     returns 100 and still reports rel="last" as page 3. That is why GH Archive's own
#     PAGE_LIMIT went from 500 to 100 "per GitHub API requirements". 300 events is the entire
#     buffer the API will ever show; there is no cursor and no replay, so a gap once missed is
#     missed for good. The collector reads the ceiling from the Link header rather than
#     hardcoding it, so a change in either direction is picked up without an edit.
#   - x-poll-interval: 60. GitHub asks for one poll a minute. At the rate GitHub moves, 300
#     events is a few seconds - so honouring that header would capture a percent or two of the
#     stream, and this collector does not honour it. It stays inside the rate limit instead.
#   - A CONDITIONAL REQUEST THAT RETURNS 304 STILL COSTS A REQUEST. This is widely believed to be
#     free and it is not: measured unauthenticated, x-ratelimit-remaining went 58 -> 57 on a 304.
#     So ETags save bandwidth and parse time, not quota, and the only thing that bounds polling
#     rate is the hourly limit.
#   - 60 requests an hour unauthenticated, 5,000 with a token. Sixty an hour is one a minute,
#     which is the x-poll-interval case: USABLE COVERAGE NEEDS A TOKEN IN GITHUB_TOKENS.
#
# See github_events/collect.py for the collector and firehose/run.sh for the knobs.
#
# THE OLD ARCHIVE FORMAT HAS NO EVENT id. 2012 through 2014 use actor_attributes/repository and
# carry no id field at all (February 2011 does, and everything from 2015 does). Those rows get
# id = 0 and are not deduplicated, which costs nothing - the firehose only ever sees today.
#
# THE S3 MIRROR ONLY GOES BACK TO 2015. The ClickHouse mirror used by the monthly backfill holds
# 2015-01 onwards (8,760 files a year, 2015 through 2026); 2011-2014 are only at
# data.gharchive.org and are fetched hour by hour, which is why GHA_FROM defaults to 2015.

GHA="https://data.gharchive.org"
GHA_MIRROR="https://clickhouse-public-datasets.s3.amazonaws.com/gharchive/original"

# OPEN DIGGER IS THE COMPLETE ARCHIVE AGAIN, and it is now the preferred source for every hour
# it covers. It was tried and abandoned on 2026-10-23 because its single instance was capped at
# 5 Mbit/s for all of its users at once - measured 2,727 / 3,271 / 3,330 B/s, which put a 433 MB
# hourly file at about 36 hours and made a backfill impossible. On 2026-10-24 the maintainers
# moved it to a Cloudflare R2 bucket behind gharchive.open-digger.net with no bandwidth cap
# (igrigorik/gharchive.org#323). Re-measured 2026-11-03: 145 MB/s, which is 44,000 times faster
# and puts an hourly file at three seconds.
#
# WHAT IT IS WORTH, measured rather than taken on trust - the same hour from each source:
#
#   2026-10-20 00:00   data.gharchive.org   9,650,647 B     open-digger  478,255,461 B   50x
#   2026-10-20 12:00   data.gharchive.org  12,830,353 B     open-digger  535,322,171 B   42x
#   2026-09-15 06:00   data.gharchive.org  28,203,323 B     open-digger  284,659,875 B   10x
#
# IT DOES NOT GO BACK FAR. Coverage starts 2026-09-06 and 2025-06-10 is a 404, so this does not
# replace GH Archive - it replaces it for the window where GH Archive has been losing most of the
# data. Earlier hours still come from data.gharchive.org, and the hole where GH Archive is
# already degraded but Open Digger does not yet reach (roughly 2026-01 to 2026-09) is a hole
# neither source can fill.
GHA_OD="${GHA_OD:-https://gharchive.open-digger.net}"
GHA_OD_FROM="${GHA_OD_FROM:-2026-09-06 00:00:00}"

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

# ghe_file <YYYY-MM-DD HH:00:00> -> 2015-01-01-0.json.gz
ghe_file() { sql_scalar "formatDateTime(toDateTime('$1'), '%Y-%m-%d') || '-' || toString(toHour(toDateTime('$1'))) || '.json.gz'"; }

# ghe_hour_source <hour> -> "<source name> <base url>"
#
# Open Digger where it reaches and actually has the file, GH Archive otherwise. The existence
# check is not paranoia: the newest hour appears there about forty minutes into the hour after
# it, so the edge of the window is routinely a 404 for a while.
ghe_hour_source() {
    local t="$1"
    if [ "$(sql_scalar "toDateTime('$t') >= toDateTime('$GHA_OD_FROM')")" = 1 ] \
       && url_exists "$GHA_OD/$(ghe_file "$t")"; then
        echo "opendigger $GHA_OD"
    else
        echo "gharchive $GHA"
    fi
}

# ghe_count <file> - events in one hourly file.
ghe_count() {
    clickhouse local --query "SELECT count() FROM file('$1', JSONEachRow, 'id Nullable(String)')" 2>/dev/null || echo 0
}

# ghe_archive_insert <hour> <query id>
#
# THE DEDUP HAS TO RUN ON THE SERVER, which is why this reads the file over the network rather
# than from the copy on disk. The anti-join asks what the table already holds for this hour, and
# the table only exists on the server - the first version ran the SELECT in clickhouse-local and
# produced nothing at all, because `datasets.github_events` is not there. The local copy is still
# downloaded, because it is what gets mirrored to R2 and counted.
#
# THE ARCHIVE NEVER OVERWRITES THE FIREHOSE. An hour the collector already captured will be
# published by GH Archive later, usually with fewer events; inserting it wholesale would double
# every event the two have in common. So archive rows whose id is already in the table for that
# hour are dropped, and `source` stays 'firehose' for them - which makes
# countIf(source = 'gharchive') per hour exactly the events the archive had and the collector
# missed.
#
# `id = 0 OR id NOT IN (...)` rather than the bare NOT IN, because an event with no id
# (2012-2014) must never be matched against another event with no id; a 1-to-many collision on
# id 0 would delete most of an hour.
ghe_archive_insert() {
    local t="$1" qid="$2" src="${3:-gharchive}" base="${4:-$GHA}" f dedup=""
    f="$(ghe_file "$t")"
    # GH ARCHIVE PUBLISHES THE SAME EVENT TWICE SOMETIMES - a known quirk of theirs
    # (igrigorik/gharchive.org#296). LIMIT 1 BY id removes it, but ONLY where ids exist: the
    # 2012-2014 format has none, every row carries id = 0, and one LIMIT 1 BY would collapse a
    # whole hour to a single event.
    [ "$(sql_scalar "toYear(toDateTime('$t')) >= 2015")" = 1 ] && dedup="LIMIT 1 BY id"
    ch_query "INSERT INTO \`$DB\`.github_events ($(ghe_columns))
        SELECT * FROM ($(gha_select "url('$base/$f', JSONEachRow, '$GHA_STRUCT')" "toDateTime('$t')" "$src"))
        WHERE id = 0 OR id NOT IN (
            SELECT id FROM \`$DB\`.github_events
            WHERE file_time = toDateTime('$t') AND id > 0
        )
        $dedup
        SETTINGS $GHA_SETTINGS" --query_id "$qid"
}

# ghe_ledger <hour> <archive events> <inserted> <bytes> <query id>
ghe_ledger() {
    ch_query "INSERT INTO \`$DB\`.github_events_hours
        (file_time, gharchive_events, gharchive_new_events, gharchive_bytes, insert_query_id, source, loaded_at)
        VALUES (toDateTime('$1'), $2, $3, $4, '$5', '${6:-gharchive}', now())" >/dev/null
}

# ghe_load_hour <hour> - mirror the archive's file for this hour and insert what is new.
# Returns 1 if GH Archive has not published it.
ghe_load_hour() {
    local t="$1" f gha qid rows gcount gbytes year src base
    f="$(ghe_file "$t")"
    year="$(sql_scalar "formatDateTime(toDateTime('$t'), '%Y')")"
    read -r src base <<<"$(ghe_hour_source "$t")"
    gha="$WORK_DIR/gha-$f"
    rm -f "$gha"

    url_exists "$base/$f" || return 1
    fetch "$base/$f" "$gha"
    gbytes="$(stat -c%s "$gha")"
    # ONLY GH ARCHIVE'S FILES ARE MIRRORED. Open Digger's are forty to fifty times larger - an
    # hour is about half a gigabyte, so mirroring them is 4 TB a year, a quarter again on top of
    # this whole bucket, for raw JSON whose events are already in the table. Open Digger is
    # itself on durable object storage, so the copy buys little. The small GH Archive files stay
    # mirrored because they always have been and they are cheap.
    [ "$src" = gharchive ] && r2_upload "$gha" "$(r2_raw_prefix "gharchive/$year/$f")"
    gcount="$(ghe_count "$gha")"
    rm -f "$gha"

    qid="ghe-$(sql_scalar "formatDateTime(toDateTime('$t'), '%Y%m%d%H')")-$(date -u +%s)"
    if ! ghe_archive_insert "$t" "$qid" "$src" "$base"; then
        warn "$f: the insert failed"
        drop_parts_of github_events "$qid"
        return 2
    fi
    rows="$(inserted_rows "$qid")"

    if [ "${rows:-0}" -gt "$gcount" ]; then
        warn "$f: $rows rows inserted from a file of $gcount events; undoing"
        drop_parts_of github_events "$qid"
        return 2
    fi

    ghe_ledger "$t" "$gcount" "${rows:-0}" "$gbytes" "$qid" "$src"
    log "$f: $(printf "%'d" "${rows:-0}") new of $(printf "%'d" "$gcount") events from $src"
}

# ghe_wrapper <script path> <query> - a tiny executable that pipes stdin into one query.
#
# WHY A GENERATED SCRIPT AND NOT A COMMAND LINE. The collector is Python and has to reach
# ClickHouse, but the connection details live in config.env behind lib/common.sh's `ch`. Rather
# than teach Python about any of that, bash writes a wrapper that already knows, and Python
# simply pipes into it. The paths are absolute because the wrapper runs from wherever the
# collector happens to be.
ghe_wrapper() {
    local out="$1" query="$2" qf="$1.sql"
    printf '%s' "$query" > "$qf"
    cat > "$out" <<EOF
#!/usr/bin/env bash
# Generated by ghe_wrapper. Reads rows on stdin and inserts them.
set -euo pipefail
source "$REPO_ROOT/lib/common.sh"
load_config
ch --query "\$(cat '$qf')" \\
    --date_time_input_format best_effort --input_format_skip_unknown_fields 1 \\
    --input_format_import_nested_json 1 --input_format_null_as_default 1 \\
    --input_format_allow_errors_ratio 0.01 --input_format_allow_errors_num 1000
EOF
    chmod +x "$out"
}

# ghe_columns - the table's insertable columns, in order, asked of the server rather than parsed
# out of the .sql file. MATERIALIZED columns are excluded because they cannot be inserted into.
ghe_columns() {
    ch_query "SELECT arrayStringConcat(groupArray(name), ', ') FROM (
                SELECT name FROM system.columns
                WHERE database = '$DB' AND table = 'github_events' AND default_kind != 'MATERIALIZED'
                ORDER BY position)"
}

# ghe_firehose_insert <script path>
#
# THE COLLECTOR DOES NO TRANSFORMATION AT ALL. It buffers the raw event JSON exactly as GitHub
# sent it and pipes it here; input() hands that to the same gha_select the archive loaders use,
# so the eighty columns are derived in one place and the firehose cannot drift from the files.
#
# file_time IS THE HOUR OF THE EVENT, not of a file, because a firehose row has no file. That
# keeps the hourly gap and freshness checks meaningful, and puts an event in the hour the archive
# would have filed it in - which is what lets the two sources deduplicate hour by hour.
ghe_firehose_insert() {
    ghe_wrapper "$1" "INSERT INTO \`$DB\`.github_events ($(ghe_columns)) $(gha_select "input('$GHA_STRUCT')" "toStartOfHour(created_at)" firehose) FORMAT JSONEachRow"
}

# ghe_firehose_stats <script path> - the collector's per-minute health lines.
ghe_firehose_stats() {
    ghe_wrapper "$1" "INSERT INTO \`$DB\`.github_events_firehose FORMAT TSV"
}

# ghe_archive_catchup - load every GH Archive hour after the last one loaded, up to an hour ago.
#
# THE ARCHIVE IS THE BACKSTOP, NOT THE SOURCE OF TRUTH, from 2026 onwards: it runs behind and
# incomplete, so whatever its file holds that the collector did not already have is precisely
# what the firehose missed. That difference is what github_events_hours records.
#
# GHE_FROM starts at a given hour instead of after the last one loaded; GHE_UNTIL stops early.
ghe_archive_catchup() {
    local t until_t last f rc
    # THE CURSOR IS THE LEDGER, AND IT LOOKS FOR THE FIRST HOLE RATHER THAN THE HIGH-WATER MARK.
    #
    # Two reasons. The collector writes rows at the current hour, so max(file_time) of the TABLE
    # runs ahead of the archive by however long the collector has been up - using it skipped a
    # week of hourly files the first time both ran together. And a high-water mark over the
    # ledger would still never go back for an hour that was missed, which is how an archive
    # develops a permanent hole nobody notices. Resuming at the earliest hour with no ledger row
    # self-heals both.
    if [ -n "${GHE_FROM:-}" ]; then
        t="$(sql_scalar "toDateTime('$GHE_FROM')")"
    else
        # AN HOUR RECORDED IS NOT NECESSARILY AN HOUR DONE. Everything loaded from GH Archive
        # since early 2026 holds about 2% of that hour's events, so any such hour that Open
        # Digger now covers is treated as a hole and re-read from there; the dedup on event id
        # means the second pass adds only what was missing and costs nothing where it was not.
        t="$(ch_query "
            WITH assumeNotNull((SELECT min(file_time) FROM \`$DB\`.github_events_hours)) AS first_hour,
                 (SELECT groupUniqArray(file_time) FROM \`$DB\`.github_events_hours
                  WHERE source = 'opendigger') AS from_od
            SELECT ifNull((SELECT min(h) FROM (
                       SELECT first_hour + INTERVAL number HOUR AS h
                       FROM numbers(toUInt64(dateDiff('hour', first_hour, now()) + 1))
                       WHERE h NOT IN (SELECT file_time FROM \`$DB\`.github_events_hours)
                          OR (h >= toDateTime('$GHA_OD_FROM') AND NOT has(from_od, h))
                   )), toDateTime(0))")"
        [ -n "$t" ] && [ "$t" != "1970-01-01 00:00:00" ] || {
            warn "the archive ledger is empty or complete; set GHE_FROM to load a specific window"; return 0; }
        log "archive resumes at $t (first hour with no ledger row)"
    fi
    until_t="${GHE_UNTIL:-}"

    while [ "$(sql_scalar "toDateTime('$t') < now() - INTERVAL 1 HOUR")" = 1 ]; do
        [ -z "$until_t" ] || [ "$(sql_scalar "toDateTime('$t') <= toDateTime('$until_t')")" = 1 ] || break
        f="$(ghe_file "$t")"
        rc=0; ghe_load_hour "$t" || rc=$?
        if [ "$rc" = 1 ]; then
            # Not published. Wait, unless it is old enough that it never will - then record an
            # empty hour so the archive cursor does not stall on a permanent hole. The collector
            # may well have the hour regardless; this only moves the archive along.
            if [ "$(sql_scalar "toDateTime('$t') < now() - INTERVAL 3 DAY")" = 1 ]; then
                warn "$f was never published by GH Archive; recording an empty hour"
                ch_query "INSERT INTO \`$DB\`.github_events (id, source, file_time, event_type, created_at)
                          VALUES (0, 'none', toDateTime('$t'), 'Event', toDateTime('$t'))"
                ghe_ledger "$t" 0 0 0 ''
            else
                log "$f not published yet"; break
            fi
        elif [ "$rc" != 0 ]; then
            warn "$f failed to load; leaving it for the next pass"; break
        fi
        t="$(sql_scalar "toDateTime('$t') + INTERVAL 1 HOUR")"
    done
}

# shellcheck shell=bash
# Shared by populate/update/monitor of clickhouse_github. Sourced after lib/common.sh and dataset_init.
#
# Three moving parts:
#   - collect.py reads the GraphQL API and writes JSONEachRow files into $CHG_SPOOL;
#     chg_insert_ready inserts each finished file and deletes it. Every table is a
#     ReplacingMergeTree keyed on GitHub's ids, so a file inserted twice changes nothing.
#   - the Cloudflare Worker (worker/) stores each webhook delivery as one object in a private R2
#     bucket; chg_ingest_webhooks copies them into clickhouse_github_webhooks and turns the ones
#     the API cannot reproduce into events (collect.py webhooks).
#   - chg_reconcile marks comments and reactions deleted when a complete re-read of their thread
#     no longer has them.
#
# Configuration (config.env):
#   CLICKHOUSE_GITHUB_ORG          default ClickHouse
#   CLICKHOUSE_GITHUB_APP_ID       the GitHub App's id
#   CLICKHOUSE_GITHUB_APP_KEY      path to its private key (.pem); without the two, a token
#                                  from GITHUB_TOKENS is used (GraphQL quota is separate from REST)
#   CLICKHOUSE_GITHUB_WEBHOOKS_URL S3 URL of the webhook bucket, e.g.
#                                  https://<account>.r2.cloudflarestorage.com/github-webhooks
#   CLICKHOUSE_GITHUB_WEBHOOKS_KEY_ID / _SECRET   R2 credentials for it (default: R2_ACCESS_KEY_ID /
#                                  R2_SECRET_ACCESS_KEY)

T="\`$DB\`"
CHG_SPOOL="$STATE_DIR/spool"
CHG_STATE="$STATE_DIR/collector.sqlite"
mkdir -p "$CHG_SPOOL"
export CHG_SPOOL CHG_STATE
export CHG_ORG="${CLICKHOUSE_GITHUB_ORG:-ClickHouse}"
if [ -n "${CLICKHOUSE_GITHUB_APP_ID:-}" ] && [ -n "${CLICKHOUSE_GITHUB_APP_KEY:-}" ]; then
    export CHG_APP_ID="$CLICKHOUSE_GITHUB_APP_ID" CHG_APP_KEY_FILE="$CLICKHOUSE_GITHUB_APP_KEY"
fi

chg_python() { python3 "$DATASET_DIR/collect.py" "$@"; }

# Inserts every finished spool file. A file that fails stays for the next round; failing for an
# hour it is set aside as .bad, where the monitor sees it. Returns 1 if any failed.
chg_insert_ready() {
    local f table rc=0
    for f in "$CHG_SPOOL"/*.ready; do
        [ -e "$f" ] || continue
        table="$(basename "$f")"; table="${table%%.*}"
        if ch --input_format_skip_unknown_fields 0 --date_time_input_format best_effort \
              --query "INSERT INTO $T.clickhouse_github_$table FORMAT JSONEachRow" <"$f"; then
            rm -f "$f"
        elif [ -n "$(find "$f" -mmin +60)" ]; then
            mv "$f" "${f%.ready}.bad"
            warn "could not insert $(basename "$f") for an hour; set aside as .bad"
            rc=1
        else
            warn "could not insert $(basename "$f"); keeping it for the next round"
            rc=1
        fi
    done
    return $rc
}

# chg_collect <collect.py args...>
# Runs the collector and inserts its files while it runs, every 30 seconds, and once more at the
# end. The collector is a child with the lock descriptor closed. Returns the collector's status.
chg_collect() {
    local pid rc
    python3 "$DATASET_DIR/collect.py" "$@" 9>&- &
    pid=$!
    # shellcheck disable=SC2064
    trap "kill -TERM $pid 2>/dev/null; wait $pid 2>/dev/null; chg_insert_ready || true" EXIT
    while kill -0 "$pid" 2>/dev/null; do
        sleep 30 &
        wait $! || true
        chg_insert_ready || true
    done
    wait "$pid"; rc=$?
    trap - EXIT
    chg_insert_ready || rc=1
    return $rc
}

# Deletions, found by comparison. For every thread read completely in the last two days, a
# comment or reaction that the table has as present, that was observed before that read, and
# that the read did not find, was deleted in between. The tombstone is the last known row with
# deleted/removed = 1 and the read's time, so FINAL shows it deleted; an event says when it was
# noticed. A deleted thread is not reconciled - nothing reads it any more - but its webhook
# (issues.deleted) is in the events.
chg_reconcile() {
    local reads="
        SELECT repo, number, max(observed_at) AS read_at, argMax(comment_ids, observed_at) AS comment_ids,
               argMax(reaction_ids, observed_at) AS reaction_ids
        FROM $T.clickhouse_github_threads
        WHERE complete AND observed_at >= now() - INTERVAL 2 DAY
        GROUP BY repo, number"
    ch_multi --query "
        INSERT INTO $T.clickhouse_github_events
            (event_id, time, type, source, repo, number, subject_type, subject_id, actor, actor_id, body, observed_at)
        SELECT c.id || ':deleted', r.read_at, 'comment_deleted', 'reconcile', c.repo, c.number, toString(c.type), c.id,
               c.author, c.author_id, c.body, r.read_at
        FROM (SELECT * FROM $T.clickhouse_github_comments FINAL
              WHERE deleted = 0 AND type != 'CommitComment' AND (repo, number) IN (SELECT repo, number FROM ($reads))) AS c
        INNER JOIN ($reads) AS r USING (repo, number)
        WHERE c.observed_at < r.read_at AND NOT has(r.comment_ids, c.id);

        INSERT INTO $T.clickhouse_github_comments
        SELECT c.* REPLACE (1 AS deleted, r.read_at AS observed_at)
        FROM (SELECT * FROM $T.clickhouse_github_comments FINAL
              WHERE deleted = 0 AND type != 'CommitComment' AND (repo, number) IN (SELECT repo, number FROM ($reads))) AS c
        INNER JOIN ($reads) AS r USING (repo, number)
        WHERE c.observed_at < r.read_at AND NOT has(r.comment_ids, c.id);

        INSERT INTO $T.clickhouse_github_events
            (event_id, time, type, source, repo, number, subject_type, subject_id, actor, actor_id, reaction, observed_at)
        SELECT x.id || ':removed', r.read_at, 'reaction_removed', 'reconcile', x.repo, x.number, x.subject_type, x.subject_id,
               x.user, x.user_id, x.content, r.read_at
        FROM (SELECT * FROM $T.clickhouse_github_reactions FINAL
              WHERE removed = 0 AND (repo, number) IN (SELECT repo, number FROM ($reads))) AS x
        INNER JOIN ($reads) AS r USING (repo, number)
        WHERE x.observed_at < r.read_at AND NOT has(r.reaction_ids, x.id);

        INSERT INTO $T.clickhouse_github_reactions
        SELECT x.* REPLACE (1 AS removed, r.read_at AS observed_at)
        FROM (SELECT * FROM $T.clickhouse_github_reactions FINAL
              WHERE removed = 0 AND (repo, number) IN (SELECT repo, number FROM ($reads))) AS x
        INNER JOIN ($reads) AS r USING (repo, number)
        WHERE x.observed_at < r.read_at AND NOT has(r.reaction_ids, x.id);

        INSERT INTO $T.clickhouse_github_issues
        SELECT i.* REPLACE (1 AS deleted, w.deleted_at AS observed_at)
        FROM (SELECT * FROM $T.clickhouse_github_issues FINAL WHERE deleted = 0) AS i
        INNER JOIN (SELECT repo, number, max(received_at) AS deleted_at FROM $T.clickhouse_github_webhooks
                    WHERE event IN ('issues', 'discussion') AND action = 'deleted' AND received_at >= now() - INTERVAL 2 DAY
                    GROUP BY repo, number) AS w USING (repo, number)
        WHERE i.observed_at < w.deleted_at;
    "
}

# The webhook bucket as an s3() table function over a key pattern.
chg_webhooks_s3() {
    local pattern="$1"
    printf "s3('%s/%s', '%s', '%s', 'JSONAsString')" "${CLICKHOUSE_GITHUB_WEBHOOKS_URL%/}" "$pattern" \
        "${CLICKHOUSE_GITHUB_WEBHOOKS_KEY_ID:-${R2_ACCESS_KEY_ID:-}}" \
        "${CLICKHOUSE_GITHUB_WEBHOOKS_SECRET:-${R2_SECRET_ACCESS_KEY:-}}"
}

# Copies the webhook deliveries of the hours from the last one done (less one, for late writes)
# through the current one into clickhouse_github_webhooks, then turns them into events and a
# list of threads to refetch ($WORK_DIR/dirty.tsv, read by `collect.py crawl` via CHG_DIRTY).
# Objects are keyed deliveries/YYYY/MM/DD/HH/<received ms>-<delivery>.json by the Worker, so an
# hour is one glob. Re-reading an hour is harmless: the table and the events are keyed on the
# delivery id.
chg_ingest_webhooks() {
    if [ -z "${CLICKHOUSE_GITHUB_WEBHOOKS_URL:-}" ]; then
        log "CLICKHOUSE_GITHUB_WEBHOOKS_URL is not set; no webhooks to ingest"
        return 0
    fi
    # hours as epoch seconds: `date -d "<ISO> - 1 hour"` can read the "- 1" as a time zone
    local done_through hour now_hour first from
    now_hour=$(( $(date -u +%s) / 3600 * 3600 ))
    done_through="$(state_get webhooks_through "")"
    if [ -z "$done_through" ]; then
        # the first run: everything the bucket has, which is at most since the Worker went live
        first="$(ch_query "SELECT toUnixTimestamp(toStartOfHour(min(parseDateTime64BestEffort(JSONExtractString(json, 'received_at'), 3))))
                           FROM $(chg_webhooks_s3 'deliveries/*/*/*/*/*.json') SETTINGS s3_throw_on_zero_files_match = 0")"
        [ -n "$first" ] && [ "$first" != 0 ] || { log "no webhook deliveries yet"; return 0; }
        done_through="$first"
    fi
    hour=$(( done_through - 3600 ))
    from=$hour
    while [ "$hour" -le "$now_hour" ]; do
        ch_query "
            INSERT INTO $T.clickhouse_github_webhooks
            SELECT JSONExtractString(json, 'delivery_id'), JSONExtractString(json, 'event'), JSONExtractString(json, 'action'),
                   parseDateTime64BestEffort(JSONExtractString(json, 'received_at'), 3),
                   JSONExtractString(json, 'repo'), JSONExtractUInt(json, 'number'), JSONExtractString(json, 'sender'),
                   JSONExtractUInt(json, 'hook_id'), JSONExtractUInt(json, 'installation_id'),
                   JSONExtractString(json, 'payload')
            FROM $(chg_webhooks_s3 "deliveries/$(date -u -d "@$hour" +%Y/%m/%d/%H)/*.json")
            SETTINGS s3_throw_on_zero_files_match = 0" || return 1
        hour=$(( hour + 3600 ))
    done
    # events and refetch list for everything received in the window
    ch_query "SELECT delivery_id, event, action, received_at, repo, number, payload
              FROM $T.clickhouse_github_webhooks FINAL
              WHERE received_at >= toDateTime64($from, 3) FORMAT JSONEachRow" \
        | CHG_DIRTY="$WORK_DIR/dirty.tsv" chg_python webhooks || return 1
    chg_insert_ready || return 1
    # the hour that ended more than 15 minutes ago is done; the Worker writes as it receives
    state_set webhooks_through $(( ($(date -u +%s) - 75 * 60) / 3600 * 3600 ))
}

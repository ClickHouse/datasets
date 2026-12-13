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
    # One INSERT per table per round, of up to 500 files concatenated (JSONEachRow): one INSERT per
    # file takes ~2 s on the busy writer, slower than the collector writes during a backfill
    # (2026-12-13: 8,000 files behind). A batch that fails is retried file by file, so one bad
    # file does not hold back the rest.
    local table rc=0 f
    local -a files
    for table in $(ls "$CHG_SPOOL" 2>/dev/null | sed -n 's/^\([a-z_]*\)\..*\.ready$/\1/p' | sort -u); do
        mapfile -t files < <(ls "$CHG_SPOOL"/"$table".*.ready 2>/dev/null | head -n 500)
        [ ${#files[@]} -gt 0 ] || continue
        if [ ${#files[@]} -gt 1 ] && cat "${files[@]}" | chg_insert_file "$table"; then
            rm -f "${files[@]}" "${files[@]/%/.failed}"
            continue
        fi
        for f in "${files[@]}"; do
            chg_insert_file "$table" <"$f" && { rm -f "$f" "$f.failed"; continue; }
            rc=1
            # an hour from the first failure, not from the file's age: behind a backlog every
            # file is old, and one transient error (the writer's memory limit) would set it aside
            [ -e "$f.failed" ] || touch "$f.failed"
            if [ -n "$(find "$f.failed" -mmin +60)" ]; then
                mv "$f" "${f%.ready}.bad"; rm -f "$f.failed"
                warn "could not insert $(basename "$f") for an hour; set aside as .bad"
            else
                warn "could not insert $(basename "$f"); keeping it for the next round"
            fi
        done
    done
    return $rc
}

chg_insert_file() {
    ch --input_format_skip_unknown_fields 0 --date_time_input_format best_effort \
        --query "INSERT INTO $T.clickhouse_github_$1 FORMAT JSONEachRow"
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
# The earliest object key in the bucket (keys sort by receive time), from one LIST request,
# so the first run need not read every delivery to find where to start.
chg_webhooks_first_key() {
    curl -sf --max-time 60 --aws-sigv4 "aws:amz:auto:s3" \
        -u "${CLICKHOUSE_GITHUB_WEBHOOKS_KEY_ID:-${R2_ACCESS_KEY_ID:-}}:${CLICKHOUSE_GITHUB_WEBHOOKS_SECRET:-${R2_SECRET_ACCESS_KEY:-}}" \
        "${CLICKHOUSE_GITHUB_WEBHOOKS_URL%/}?list-type=2&prefix=deliveries/&max-keys=1" \
        | grep -o '<Key>[^<]*</Key>' | sed -E 's#</?Key>##g'
}

chg_ingest_webhooks() {
    if [ -z "${CLICKHOUSE_GITHUB_WEBHOOKS_URL:-}" ]; then
        log "CLICKHOUSE_GITHUB_WEBHOOKS_URL is not set; no webhooks to ingest"
        return 0
    fi
    # Watermark: the receive time in ms that every earlier delivery has been read up to. Object
    # names start with that time, so `_file >= '<ms>'` skips reading the rest of the hour - at
    # ~1 M deliveries a day, re-reading whole hours every pass would be ~20 M GETs a day.
    # Hours as epoch seconds: `date -d "<ISO> - 1 hour"` can read the "- 1" as a time zone.
    local through_ms start_ms from_ms hour now_hour key
    start_ms=$(( $(date -u +%s) * 1000 ))
    now_hour=$(( start_ms / 1000 / 3600 * 3600 ))
    through_ms="$(state_get webhooks_through_ms "")"
    if [ -z "$through_ms" ]; then
        key="$(chg_webhooks_first_key)" || { log "cannot list the webhook bucket"; return 1; }
        [ -n "$key" ] || { log "no webhook deliveries yet"; return 0; }
        through_ms="$(basename "$key" | cut -d- -f1)"
        [[ "$through_ms" =~ ^[0-9]{13}$ ]] || { log "unexpected object key: $key"; return 1; }
    fi
    # the Worker names an object when the request arrives and writes it a moment later
    from_ms=$(( through_ms - 3 * 60 * 1000 ))
    hour=$(( from_ms / 1000 / 3600 * 3600 ))
    while [ "$hour" -le "$now_hour" ]; do
        # Read by clickhouse-local: on the busy writer the s3() function managed
        # ~14 objects a second (GitHub sends ~13), clickhouse-local ~800.
        # Staged in a file: an hour with nothing new gives no output, and an INSERT of nothing fails.
        ch_local --query "
            SELECT JSONExtractString(json, 'delivery_id') AS delivery_id, JSONExtractString(json, 'event') AS event,
                   JSONExtractString(json, 'action') AS action,
                   parseDateTime64BestEffort(JSONExtractString(json, 'received_at'), 3, 'UTC') AS received_at,
                   JSONExtractString(json, 'repo') AS repo, toUInt32(JSONExtractUInt(json, 'number')) AS number,
                   JSONExtractString(json, 'sender') AS sender,
                   JSONExtractUInt(json, 'hook_id') AS hook_id, JSONExtractUInt(json, 'installation_id') AS installation_id,
                   JSONExtractString(json, 'payload') AS payload
            FROM $(chg_webhooks_s3 "deliveries/$(date -u -d "@$hour" +%Y/%m/%d/%H)/*.json")
            WHERE _file >= '$from_ms'
            SETTINGS s3_throw_on_zero_files_match = 0
            FORMAT Native" > "$WORK_DIR/webhooks.native" || return 1
        if [ -s "$WORK_DIR/webhooks.native" ]; then
            ch --query "INSERT INTO $T.clickhouse_github_webhooks FORMAT Native" < "$WORK_DIR/webhooks.native" || return 1
        fi
        rm -f "$WORK_DIR/webhooks.native"
        hour=$(( hour + 3600 ))
    done
    # events and refetch list for everything received in the window
    ch_query "SELECT delivery_id, event, action, received_at, repo, number, payload
              FROM $T.clickhouse_github_webhooks FINAL
              WHERE received_at >= fromUnixTimestamp64Milli($from_ms) FORMAT JSONEachRow" \
        | CHG_DIRTY="$WORK_DIR/dirty.tsv" chg_python webhooks || return 1
    chg_insert_ready || return 1
    state_set webhooks_through_ms "$start_ms"
}

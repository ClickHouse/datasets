# Podcast Index: the feed database, reloaded whole from the published SQLite snapshot.
#
# https://public.podcastindex.org/podcastindex_feeds.db.tgz - 1.8 GB of gzip that expands to a
# 5.1 GB SQLite file holding one table, `podcasts`, with a row per RSS feed the index has ever
# seen. Podcast Index rebuilds it at least daily; the object has no version in its name, so the
# ETag is its identity.
#
# One request a day against a free service run by a two-person company. PODCASTINDEX_UA
# identifies us; do not remove it, and do not add a second daily run.
#
# There is no incremental form. The snapshot is a dump of a live database and feeds disappear
# from it - merged duplicates, feeds whose owner asked to be removed - so appending would leave
# rows behind that the index itself no longer has. Every load replaces the table.

PODCASTINDEX_URL="${PODCASTINDEX_URL:-https://public.podcastindex.org/podcastindex_feeds.db.tgz}"
PODCASTINDEX_UA="${PODCASTINDEX_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"

# podcastindex_head -> "<etag>\t<last-modified epoch>\t<bytes>"
#
# One HEAD before the 1.8 GB GET. The ETag of a multipart object has a "-118" suffix and is not
# an MD5 of anything, which does not matter: it only has to change when the object does.
podcastindex_head() {
    local h etag lm len
    h="$(curl -fsSI --max-time 120 -A "$PODCASTINDEX_UA" "$PODCASTINDEX_URL")" \
        || die "could not HEAD $PODCASTINDEX_URL"
    etag="$(grep -i '^etag:' <<<"$h" | tr -d '\r"' | awk '{print $2}')"
    lm="$(grep -i '^last-modified:' <<<"$h" | cut -d' ' -f2- | tr -d '\r')"
    len="$(grep -i '^content-length:' <<<"$h" | tr -d '\r' | awk '{print $2}')"
    [ -n "$etag" ] || die "no ETag on $PODCASTINDEX_URL; cannot tell snapshots apart"
    printf '%s\t%s\t%s\n' "$etag" "$(date -u -d "${lm:-now}" +%s)" "${len:-0}"
}

# podcastindex_have <etag> -> 0 if that snapshot is already loaded
podcastindex_have() {
    [ "$(ch_query "SELECT count() FROM \`$DB\`.podcastindex_snapshots FINAL WHERE etag = '$1'")" != 0 ]
}

# The SELECT that turns the source table into ours. It runs in `clickhouse local`, not on the
# server: the SQLite table function validates its path against the server's user_files_path, and
# a 5 GB database does not belong inside the server's data directory.
#
# `assumeNotNull` everywhere because SQLite has no NOT NULL in this schema and so every integer
# column arrives Nullable, while none of them holds a single NULL in 4,762,560 rows.
#
# The timestamps are clamped at zero and not at the top. A negative `last_update` is a known,
# harmless artefact - the smallest is -7200 - and would otherwise wrap to the year 2106; a value
# too large for DateTime is not known to occur and should fail the load loudly rather than be
# silently pinned to 2106.
podcastindex_select() {
    local db="$1" cats i
    cats="[category1"
    for i in $(seq 2 10); do cats="$cats, category$i"; done
    cats="$cats]"
    cat <<EOF
SELECT
    toUInt32(assumeNotNull(id)) AS id,
    url,
    title,
    toDateTime(greatest(assumeNotNull(lastUpdate), 0)) AS last_update,
    link,
    toUInt16(assumeNotNull(lastHttpStatus)) AS last_http_status,
    toUInt8(assumeNotNull(dead)) AS dead,
    contentType AS content_type,
    toUInt64(assumeNotNull(itunesId)) AS itunes_id,
    originalUrl AS original_url,
    itunesAuthor AS itunes_author,
    itunesOwnerName AS itunes_owner_name,
    toUInt8(assumeNotNull(explicit)) AS explicit,
    imageUrl AS image_url,
    itunesType AS itunes_type,
    generator,
    toDateTime(greatest(assumeNotNull(newestItemPubdate), 0)) AS newest_item_pubdate,
    language,
    toDateTime(greatest(assumeNotNull(oldestItemPubdate), 0)) AS oldest_item_pubdate,
    toUInt32(assumeNotNull(episodeCount)) AS episode_count,
    toUInt8(assumeNotNull(popularityScore)) AS popularity_score,
    toInt8(assumeNotNull(priority)) AS priority,
    toDateTime(greatest(assumeNotNull(createdOn), 0)) AS created_on,
    toUInt8(assumeNotNull(updateFrequency)) AS update_frequency,
    chash,
    host,
    newestEnclosureUrl AS newest_enclosure_url,
    podcastGuid AS podcast_guid,
    description,
    arrayFilter(x -> x != '', $cats) AS categories,
    toInt32(assumeNotNull(newestEnclosureDuration)) AS newest_enclosure_duration,
    toUInt32(assumeNotNull(podcastId)) AS podcast_id,
    toUInt32(assumeNotNull(duplicateOf)) AS duplicate_of
FROM sqlite('$db', 'podcasts')
EOF
}

# podcastindex_run - download if there is something new, load it, record it.
podcastindex_run() {
    local etag lm bytes tgz dir db staging rows

    # Read through a process substitution, so `die` inside podcastindex_head cannot stop this
    # function - an empty ETag has to be caught here or the ledger gets a row with no identity
    # and every later run downloads 1.8 GB again.
    IFS=$'\t' read -r etag lm bytes < <(podcastindex_head)
    [ -n "$etag" ] || die "could not read the snapshot's headers"
    log "snapshot $etag, $(numfmt --to=iec "$bytes" 2>/dev/null || echo "$bytes")B, modified $(date -u -d "@$lm" +%FT%TZ)"
    if podcastindex_have "$etag" && [ "${PODCASTINDEX_FORCE:-0}" != 1 ]; then
        log "already loaded; nothing to do"
        return 0
    fi

    tgz="$WORK_DIR/podcastindex_feeds.db.tgz"
    # Its own directory, and nothing is ever run from inside it: this is a five gigabyte database
    # downloaded from the internet, and the scripts that read it live elsewhere.
    dir="$WORK_DIR/snapshot"
    rm -rf "$dir"; mkdir -p "$dir"
    fetch "$PODCASTINDEX_URL" "$tgz"
    log "extracting"
    tar -xzf "$tgz" -C "$dir"
    db="$dir/podcastindex_feeds.db"
    [ -s "$db" ] || die "no podcastindex_feeds.db in the archive"

    staging="$(create_staging podcasts)"
    log "loading $(du -h "$db" | cut -f1) of SQLite"
    ch_insert_local "$staging" "$(podcastindex_select "$db")"
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\`")"
    # A snapshot that lost nine tenths of its feeds is a broken download, not news. The index has
    # grown every month since 2020 and has never shrunk by more than a rounding error.
    [ "$rows" -ge "${PODCASTINDEX_MIN_ROWS:-4000000}" ] \
        || die "staging holds only $rows feeds; refusing to replace the table"
    replace_from_staging podcasts "$staging"

    ch_query "INSERT INTO \`$DB\`.podcastindex_snapshots VALUES
              ('$etag', $lm, $bytes, $rows, now())"
    rm -rf "$dir"
    log "loaded $(printf "%'d" "$rows") feeds from snapshot $etag"
}

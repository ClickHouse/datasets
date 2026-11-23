#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# Copies the 4.56 B rows from the ClickHouse Cloud service in YOUTUBE_CH_* (config.env), table default.youtube, in uploader ranges, each staged, verified and appended whole.
#
# The Cloud table is the same data as the zstd JSON files of the public-datasets bucket that this
# loader used to parse, already parsed: 4,557,605,031 rows, 630 GiB compressed. Its columns are
# ours except two: rich_metadata and super_titles are Array(Map(String, String)) there and
# Array(Tuple(...)) here. Every one of the 4.87 billion rich_metadata maps has exactly the keys
# call, content, subtitle, title, url, and every one of the 2.25 billion super_titles maps exactly
# text, url (checked 2026-11-23), so the conversion below to the named tuples loses nothing.
#
# A unit of work is a range of uploader, the first column of the sort key on both sides, so every
# slice is a primary key range at the source and at the destination. A slice is built in a staging
# table of its own, its row count and a hash of its columns compared with the source's for the
# same range, and only then moved into the table with one MOVE PARTITION. So a slice with any rows
# in the main table is a slice that arrived whole, which is what makes a re-run safe: it skips
# those and rebuilds the rest from scratch. The boundaries are computed from a deterministic
# sample of the source and cached, so a re-run cuts the table at the same places.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/cloud-import.sh"
ensure_prereqs clickhouse
CLOUD_PREFIX=YOUTUBE
cloud_require
create_tables

SRC=youtube
SLICES="${YOUTUBE_SLICES:-64}"
PAR="${YOUTUBE_PARALLEL:-4}"

YT_COLUMNS="id, fetch_date, upload_date_str, upload_date, title, uploader_id, uploader, uploader_sub_count,
    is_age_limit, view_count, like_count, dislike_count, is_crawlable, has_subtitles, is_ads_enabled,
    is_comments_enabled, description,
    CAST(arrayMap(m -> (m['call'], m['content'], m['subtitle'], m['title'], m['url']), rich_metadata)
         AS Array(Tuple(call String, content String, subtitle String, title String, url String))) AS rich_metadata,
    CAST(arrayMap(m -> (m['text'], m['url']), super_titles) AS Array(Tuple(text String, url String))) AS super_titles,
    uploader_badges, video_badges"

# The same expression on both sides. Descriptions and array contents are compared by length only:
# hashing them would read the bulk of the table a second time back out of R2.
YT_CHECK="count(), sum(cityHash64(id, fetch_date, upload_date_str, upload_date, title, uploader_id, uploader,
    uploader_sub_count, is_age_limit, view_count, like_count, dislike_count, is_crawlable, has_subtitles,
    is_ads_enabled, is_comments_enabled, length(description), length(rich_metadata), length(super_titles),
    uploader_badges, video_badges))"

# Boundaries as hex, because uploader names contain every character that could break a literal.
bounds_file="$WORK_DIR/bounds.hex"
if [ ! -s "$bounds_file" ]; then
    log "computing $((SLICES - 1)) uploader boundaries from a 1/1000 sample of the source"
    cloud_client --query "
        SELECT hex(arrayJoin(arrayDistinct(arrayMap(i -> a[toUInt64(intDiv(i * length(a), $SLICES)) + 1], range(1, $SLICES)))))
        FROM (SELECT arraySort(groupArray(uploader)) AS a FROM \`$CLOUD_DB\`.\`$SRC\` WHERE cityHash64(id) % 1000 = 0)
        FORMAT TSV" > "$bounds_file.tmp" || die "could not compute the boundaries"
    [ -s "$bounds_file.tmp" ] || die "the boundary query returned nothing"
    mv "$bounds_file.tmp" "$bounds_file"
fi
mapfile -t B < "$bounds_file"
N=$(( ${#B[@]} + 1 ))

# slice_cond <i>: half-open uploader range; the first and last are open-ended.
slice_cond() {
    local i="$1" c=()
    [ "$i" = 0 ] || c+=("uploader >= unhex('${B[i-1]}')")
    [ "$i" = $((N - 1)) ] || c+=("uploader < unhex('${B[i]}')")
    local IFS=' '; printf '%s' "${c[0]}${c[1]:+ AND ${c[1]}}"
}

slice_done() {
    [ "$(ch_query "SELECT count() > 0 FROM \`$DB\`.youtube WHERE $(slice_cond "$1")")" = 1 ]
}

load_slice() {
    local i="$1" cond s want got
    cond="$(slice_cond "$i")"
    want="$(cloud_client --query "SELECT $YT_CHECK FROM \`$CLOUD_DB\`.\`$SRC\` WHERE $cond FORMAT TSV")" \
        || { warn "slice $i: could not check the source"; return 1; }
    [ "$(cut -f1 <<<"$want")" != 0 ] || { log "slice $i: empty"; return 0; }
    s="$(create_staging youtube "youtube_staging_$(printf '%02d' "$i")")"
    log "slice $i/$N: copying $(printf "%'d" "$(cut -f1 <<<"$want")") rows"
    cloud_client --query "SELECT $YT_COLUMNS FROM \`$CLOUD_DB\`.\`$SRC\` WHERE $cond FORMAT Native" \
        | ch --query "INSERT INTO \`$DB\`.\`$s\` FORMAT Native" \
        || { warn "slice $i: the copy failed; $s will be rebuilt on the next run"; return 1; }
    got="$(ch_query "SELECT $YT_CHECK FROM \`$DB\`.\`$s\` FORMAT TSV")"
    [ "$got" = "$want" ] || { warn "slice $i: staged [$got], the source has [$want]; $s is left for inspection"; return 1; }
    append_from_staging youtube "$s"
    log "slice $i/$N: done, $(printf "%'d" "$(cut -f1 <<<"$got")") rows"
}

pending=()
for (( i = 0; i < N; i++ )); do
    slice_done "$i" || pending+=("$i")
done
log "$N slices, ${#pending[@]} to load, $PAR at a time"
for i in "${pending[@]}"; do
    while [ "$(jobs -rp | wc -l)" -ge "$PAR" ]; do wait -n || true; done
    ( load_slice "$i" ) &
done
wait

failed=0
for (( i = 0; i < N; i++ )); do
    slice_done "$i" || { warn "slice $i is not loaded"; failed=$((failed + 1)); }
done
[ "$failed" = 0 ] || die "$failed of $N slices are missing; re-run to continue"

want="$(cloud_client --query "SELECT $YT_CHECK FROM \`$CLOUD_DB\`.\`$SRC\` FORMAT TSV")" || die "could not check the source"
got="$(ch_query "SELECT $YT_CHECK FROM \`$DB\`.youtube FORMAT TSV")"
[ "$got" = "$want" ] || die "the table has [$got], the source [$want]"
log "done: $(printf "%'d" "$(cut -f1 <<<"$got")") rows, count and hash equal to the source"

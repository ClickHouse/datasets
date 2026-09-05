#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# Loads the 4.56 B rows from the zstd-compressed JSON files in the ClickHouse public datasets bucket.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse
create_tables
full_load youtube "
SELECT
    id,
    parseDateTimeBestEffortUSOrZero(toString(fetch_date)) AS fetch_date,
    upload_date AS upload_date_str,
    toDate(parseDateTimeBestEffortUSOrZero(upload_date::String)) AS upload_date,
    ifNull(title, '') AS title,
    uploader_id,
    ifNull(uploader, '') AS uploader,
    uploader_sub_count, is_age_limit, view_count, like_count, dislike_count, is_crawlable, has_subtitles, is_ads_enabled, is_comments_enabled,
    ifNull(description, '') AS description,
    rich_metadata, super_titles,
    ifNull(uploader_badges, '') AS uploader_badges,
    ifNull(video_badges, '') AS video_badges
FROM s3('https://clickhouse-public-datasets.s3.amazonaws.com/youtube/original/files/*.zst', NOSIGN, 'JSONLines')
SETTINGS input_format_null_as_default = 1, max_insert_threads = 16"
log "done: $(table_rows youtube) rows"

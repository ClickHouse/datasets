-- Metadata of 4.56 billion YouTube videos with like and dislike counts, scraped in December 2021
-- just after YouTube hid the public dislike counter.
ATTACH TABLE datasets.youtube UUID 'a4578008-f8b8-553c-8ad1-e399f490d1ec'
(
    id String,
    fetch_date DateTime,
    upload_date_str String,
    upload_date Date,
    title String,
    uploader_id String,
    uploader String,
    uploader_sub_count Int64,
    is_age_limit Bool,
    view_count Int64,
    like_count Int64,
    dislike_count Int64,
    is_crawlable Bool,
    has_subtitles Bool,
    is_ads_enabled Bool,
    is_comments_enabled Bool,
    description String,
    rich_metadata Array(Tuple(call String, content String, subtitle String, title String, url String)),
    super_titles Array(Tuple(text String, url String)),
    uploader_badges String,
    video_badges String
)
ENGINE = MergeTree
ORDER BY (uploader, upload_date)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;

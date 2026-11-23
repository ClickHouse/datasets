# YouTube dislikes — the counts the community saved before YouTube hid them in 2021

Metadata of 4.56 billion YouTube videos collected by the community in December 2021 when YouTube
removed the public dislike count: title, uploader, upload date, views, likes, dislikes, subtitles,
ads and comment flags, description. 1.98 TB uncompressed.

- Source: https://archive.org/download/dislikes_youtube_2021_12_video_json_files, mirrored as zstd JSON at
  https://clickhouse-public-datasets.s3.amazonaws.com/youtube/original/files/. The table is copied
  from a ClickHouse Cloud service where those files were already parsed (4,557,605,031 rows), and
  checked slice by slice against it by row count and hash.
- Updates: none

## Tables

| Table | Rows | Description |
|---|---|---|
| `youtube` | 4.56 B | One row per video, ordered by uploader and upload date |

## Example queries

See [`queries/`](queries/).

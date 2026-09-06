-- The Bluesky firehose (Jetstream): every public event of the network as raw JSON, since 2024.
ATTACH TABLE datasets.bluesky UUID '480615cd-dd2e-5921-afed-f35c04e5556f'
(
    time DateTime DEFAULT nowInBlock(),
    data JSON
)
ENGINE = MergeTree
ORDER BY time
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;

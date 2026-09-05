-- Wikimedia recent changes stream (every edit, page creation, log action on all wikis) as raw JSON.
ATTACH TABLE datasets.wikipedia_edits UUID '94a4d695-c1ce-5065-b4ba-f81979b82465'
(
    time DateTime DEFAULT nowInBlock(),
    data JSON
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(time)
ORDER BY time
SETTINGS disk = 'datasets', refresh_parts_interval = 60;

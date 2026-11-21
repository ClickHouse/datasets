-- Which OpenStreetMap replication diffs have been applied.
--
-- OSM publishes a numbered diff per day at planet.openstreetmap.org/replication/day/, each one
-- the complete set of element versions created, modified or deleted in a 24-hour window. The
-- numbers are consecutive with no holes, which is the property this table turns into a guarantee:
-- the updater applies every sequence between the last one here and the newest upstream, in order,
-- and records each as it lands. A run that dies halfway resumes at the next unrecorded number.
--
-- Nothing here is a timestamp cursor. A cursor over `max(timestamp)` cannot distinguish "this
-- window had no edits in it" from "this window was never fetched", and silently steps over the
-- second. A sequence number can.
ATTACH TABLE datasets.osm_replication UUID 'cccaee18-0e07-582a-b979-dd4b7e08a72b'
(
    sequence UInt64 COMMENT 'OSM day replication sequence number',
    timestamp DateTime COMMENT 'the end of the window this diff covers',
    node_versions UInt64 COMMENT 'node versions in the diff, all three actions',
    history_rows UInt64 COMMENT 'how many of them were new to osm_nodes_history',
    nodes_changed UInt64 COMMENT 'distinct node ids whose current version this diff replaced',
    applied_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(applied_at)
ORDER BY sequence
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;

-- What the 58 tag ids in soccer_events.tags mean. 101 is a goal, 1801 accurate, 1802 not.
--
--     SELECT t.label, count() FROM datasets.soccer_events AS e
--     ARRAY JOIN e.tags AS tag INNER JOIN datasets.soccer_tags AS t ON t.tag = tag
--     GROUP BY t.label ORDER BY count() DESC
ATTACH TABLE datasets.soccer_tags UUID '114f9677-43eb-53cd-8c56-4479508032d2'
(
    tag UInt16,
    label String,
    description String
)
ENGINE = MergeTree
ORDER BY (tag)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;

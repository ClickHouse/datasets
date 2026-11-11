-- The published NIPA tables, by the numbers everyone cites them by.
--
-- "Table 1.1.5" is nominal GDP by expenditure component; "Table 2.1" is personal income; and
-- those names are how the whole literature refers to this data. The table id here is BEA's own
-- compressed form - T10105 for 1.1.5 - and bea_table_lines maps each line of each table to the
-- series on it, in the order BEA prints them.
--
--     SELECT t.table_title, l.line_no, s.label, o.value
--     FROM datasets.bea_table_lines AS l
--     INNER JOIN datasets.bea_tables AS t ON t.table_id = l.table_id
--     INNER JOIN datasets.bea_series AS s ON s.series = l.series
--     INNER JOIN datasets.bea_observations AS o ON o.series = l.series
--     WHERE l.table_id = 'T10105' AND o.freq = 'A' AND o.period = '2024'
--     ORDER BY l.line_no
ATTACH TABLE datasets.bea_tables UUID '349cacae-e41b-55ce-9ab3-63275d091622'
(
    table_id String,                            -- 'T10105'
    table_title String                          -- 'Table 1.1.5. Gross Domestic Product'
)
ENGINE = MergeTree
ORDER BY table_id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;

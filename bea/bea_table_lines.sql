-- Which series is on which line of which table.
--
-- A series can appear on several tables - 'A001RC', gross national product, is line 4 of T10705
-- and line 6 of T11705 - so this is the many-to-many between bea_series and bea_tables, and it
-- is what lets a query reproduce a published table exactly as printed.
--
-- `line_no` is the line number within the table and is the order to present them in. It is not
-- an identifier across tables.
ATTACH TABLE datasets.bea_table_lines UUID '55be85f5-af83-5f46-a47a-697eefdcaddf'
(
    table_id String,                            -- joins bea_tables
    line_no UInt16,
    series String                               -- joins bea_series and bea_observations
)
ENGINE = MergeTree
ORDER BY (table_id, line_no, series)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;

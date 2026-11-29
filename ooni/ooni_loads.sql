-- The load ledger. One row per unit loaded:
--   kind 'fastpath_export' - one monthly file of OONI's fastpath export, unit = the file name;
--   kind 'export_day'      - the rows that file held for one day, unit = '<file>/<day>';
--   kind 'raw_index'       - one file of OONI's jsonl index export;
--   kind 'api_day'         - one day fetched from api.ooni.io, unit = 'api/<day>'.
-- An export file is pending while (unit, file_size) is not here, so a month OONI re-exports
-- unchanged is not reloaded. A day is pending while ooni_fastpath holds clearly fewer rows than
-- ooni_daily_counts says it should - see ooni_plan_api_days in lib.sh.
--
-- Written after the rows land. A run that dies in between reloads the unit: an export month
-- collapses in the ReplacingMergeTree, an API day is anti-joined against what is there.
ATTACH TABLE datasets.ooni_loads UUID 'ecfbb056-62e9-5cf9-b66e-85c4765f5155'
(
    unit String,
    kind LowCardinality(String),
    day Date COMMENT 'For export_day and api_day; 1970-01-01 otherwise',
    file_size UInt64 COMMENT 'Bytes of the export file; 0 for api_day',
    rows UInt64 COMMENT 'Rows this load inserted',
    source_rows UInt64 COMMENT 'For api_day: rows the API returned for the day - more than the measurements where OONI''s table holds one twice',
    expected UInt64 COMMENT 'For api_day: the day''s measurement_count in ooni_daily_counts at the time',
    day_rows UInt64 COMMENT 'For api_day: rows ooni_fastpath held for the day afterwards, from both sources',
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY unit
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;

-- Which days of the archive are in `edgar_logs`, and how many requests each one held. A row lands
-- here only after that day's INSERT has finished, so it is both the loader's memory - which day to
-- fetch next - and the answer to "is the window complete". Without a partition per month there is
-- nothing else to ask: the table itself cannot tell a fully loaded day from one whose insert died
-- halfway, because both have rows.
ATTACH TABLE datasets.edgar_logs_days UUID '6f443aa4-897e-5ebf-a57f-b4c125ebca7d'
(
    day Date,
    rows UInt64,                      -- requests inserted from that day's file
    loaded_at DateTime
)
-- Replacing, because reloading a day after a failed attempt should leave one row, not two.
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY day
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';

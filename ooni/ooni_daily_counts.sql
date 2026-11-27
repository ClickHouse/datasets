-- OONI's own count of measurements per day, from api.ooni.io/api/v1/aggregation, refreshed on
-- every update. It is the reference the loader plans against and the monitor checks against: a day
-- of ooni_fastpath holding fewer measurements than this is a day the loader fetches again.
ATTACH TABLE datasets.ooni_daily_counts UUID 'f0d974b1-acb6-59df-8a69-c31b8385942c'
(
    day Date,
    measurement_count UInt64,
    anomaly_count UInt64,
    confirmed_count UInt64,
    failure_count UInt64,
    ok_count UInt64,
    fetched_at DateTime
)
ENGINE = MergeTree
ORDER BY day
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;

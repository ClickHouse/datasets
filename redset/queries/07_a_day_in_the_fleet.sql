-- Arrival rate by hour of day, which is what any benchmark claiming to model a real workload has
-- to reproduce and almost none do. Serverless and provisioned are shaped differently on purpose:
-- one bills for what it runs, the other for what it has.
SELECT
    toHour(arrival_timestamp) AS hour_utc,
    countIf(source = 'provisioned') AS provisioned,
    countIf(source = 'serverless') AS serverless,
    bar(countIf(source = 'provisioned'), 0, 30000000, 40) AS chart
FROM redset_queries
GROUP BY hour_utc ORDER BY hour_utc;

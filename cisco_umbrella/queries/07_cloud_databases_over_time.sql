-- Trends of managed analytical databases by the host of the service, month by month (1e9 / rank).
-- This is trend analysis, not a comparison: follow each line over time, and do not rank the services by its height.
-- They differ in how often clients look up their hosts, in how many hosts they use, and in who their customers are.
-- Where a service has several hosts, the most popular one counts. A day outside the top million counts as zero.
-- Many hosts step up or down together around March 2026, when the composition of the list changed.
SELECT month, service, round(sum(usage) / any(days)) AS usage
FROM
(
    SELECT toStartOfMonth(date) AS month, date, max(1e9 / rank) AS usage,
           transform(domain,
               ['clickhouse.cloud', 'cloud2.influxdata.com', 'tsdb.cloud.timescale.com', 'api.tinybird.co',
                'api.imply.io', 'api.lumi.imply.io', 'snowflakecomputing.com', 'cloud.databricks.com',
                'azuredatabricks.net', 'gcp.databricks.com'],
               ['ClickHouse Cloud', 'InfluxDB Cloud', 'Tiger Cloud (Timescale)', 'Tinybird',
                'Imply', 'Imply', 'Snowflake', 'Databricks',
                'Databricks', 'Databricks'], '') AS service
    FROM cisco_umbrella
    WHERE domain IN ('clickhouse.cloud', 'cloud2.influxdata.com', 'tsdb.cloud.timescale.com', 'api.tinybird.co',
                     'api.imply.io', 'api.lumi.imply.io', 'snowflakecomputing.com', 'cloud.databricks.com',
                     'azuredatabricks.net', 'gcp.databricks.com')
      AND date >= '2020-01-01' AND rank > 0
    GROUP BY date, service
) AS daily
INNER JOIN
(
    -- google.com is in every list, so its rows count the days with a published list
    SELECT toStartOfMonth(date) AS month, count() AS days FROM cisco_umbrella WHERE domain = 'google.com' GROUP BY month
) AS lists USING (month)
GROUP BY month, service
ORDER BY month, service
FORMAT Chart
SETTINGS chart_x = 'month', chart_y = 'usage', chart_series = 'service';

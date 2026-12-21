-- API and infrastructure hosts of ClickHouse and other analytical databases, and their trend over a year (1e9 / rank).
-- This is trend analysis, not a comparison: read each row against its own past (`times_year_ago`), not against other rows.
-- `cloud` is the endpoint of a managed service, `telemetry` and `packages` show self-managed installations.
-- A day when a host is outside the top million counts as zero. A domain already includes its subdomains, so do not
-- add up a host and its parent. Hosts shared with other uses are not comparable: Microsoft's own products, for
-- example, send their diagnostics to kusto.windows.net. One busy customer can also make most of a host's usage.
WITH
    (SELECT max(date) FROM cisco_umbrella WHERE domain = 'google.com') AS last_date,
    hosts AS
    (
        SELECT * FROM values('product String, kind String, domain String',
            ('ClickHouse', 'cloud', 'clickhouse.cloud'),
            ('ClickHouse', 'packages', 'packages.clickhouse.com'),
            ('Tiger Data (Timescale)', 'cloud', 'tsdb.cloud.timescale.com'),
            ('Tiger Data (Timescale)', 'telemetry', 'telemetry.timescale.com'),
            ('InfluxData', 'cloud', 'cloud2.influxdata.com'),
            ('InfluxData', 'cloud', 'influxcloud.net'),
            ('InfluxData', 'telemetry', 'telemetry.influxdata.com'),
            ('InfluxData', 'telemetry', 'usage.influxdata.com'),
            ('InfluxData', 'packages', 'repos.influxdata.com'),
            ('MotherDuck', 'cloud', 'api.motherduck.com'),
            ('MotherDuck', 'cloud', 'us-east-1-aws.motherduck.com'),
            ('MotherDuck', 'website', 'motherduck.com'),
            ('DuckDB', 'packages', 'extensions.duckdb.org'),
            ('DuckDB', 'packages', 'ui.duckdb.org'),
            ('Snowflake', 'cloud', 'snowflakecomputing.com'),
            ('Snowflake', 'cloud', 'app.snowflake.com'),
            ('Databricks', 'cloud', 'cloud.databricks.com'),
            ('Databricks', 'cloud', 'gcp.databricks.com'),
            ('Databricks', 'cloud', 'azuredatabricks.net'),
            ('Google BigQuery', 'cloud', 'bigquery.googleapis.com'),
            ('Google BigQuery', 'cloud', 'bigquerystorage.googleapis.com'),
            ('Amazon Redshift', 'cloud', 'redshift.amazonaws.com'),
            ('Amazon Redshift', 'cloud', 'redshift.us-east-1.amazonaws.com'),
            ('Amazon Redshift', 'cloud', 'redshift.us-west-2.amazonaws.com'),
            ('Amazon Redshift', 'cloud', 'redshift.eu-west-1.amazonaws.com'),
            ('Amazon Athena', 'cloud', 'athena.us-east-1.amazonaws.com'),
            ('Amazon Athena', 'cloud', 'athena.us-west-2.amazonaws.com'),
            ('Amazon Athena', 'cloud', 'athena.eu-west-1.amazonaws.com'),
            ('Amazon Timestream', 'cloud', 'timestream.us-east-1.amazonaws.com'),
            ('Azure Data Explorer', 'cloud', 'kusto.windows.net'),
            ('Azure Synapse', 'cloud', 'azuresynapse.net'),
            ('Microsoft Fabric', 'cloud', 'api.fabric.microsoft.com'),
            ('Elastic', 'cloud', 'cloud.es.io'),
            ('Elastic', 'cloud', 'elastic-cloud.com'),
            ('Elastic', 'telemetry', 'telemetry.elastic.co'),
            ('Tinybird', 'cloud', 'api.tinybird.co'),
            ('Imply (Druid)', 'cloud', 'api.lumi.imply.io'),
            ('Imply (Druid)', 'cloud', 'api.imply.io'),
            ('StarTree (Pinot)', 'cloud', 'startree.cloud'),
            ('SingleStore', 'cloud', 'svc.singlestore.com'),
            ('Starburst (Trino)', 'cloud', 'galaxy.starburst.io'),
            ('Dremio', 'cloud', 'dremio.cloud'),
            ('Axiom', 'cloud', 'api.axiom.co'),
            ('Hydrolix', 'cloud', 'hydrolix.live'),
            ('Materialize', 'cloud', 'materialize.cloud'),
            ('Rockset', 'website', 'rockset.com'),
            ('SelectDB (Doris)', 'cloud', 'selectdb.cloud'))
    )
SELECT product, kind, domain,
       round(sumIf(1e9 / rank, date > last_date - 30) / 30) AS usage,
       round(sumIf(1e9 / rank, date > last_date - 395 AND date <= last_date - 365) / 30) AS usage_year_ago,
       if(usage_year_ago > 0, round(usage / usage_year_ago, 2), NULL) AS times_year_ago,
       min(rank) AS best_rank,
       count() AS days_in_list,
       min(date) AS first_seen,
       max(date) AS last_seen
FROM cisco_umbrella
INNER JOIN hosts USING (domain)
WHERE domain IN (SELECT domain FROM hosts) AND rank > 0
GROUP BY product, kind, domain
ORDER BY product, kind, domain;

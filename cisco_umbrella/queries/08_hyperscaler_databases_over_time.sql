-- Trends of the analytical databases of Google, Amazon and Microsoft by the host of the service, month by month (1e9 / rank).
-- This is trend analysis, not a comparison: follow each line over time, and do not rank the services by its height.
-- They differ in how often clients look up their hosts, in how many hosts they use, and in who their customers are.
-- Where a service has several hosts, the most popular one counts. A day outside the top million counts as zero.
-- Many hosts step up or down together around March 2026, when the composition of the list changed.
SELECT month, service, round(sum(usage) / any(days)) AS usage
FROM
(
    SELECT toStartOfMonth(date) AS month, date, max(1e9 / rank) AS usage,
           transform(domain,
               ['bigquery.googleapis.com', 'bigquerystorage.googleapis.com', 'redshift.amazonaws.com', 'redshift.us-east-1.amazonaws.com',
                'redshift.us-west-2.amazonaws.com', 'redshift.eu-west-1.amazonaws.com', 'athena.us-east-1.amazonaws.com', 'athena.us-west-2.amazonaws.com',
                'athena.eu-west-1.amazonaws.com', 'timestream.us-east-1.amazonaws.com', 'azuresynapse.net', 'api.fabric.microsoft.com',
                'kusto.windows.net'],
               ['Google BigQuery', 'Google BigQuery', 'Amazon Redshift', 'Amazon Redshift',
                'Amazon Redshift', 'Amazon Redshift', 'Amazon Athena', 'Amazon Athena',
                'Amazon Athena', 'Amazon Timestream', 'Azure Synapse', 'Microsoft Fabric',
                'Azure Data Explorer'], '') AS service
    FROM cisco_umbrella
    WHERE domain IN ('bigquery.googleapis.com', 'bigquerystorage.googleapis.com', 'redshift.amazonaws.com', 'redshift.us-east-1.amazonaws.com',
                     'redshift.us-west-2.amazonaws.com', 'redshift.eu-west-1.amazonaws.com', 'athena.us-east-1.amazonaws.com', 'athena.us-west-2.amazonaws.com',
                     'athena.eu-west-1.amazonaws.com', 'timestream.us-east-1.amazonaws.com', 'azuresynapse.net', 'api.fabric.microsoft.com',
                     'kusto.windows.net')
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

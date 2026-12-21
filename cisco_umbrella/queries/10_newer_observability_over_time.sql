-- Trends of the newer observability vendors by the hosts that receive the data, month by month (1e9 / rank).
-- This is trend analysis, not a comparison: follow each line over time, and do not rank the vendors by its height.
-- Where a vendor has several hosts, the most popular one counts. A day outside the top million counts as zero.
-- Many hosts step up or down together around March 2026, when the composition of the list changed.
SELECT month, service, round(sum(usage) / any(days)) AS usage
FROM
(
    SELECT toStartOfMonth(date) AS month, date, max(1e9 / rank) AS usage,
           transform(domain,
               ['betterstackdata.com', 'in.logs.betterstack.com', 'in.logtail.com', 'signoz.cloud',
                'in-otel.hyperdx.io', 'aws.dash0.com', 'gcp.dash0.com', 'api.axiom.co',
                'edge.axiom.co', 'collect.observeinc.com', 'chronosphere.io', 'coralogix.com',
                'coralogix.us'],
               ['Better Stack', 'Better Stack', 'Better Stack', 'SigNoz',
                'HyperDX (ClickStack)', 'Dash0', 'Dash0', 'Axiom',
                'Axiom', 'Observe', 'Chronosphere', 'Coralogix',
                'Coralogix'], '') AS service
    FROM cisco_umbrella
    WHERE domain IN ('betterstackdata.com', 'in.logs.betterstack.com', 'in.logtail.com', 'signoz.cloud',
                     'in-otel.hyperdx.io', 'aws.dash0.com', 'gcp.dash0.com', 'api.axiom.co',
                     'edge.axiom.co', 'collect.observeinc.com', 'chronosphere.io', 'coralogix.com',
                     'coralogix.us')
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

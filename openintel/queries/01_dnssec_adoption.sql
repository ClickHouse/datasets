-- The adoption of DNSSEC in a zone, month by month. A domain is signed if the parent publishes a DS
-- record for it, which is what this counts: the fraction of the zone that has one. Sweden and the
-- Netherlands led the world on this; the curve is the reason people know that.
SELECT
    toStartOfMonth(date) AS month,
    uniqExactIf(query_name, response_type = 'DS') AS signed,
    uniqExact(query_name) AS measured,
    round(100 * signed / measured, 2) AS pct,
    bar(signed / measured, 0, 1, 40) AS chart
FROM openintel_fdns
WHERE source = 'se' AND query_type IN ('DS', 'A')
GROUP BY month
ORDER BY month;

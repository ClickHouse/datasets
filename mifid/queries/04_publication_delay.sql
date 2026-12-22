-- How long after a trade its venue publishes it. Order books take microseconds; trades between banks may
-- be reported a minute later, and large ones may be deferred for days.
SELECT publication_venue, count() AS trades,
       quantiles(0.5, 0.99)(toFloat64(publication_time) - toFloat64(time)) AS seconds_median_and_p99,
       countIf(publication_time > time + INTERVAL 1 HOUR) AS over_an_hour
FROM mifid_trades
WHERE publication_time IS NOT NULL
GROUP BY publication_venue
ORDER BY trades DESC;

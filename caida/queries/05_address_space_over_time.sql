-- How much of IPv4 was actually routed, year by year, as seen by RouteViews.
SELECT toStartOfYear(snapshot_date) AS year,
       uniqExact((prefix_ip, prefix_length)) AS prefixes,
       formatReadableQuantity(sum(pow(2, 32 - prefix_length))) AS addresses
FROM caida_prefix2as
WHERE family = 4 AND toDayOfYear(snapshot_date) = 1
GROUP BY year ORDER BY year;

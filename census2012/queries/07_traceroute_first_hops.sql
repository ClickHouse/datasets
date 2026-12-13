-- The first hop of every traceroute is the scanning device's own gateway, so the most common ones
-- are the default addresses that consumer routers hand out - another view of what the botnet was
-- living on. A 0.0.0.0 hop is one that did not answer.
SELECT
    hops[1] AS first_hop,
    count() AS traces,
    round(avg(hop_count), 1) AS mean_hops
FROM census2012_traceroute
WHERE length(hops) > 0
GROUP BY first_hop
ORDER BY traces DESC
LIMIT 1000;

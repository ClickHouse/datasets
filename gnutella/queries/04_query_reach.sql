-- How far queries travel: the hop count and remaining TTL of the queries other peers forwarded.
--
-- hops + ttl is the TTL the query started with (7 was the classic default; newer clients sent
-- fewer). The measurement peer re-issued every query it received to collect the hits, and logged
-- those too: they come from its own, unmapped address 129.217.16.87 and are left out here.
SELECT
    hops,
    hops + ttl AS initial_ttl,
    count() AS queries,
    round(100 * queries / sum(queries) OVER (), 2) AS percent
FROM gnutella_events
WHERE type = 'QUERY' AND ip != toIPv4('129.217.16.87')
GROUP BY hops, initial_ttl
ORDER BY queries DESC
LIMIT 1000;

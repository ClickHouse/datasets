-- Where the peers were: the countries of the peers that connected, and of those that answered queries.
--
-- Addresses in the traces are pseudonyms, so the country comes from gnutella_ip_countries, which the
-- authors made from the real addresses. An empty country is one GeoLite could not place.
SELECT
    c.country AS country,
    uniqExactIf(e.ip, e.type = 'CONNECT') AS connected_peers,
    uniqExactIf(e.ip, e.type = 'HIT') AS answering_peers,
    round(100 * connected_peers / sum(connected_peers) OVER (), 1) AS percent_connected
FROM gnutella_events AS e
INNER JOIN gnutella_ip_countries AS c ON c.ip = e.ip
WHERE e.type IN ('CONNECT', 'HIT')
GROUP BY country
ORDER BY connected_peers DESC
LIMIT 1000;

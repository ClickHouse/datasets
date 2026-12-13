-- Which Gnutella clients people ran in spring 2004, and in which role.
--
-- Every connection made to the measurement peer, by the client named in the handshake (version cut
-- off) and the mode the peer announced: an ultrapeer (U) routes for others, a leaf (L) hangs off an
-- ultrapeer, and N is a plain peer of the older flat network.
SELECT
    replaceRegexpOne(client, '[ /(]?v?[0-9].*$', '') AS software,
    count() AS connections,
    countIf(mode = 'U') AS ultrapeer,
    countIf(mode = 'L') AS leaf,
    countIf(mode = 'N') AS normal,
    uniqExact(ip) AS peers
FROM gnutella_events
WHERE type = 'CONNECT'
GROUP BY software
ORDER BY connections DESC
LIMIT 1000;

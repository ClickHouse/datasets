-- Which BitTorrent clients people ran in late 2008.
--
-- The client signature of every peer the crawler connected to, with the version cut off. The
-- source writes µTorrent as the HTML entity &#181;Torrent; both spellings are folded here.
SELECT
    replaceRegexpOne(replaceAll(useragent, '&#181;', 'µ'), '[ /]?v?[0-9][0-9.a-zA-Z_ -]*$', '') AS client,
    count() AS peers,
    round(100 * peers / sum(peers) OVER (), 2) AS percent
FROM bittorrent_user_activity_peers
WHERE useragent != ''
GROUP BY client
ORDER BY peers DESC
LIMIT 1000;

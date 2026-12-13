-- Which sources know which peers? For every peer token, the set of sources that ever returned it,
-- counted by combination.
SELECT
    seen_by,
    count() AS peers
FROM
(
    SELECT
        peer,
        arrayStringConcat(arraySort(groupUniqArray(toString(source))), ' + ') AS seen_by
    FROM bittorrent_peer_collector_replies
    ARRAY JOIN peers AS peer
    GROUP BY peer
)
GROUP BY seen_by
ORDER BY peers DESC
LIMIT 1000;

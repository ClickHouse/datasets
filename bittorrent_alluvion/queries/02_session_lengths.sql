-- How long people stayed: the longest connection time each session reached, bucketed, for those
-- that finished the download (seen as a seeder at least once) and those that never did.
SELECT
    finished,
    multiIf(longest < 600, '< 10 min', longest < 3600, '10-60 min', longest < 6 * 3600, '1-6 h',
            longest < 24 * 3600, '6-24 h', '> 1 day') AS stayed,
    count() AS sessions
FROM
(
    SELECT tracker, info_hash, peer_id, max(connected) AS longest, max(is_complete) AS finished
    FROM bittorrent_alluvion_sessions
    GROUP BY tracker, info_hash, peer_id
)
GROUP BY finished, stayed
ORDER BY finished, min(longest);

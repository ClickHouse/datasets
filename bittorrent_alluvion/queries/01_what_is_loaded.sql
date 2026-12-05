-- What is here: the two trackers, day by day: snapshots saved, torrents listed, and the seeders and
-- leechers they counted on average.
SELECT
    tracker,
    toDate(snapshot) AS day,
    uniqExact(snapshot) AS snapshots,
    uniqExact(info_hash) AS torrents,
    round(sum(complete) / snapshots) AS avg_seeders,
    round(sum(incomplete) / snapshots) AS avg_leechers
FROM bittorrent_alluvion_listings
GROUP BY tracker, day
ORDER BY tracker, day;

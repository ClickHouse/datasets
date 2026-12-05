-- What is here: the six weeks of the crawl, day by day.
--
-- Torrents the crawler was following, tracker scrapes it made and the seeders and leechers the
-- trackers reported, from the first RSS pick-up on 28 October 2008 to the end on 9 December.
SELECT
    toDate(created) AS day,
    uniqExact(torrent_id) AS torrents_followed,
    count() AS tracker_scrapes,
    sum(num_complete) AS seeders_reported,
    sum(num_incomplete) AS leechers_reported
FROM bittorrent_user_activity_torrent_snapshots
GROUP BY day
ORDER BY day;

-- When podcasts started, by the date of their own first episode.
--
-- `oldest_item_pubdate` is the publication date of the earliest episode still in the feed, which
-- is the closest thing the index has to a birthday. `created_on` is not that - it is when
-- Podcast Index first saw the feed, and it starts in August 2020 when the index itself did.
--
-- The shape is the industry's whole story. A slow climb through the 2000s; 367,338 feeds born in
-- 2019; then 1,013,563 in 2020, when everyone locked indoors started a podcast, and the median
-- number of episodes they ever got falls to four. The crash after 2021 bottoms out around 2024
-- and turns back up - but a smaller, more durable cohort, which is what `pct_alive` is showing.
--
-- `pct_alive` rises towards the present for the obvious reason, so read the old rows for
-- survival and the recent ones for volume, not the other way round.
--
-- The lower bound is not cosmetic: several thousand feeds carry a first-episode date before
-- podcasting existed, down to 1970. Those are broken pubDates in the RSS, not history.
SELECT
    toYear(oldest_item_pubdate) AS started,
    count() AS feeds,
    countIf(newest_item_pubdate >= now() - INTERVAL 1 YEAR) AS alive_today,
    round(100 * countIf(newest_item_pubdate >= now() - INTERVAL 1 YEAR) / count(), 1) AS pct_alive,
    round(median(episode_count)) AS median_episodes
FROM podcasts
WHERE oldest_item_pubdate >= '2004-01-01' AND oldest_item_pubdate < now()
GROUP BY started
ORDER BY started;

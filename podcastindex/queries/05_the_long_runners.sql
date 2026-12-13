-- Podcasts that started in podcasting's first three years and have not stopped.
--
-- Church sermons, community radio, university lecture series and a bookshop in London - the
-- things that were going to happen every week anyway and happen to be recorded. Twenty-two
-- years and a thousand episodes is a parish noticeboard, not a media company.
--
-- Three filters, and all three are load-bearing:
--
-- * `oldest_item_pubdate >= '2004-01-01'`, because podcasting began in 2004 and several thousand
--   feeds carry a first-episode date before that, down to 1970 - broken pubDates in the RSS. Without
--   this the whole answer is feeds dated 2000-01-01 by a default somewhere.
-- * at least 100 episodes, and at least two a year, which throws out the feed whose archive holds
--   one ancient item and one recent one and nothing in between.
-- * something published in the last year, which is what "has not stopped" means.
SELECT
    title,
    toDate(oldest_item_pubdate) AS first_episode,
    toDate(newest_item_pubdate) AS latest_episode,
    episode_count AS episodes,
    round(episode_count / greatest(1, dateDiff('year', oldest_item_pubdate, newest_item_pubdate)), 1)
        AS episodes_per_year,
    language,
    host
FROM podcasts
WHERE newest_item_pubdate >= now() - INTERVAL 1 YEAR
  AND oldest_item_pubdate >= '2004-01-01'
  AND episode_count >= 100
  AND episode_count >= 2 * greatest(1, dateDiff('year', oldest_item_pubdate, newest_item_pubdate))
ORDER BY oldest_item_pubdate
LIMIT 1000;

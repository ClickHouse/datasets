-- What podcasts are about, and which of those subjects people keep doing.
--
-- The source gives up to ten categories per feed in ten separate columns; they are one array
-- here, so `arrayJoin` is all it takes. A feed counts once per category it claims.
--
-- Two things to read. First, the near-duplicate pairs - society/culture, religion/spirituality,
-- health/fitness - are Apple's compound categories ("Society & Culture") split across two slots
-- by whatever wrote the feed, so they are one subject counted twice, not two subjects that
-- happen to agree to four decimal places.
--
-- Second, `pct_alive` separates the hobby from the habit. Comedy and music are near the bottom
-- at under 12%; business and religion are nearly twice that. The explicit column is the other
-- giveaway: comedy is 38% explicit against 4% for religion.
SELECT
    arrayJoin(categories) AS category,
    count() AS feeds,
    round(100 * countIf(newest_item_pubdate >= now() - INTERVAL 1 YEAR) / count(), 1) AS pct_alive,
    round(100 * countIf(explicit = 1) / count(), 1) AS pct_explicit,
    topK(3)(language) AS top_languages
FROM podcasts
GROUP BY category
ORDER BY feeds DESC
LIMIT 1000;

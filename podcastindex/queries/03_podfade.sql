-- Podfade: how many episodes a podcast gets before it stops.
--
-- The industry's own term for the thing that happens to almost every podcast. Here it is as a
-- distribution rather than an anecdote - of the 3.8 million feeds that have gone quiet (nothing
-- new in a year), how far did they get?
--
-- The single biggest group is the one that published once and never again: 916,439 feeds, a
-- quarter of everything that ever stopped. Three in five stopped before episode eight. Fourteen
-- thousand made it past five hundred.
SELECT
    multiIf(episode_count = 0, 'no episodes',
            episode_count = 1, '1',
            episode_count <= 3, '2-3',
            episode_count <= 7, '4-7',
            episode_count <= 20, '8-20',
            episode_count <= 50, '21-50',
            episode_count <= 100, '51-100',
            episode_count <= 500, '101-500',
            'over 500') AS episodes,
    count() AS dormant_feeds,
    bar(count(), 0, 1000000, 60) AS distribution
FROM podcasts
WHERE newest_item_pubdate < now() - INTERVAL 1 YEAR AND newest_item_pubdate > '2000-01-01'
GROUP BY episodes
ORDER BY min(episode_count);

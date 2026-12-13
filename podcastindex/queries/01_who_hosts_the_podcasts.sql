-- Who actually hosts podcasting.
--
-- A podcast is an RSS feed, and an RSS feed is served from somewhere. `host` is that somewhere -
-- the domain of the feed URL - so counting it is a census of the hosting industry taken from
-- outside it, without asking any of them for a number.
--
-- It is not a long tail. One company, Spotify's Anchor, serves four feeds in every ten, and the
-- top three serve well over half of everything that exists. Read `still_publishing` against
-- `feeds` rather than on its own: the platforms that made it free to start a podcast have the
-- most feeds and the smallest share of living ones, and the ones people pay for are the other
-- way round.
--
-- The table is sorted by `host`, so this reads the primary key and nothing else.
SELECT
    host,
    count() AS feeds,
    round(100 * count() / (SELECT count() FROM podcasts), 2) AS pct_of_index,
    countIf(newest_item_pubdate >= now() - INTERVAL 1 YEAR) AS still_publishing,
    round(avg(episode_count)) AS avg_episodes
FROM podcasts
GROUP BY host
ORDER BY feeds DESC
LIMIT 1000;

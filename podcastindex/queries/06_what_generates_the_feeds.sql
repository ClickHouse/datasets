-- The software that writes the RSS.
--
-- Most feeds carry a `<generator>` tag naming the tool that produced them, and it is a sharper
-- view of the market than `host` is: a hosting company can serve a feed another tool generated,
-- and a self-hosted WordPress site has no recognisable host at all but says so here.
--
-- The version numbers are left in deliberately. Several generators put their exact build in the
-- tag, so this is also a survey of how far behind the installed base runs.
SELECT
    generator,
    count() AS feeds,
    countIf(newest_item_pubdate >= now() - INTERVAL 1 YEAR) AS still_publishing,
    uniqExact(host) AS hosts_seen_on,
    round(avg(episode_count)) AS avg_episodes
FROM podcasts
WHERE generator != ''
GROUP BY generator
ORDER BY feeds DESC
LIMIT 1000;

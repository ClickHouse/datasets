-- What is here: shows by country of their network or streaming service, with episodes and the
-- share still running.
--
-- An empty country is a web channel that streams worldwide (Netflix, YouTube) or a show TVmaze
-- has not placed on a network.
SELECT
    country_code,
    count() AS shows,
    sum(episode_count) AS episodes,
    round(countIf(status = 'Running') / count() * 100, 1) AS running_pct,
    round(countIf(web_channel_id IS NOT NULL) / count() * 100, 1) AS streaming_pct,
    min(premiered) AS earliest_premiere
FROM tvmaze_shows
GROUP BY country_code
ORDER BY shows DESC
LIMIT 1000;

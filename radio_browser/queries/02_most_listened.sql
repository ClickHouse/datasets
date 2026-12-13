-- The most-started stations over everything collected, from the individual clicks, with the
-- station's name and country from the latest snapshot.
--
-- Clicks are what player apps report when a listener starts a stream, so this is a ranking of
-- Radio Browser's audience - the users of the apps built on it - rather than of radio listening
-- in general.
SELECT
    s.name,
    s.countrycode,
    c.clicks,
    c.hours,
    round(24 * c.clicks / c.hours) AS per_day
FROM
(
    SELECT stationuuid, count() AS clicks,
           greatest(1, dateDiff('hour', (SELECT min(click_time) FROM datasets.radio_browser_clicks), now())) AS hours
    FROM datasets.radio_browser_clicks FINAL
    GROUP BY stationuuid
) AS c
LEFT JOIN
(
    SELECT stationuuid, argMax(name, snapshot_date) AS name, argMax(countrycode, snapshot_date) AS countrycode
    FROM datasets.radio_browser_stations GROUP BY stationuuid
) AS s USING stationuuid
ORDER BY clicks DESC
LIMIT 1000

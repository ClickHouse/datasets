-- When people listen: clicks by hour of the day in UTC for the five countries with the most
-- clicks. The evening peak of each lands at a different UTC hour.
WITH
    latest AS
    (
        SELECT stationuuid, countrycode FROM datasets.radio_browser_stations
        WHERE snapshot_date = (SELECT max(snapshot_date) FROM datasets.radio_browser_stations)
    ),
    by_hour AS
    (
        SELECT countrycode, toHour(click_time) AS hour_utc, count() AS n
        FROM datasets.radio_browser_clicks AS c FINAL
        INNER JOIN latest AS s USING stationuuid
        GROUP BY countrycode, hour_utc
    ),
    top AS (SELECT countrycode FROM by_hour GROUP BY countrycode ORDER BY sum(n) DESC LIMIT 5)
SELECT
    countrycode,
    sum(n) AS clicks,
    argMax(hour_utc, n) AS peak_hour_utc,
    argMin(hour_utc, n) AS quietest_hour_utc,
    -- One bar per hour from 00 to 23 UTC, scaled to the country's own busiest hour.
    sparkbar(24, 0, 23)(hour_utc, n) AS shape
FROM by_hour
WHERE countrycode IN top
GROUP BY countrycode
ORDER BY clicks DESC

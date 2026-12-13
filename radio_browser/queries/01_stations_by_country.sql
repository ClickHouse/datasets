-- Where the stations are: the directory by country, with how many of them actually play and what
-- they stream in. From the latest daily snapshot.
SELECT
    countrycode,
    any(country) AS country,
    count() AS stations,
    round(100 * avg(lastcheckok), 1) AS pct_working,
    round(100 * countIf(codec = 'MP3') / count(), 1) AS pct_mp3,
    round(100 * countIf(codec LIKE 'AAC%') / count(), 1) AS pct_aac,
    round(avgIf(bitrate, bitrate > 0)) AS avg_kbps,
    sum(clickcount) AS clicks_last_24h
FROM datasets.radio_browser_stations
WHERE snapshot_date = (SELECT max(snapshot_date) FROM datasets.radio_browser_stations)
GROUP BY countrycode
ORDER BY stations DESC
LIMIT 1000

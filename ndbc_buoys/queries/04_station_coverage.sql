-- What the archive actually holds: how long each station has been reporting and how complete it is.
SELECT
    o.station, s.name, s.type,
    toDate(min(o.time)) AS first, toDate(max(o.time)) AS last,
    count() AS observations,
    round(100 * countIf(o.wave_height IS NOT NULL) / count()) AS pct_with_waves,
    round(100 * countIf(o.water_temp IS NOT NULL) / count()) AS pct_with_sst
FROM ndbc_observations AS o
LEFT JOIN ndbc_stations AS s ON o.station = s.station
GROUP BY o.station, s.name, s.type
ORDER BY observations DESC
LIMIT 1000;

-- Diurnal cycle of lightning over land (Brazil) vs. ocean (Gulf of Mexico), in UTC.
SELECT toHour(timestamp) AS hour_utc, countIf(lat BETWEEN -15 AND -5 AND lon BETWEEN -60 AND -45) AS amazon, countIf(lat BETWEEN 22 AND 28 AND lon BETWEEN -95 AND -85) AS gulf_of_mexico FROM glm_lightning WHERE timestamp >= now() - INTERVAL 90 DAY GROUP BY hour_utc ORDER BY hour_utc;

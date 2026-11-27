-- Stations running dry during the October 2022 refinery strikes, day by day. Strikes at TotalEnergies and Esso refineries began in late September 2022, and on 17 October 6,117 stations were short of at least one fuel.
--
-- A shortage counts on every day it was open. Definitive withdrawals are excluded, and each shortage
-- is taken from the 2022 file only, since a shortage is re-listed in every yearly file it overlaps.
SELECT
    day,
    uniqExact(station_id) AS stations_short,
    uniqExactIf(station_id, fuel = 'Gazole') AS short_of_diesel,
    bar(stations_short, 0, 6500, 50) AS chart
FROM fr_fuel_prices_outages
ARRAY JOIN arrayMap(i -> toDate(start) + i,
                    range(toUInt32(dateDiff('day', toDate(start), toDate(coalesce(`end`, now()))) + 1))) AS day
WHERE year = 2022 AND kind != 'definitive'
  AND start >= '2022-09-01' AND start < '2022-12-01'
  AND day BETWEEN '2022-09-20' AND '2022-11-15'
GROUP BY day
ORDER BY day;

-- How many French stations sold each fuel, year by year. E10 first appears in the files in 2009 and SP98 in 2013, and E85 nearly quadrupled after conversion kits for ordinary cars were legalised at the end of 2017.
--
-- A station counts for a fuel in a year if it reported at least one price for it.
SELECT
    year,
    uniqExactIf(station_id, fuel = 'Gazole') AS gazole,
    uniqExactIf(station_id, fuel = 'SP95') AS sp95,
    uniqExactIf(station_id, fuel = 'SP98') AS sp98,
    uniqExactIf(station_id, fuel = 'E10') AS e10,
    uniqExactIf(station_id, fuel = 'E85') AS e85,
    uniqExactIf(station_id, fuel = 'GPLc') AS lpg
FROM fr_fuel_prices
GROUP BY year
ORDER BY year;

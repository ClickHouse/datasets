-- The 24,265 postcodes with no grid reference, and where they are administratively.
--
-- The source writes latitude 99.999999 and longitude 0 for these, which is a real coordinate
-- near the North Pole as far as any map is concerned; they are NULL here, and grid_quality = 9
-- is the source's own flag saying why. Mostly Northern Irish and non-geographic postcodes.
SELECT country_code,
       grid_quality,
       count() AS postcodes,
       countIf(terminated IS NULL) AS still_in_use,
       any(postcode) AS example
FROM uk_postcodes
WHERE latitude IS NULL
GROUP BY country_code, grid_quality
ORDER BY postcodes DESC;

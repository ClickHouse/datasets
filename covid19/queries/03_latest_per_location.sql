-- The last reported day for each country (2-letter keys), using ROW_NUMBER.
WITH latest AS
(
    SELECT location_key, date, new_deceased, new_confirmed, cumulative_confirmed,
           row_number() OVER (PARTITION BY location_key ORDER BY date DESC) AS rn
    FROM covid19
    WHERE length(location_key) = 2
)
SELECT location_key, date, cumulative_confirmed FROM latest WHERE rn = 1 ORDER BY cumulative_confirmed DESC LIMIT 1000;

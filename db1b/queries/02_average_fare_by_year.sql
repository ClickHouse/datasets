-- The average US domestic airfare, every year. It is the same calculation BTS uses for its
-- published average fare: credible, non-bulk fares of at least $25, weighted by passengers.
--
-- The fares are nominal dollars, taxes excluded. Award tickets ($0) and fares the airline itself
-- flags as not credible are left out, and so are bulk (package and consolidator) fares, whose
-- price is not a ticket price.
SELECT
    year,
    round(sum(itin_fare * passengers) / sum(passengers), 2) AS avg_fare,
    round(toFloat64(sum(itin_fare * passengers)) / sum(miles_flown * passengers) * 100, 2) AS cents_per_mile,
    round(100 * sumIf(passengers, round_trip) / sum(passengers), 1) AS pct_round_trip,
    sum(passengers) * 10 AS est_passengers
FROM db1b_tickets
WHERE dollar_cred AND NOT bulk_fare AND itin_fare >= 25 AND itin_geo_type = 2
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'avg_fare';

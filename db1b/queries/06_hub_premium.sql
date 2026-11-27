-- The hub premium: what travellers pay per mile out of each large airport. In 2025 the top of the
-- list is one-carrier hubs - Charlotte, Atlanta, Salt Lake City - and the bottom is leisure
-- airports full of low-cost carriers - Orlando, Las Vegas, Fort Lauderdale.
--
-- Short trips cost more per mile everywhere, so the comparison is kept within one distance band
-- (500 to 2,000 miles).
SELECT
    origin,
    round(toFloat64(sum(itin_fare * passengers)) / sum(miles_flown * passengers) * 100, 2) AS cents_per_mile,
    round(sum(itin_fare * passengers) / sum(passengers), 2) AS avg_fare,
    sum(passengers) * 10 AS est_passengers
FROM db1b_tickets
WHERE year = (SELECT max(year) FROM db1b_tickets)
  AND dollar_cred AND NOT bulk_fare AND itin_fare >= 25
  AND distance_group BETWEEN 2 AND 4
GROUP BY origin
HAVING est_passengers > 500000
ORDER BY cents_per_mile DESC;

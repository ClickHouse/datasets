-- The share of tickets with a $0 fare, by carrier and year. It was about 5% of itineraries in
-- 2000 and under 0.1% in 2025.
--
-- A $0 fare is usually read as an award ticket, but airlines decide how to report one, and the
-- collapse is far steeper than any fall in frequent-flyer redemption. Treat it as a reporting
-- convention that changed, and exclude $0 fares from averages rather than counting on them.
SELECT
    year,
    rp_carrier AS carrier,
    round(100 * sumIf(passengers, itin_fare = 0) / sum(passengers), 2) AS pct_zero_fare,
    sum(passengers) * 10 AS est_passengers
FROM db1b_tickets
GROUP BY year, carrier
HAVING est_passengers > 10000000
ORDER BY year, pct_zero_fare DESC
FORMAT Chart
SETTINGS chart_x = 'year', chart_y = 'pct_zero_fare', chart_series = 'carrier';

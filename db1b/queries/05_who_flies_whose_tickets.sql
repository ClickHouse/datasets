-- Who actually flies the planes. Each coupon names the airline that sold the seat and the airline
-- that operated it, and the two differ on a large share of US flights.
--
-- Most of the gap is regional flying: SkyWest (OO), Republic (YX) and Envoy (MQ) operate under
-- the major carriers' brands. Multiply by ten for real segment counts.
SELECT
    tk_carrier AS sold_by,
    op_carrier AS flown_by,
    sum(passengers) * 10 AS est_passenger_segments,
    round(100 * est_passenger_segments / sum(est_passenger_segments) OVER (PARTITION BY tk_carrier), 1) AS pct_of_sellers_segments
FROM db1b_coupons
WHERE year = (SELECT max(year) FROM db1b_coupons) AND coupon_type = 'A'
GROUP BY sold_by, flown_by
HAVING est_passenger_segments > 1000000
ORDER BY sold_by, est_passenger_segments DESC;

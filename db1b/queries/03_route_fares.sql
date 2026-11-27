-- What it costs to fly between two cities, quarter by quarter. Boston to San Francisco here,
-- with every airport serving each metro area counted together.
--
-- City market ids merge airports (30721 is Boston with Providence and Manchester; 32457 is the
-- Bay Area with SFO, OAK and SJC). A market is one direction of travel, so this counts outbound
-- trips; swap the ids for the return.
SELECT
    year,
    quarter,
    round(sum(mkt_fare * passengers) / sum(passengers), 2) AS avg_fare,
    round(quantileExactWeighted(0.5)(mkt_fare, passengers), 2) AS median_fare,
    round(100 * sumIf(passengers, mkt_coupons = 1) / sum(passengers), 1) AS pct_nonstop,
    sum(passengers) * 10 AS est_passengers
FROM db1b_markets
WHERE origin_city_market_id = 30721 AND dest_city_market_id = 32457
  AND mkt_fare >= 25 AND NOT bulk_fare
GROUP BY year, quarter
ORDER BY year, quarter;

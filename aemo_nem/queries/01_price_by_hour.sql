-- What solar did to the price of electricity: the average price in New South Wales by hour of the day,
-- in 2012 and in 2025. The cheapest hours moved from the night to noon.
SELECT toHour(settlementdate) AS hour,
       round(avgIf(rrp, toYear(settlementdate) = 2012), 1) AS price_2012,
       round(avgIf(rrp, toYear(settlementdate) = 2025), 1) AS price_2025
FROM aemo_dispatchprice
WHERE regionid = 'NSW1' AND intervention = 0
GROUP BY hour
ORDER BY hour;

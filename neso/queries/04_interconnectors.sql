-- Britain's cables to the continent and to Ireland. Positive is import into GB.
--
-- Two different first dates, and the difference is the point. `first_row` is when NESO added the
-- column, after which it backfilled every earlier settlement period of that file with a real
-- zero. `energised` is the first half hour the cable actually carried anything - and that one is
-- the commissioning history: BritNed 2011, Nemo 2019, NSL and ElecLink 2021, Viking 2023,
-- Greenlink 2024. Reading `min(time)` as the opening date would put four cables in 2009 and four
-- more in 2019.
SELECT series AS interconnector,
       toDate(min(time)) AS first_row,
       toDate(min(if(value != 0, time, toDateTime('2100-01-01')))) AS energised,
       round(sumIf(value, value != 0) / 2 / 1e6, 2) AS net_twh,     -- half-hourly MW -> TWh
       round(max(abs(value)) / 1000, 2) AS peak_gw,
       round(100 * countIf(value > 0) / countIf(value != 0), 1) AS pct_of_time_importing
FROM neso_demand
WHERE series LIKE '%\_FLOW'
GROUP BY interconnector
ORDER BY energised;

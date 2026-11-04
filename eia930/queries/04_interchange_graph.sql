-- The grid as a directed graph: who sends power to whom, and how much on net over a year.
-- Positive means the first balancing authority was a net exporter to the second.
SELECT ba AS from_ba, counterparty AS to_ba,
       round(sum(value) / 1e6, 2) AS net_twh,
       count() AS hours
FROM eia930
WHERE scope = 'ba' AND measure = 'ID' AND value IS NOT NULL
  AND time >= '2025-01-01' AND time < '2026-01-01'
GROUP BY from_ba, to_ba
ORDER BY abs(net_twh) DESC
LIMIT 1000;

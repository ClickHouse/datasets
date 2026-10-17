-- Britain's cables to the continent and to Ireland, in order of when they were built. Positive is
-- import into GB. IFA has been there since 1986; NSL to Norway and IFA2 to France opened in 2021,
-- ElecLink through the Channel Tunnel in 2022, Viking to Denmark in 2023 and Greenlink to Ireland
-- in 2024 - which is why the first column is a different date for each row and not an accident.
SELECT series AS interconnector,
       min(time) AS first_flow,
       round(sum(value) / 2 / 1e6, 2) AS net_twh,        -- half-hourly MW -> TWh
       round(max(abs(value)) / 1000, 2) AS peak_gw,
       round(100 * countIf(value > 0) / count(), 1) AS pct_of_time_importing
FROM neso_demand
WHERE series LIKE '%_FLOW'
GROUP BY interconnector
ORDER BY first_flow;

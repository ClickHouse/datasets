-- When were LTE and NR towers first observed, by year.
SELECT toYear(created) AS year, countIf(radio = 'LTE') AS lte, countIf(radio = 'NR') AS nr, countIf(radio = 'UMTS') AS umts, countIf(radio = 'GSM') AS gsm
FROM cell_towers GROUP BY year ORDER BY year;

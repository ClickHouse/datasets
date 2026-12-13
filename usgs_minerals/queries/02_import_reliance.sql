-- Net import reliance in the latest year each commodity reports: imports minus exports, as a share of US apparent consumption.
-- Above 100% means stocks were built up that year.
SELECT commodity, year,
       round(100 * (imports - exports) / consumption) AS net_import_reliance_pct,
       bar(greatest(least((imports - exports) / consumption, 1), 0), 0, 1, 30) AS chart
FROM (
    SELECT commodity, year,
           sumIf(value, statistic = 'Imports') AS imports,
           sumIf(value, statistic = 'Exports') AS exports,
           sumIf(value, statistic = 'Apparent consumption') AS consumption
    FROM usgs_minerals_series
    WHERE series = 'ds140' AND unit = ''
    GROUP BY commodity, year
    HAVING consumption > 0 AND imports > 0
    ORDER BY year DESC
    LIMIT 1 BY commodity)
ORDER BY net_import_reliance_pct DESC
LIMIT 1000;

-- By manufacturer, taken from the model string. Backblaze buys what is cheap per terabyte, so the
-- mix shifts over the years and no two vendors are exposed on the same drives at the same time -
-- which is the main reason these numbers are argued about.
SELECT
    multiIf(model LIKE 'ST%', 'Seagate',
            model LIKE 'WDC%' OR model LIKE 'WD%', 'Western Digital',
            model LIKE 'HGST%' OR model LIKE 'Hitachi%', 'HGST/Hitachi',
            model LIKE 'TOSHIBA%', 'Toshiba',
            model LIKE 'Samsung%', 'Samsung', 'other') AS maker,
    uniqExact(model) AS models,
    uniqExact(serial_number) AS drives,
    count() AS drive_days,
    sum(failure) AS failures,
    round(365 * sum(failure) / count() * 100, 3) AS annualised_failure_pct
FROM backblaze_drive_stats
GROUP BY maker ORDER BY drive_days DESC;

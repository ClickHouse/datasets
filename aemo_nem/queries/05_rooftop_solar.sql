-- Rooftop solar, which no meter of the grid sees and AEMO estimates: the highest half hour of every year.
SELECT toYear(interval_datetime) AS year,
       round(max(mw)) AS peak_mw,
       argMax(interval_datetime, mw) AS at
FROM
(
    -- AEMO publishes up to three estimates for a half hour; the best has the highest quality indicator.
    SELECT interval_datetime, sum(best) AS mw
    FROM
    (
        SELECT interval_datetime, regionid, argMax(power, ifNull(qi, 0)) AS best
        FROM aemo_rooftop_pv_actual
        WHERE regionid IN ('NSW1', 'QLD1', 'VIC1', 'SA1', 'TAS1')
        GROUP BY interval_datetime, regionid
    )
    GROUP BY interval_datetime
)
GROUP BY year
ORDER BY year;

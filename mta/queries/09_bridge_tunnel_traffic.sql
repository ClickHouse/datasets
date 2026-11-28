-- Traffic across the MTA's bridges and tunnels, per facility and year since 2019. Every vehicle class, both directions, E-ZPass and tolls by mail.
SELECT
    facility,
    toYear(date) AS year,
    sum(traffic_count) AS crossings,
    round(100 * sumIf(traffic_count, payment_method = 'E-ZPass') / crossings, 1) AS ezpass_pct,
    bar(crossings, 0, 80000000, 40) AS bar
FROM mta_bridge_tunnel_crossings
GROUP BY facility, year
ORDER BY facility, year;

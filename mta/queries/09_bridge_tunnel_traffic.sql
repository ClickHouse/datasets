-- Traffic across the MTA's bridges and tunnels, per facility and year since 2019. Every vehicle class, both directions, E-ZPass and tolls by mail.
SELECT
    facility,
    toYear(date) AS year,
    sum(traffic_count) AS crossings,
    round(100 * sumIf(traffic_count, payment_method = 'E-ZPass') / crossings, 1) AS ezpass_pct
FROM mta_bridge_tunnel_crossings
GROUP BY facility, year
ORDER BY facility, year
FORMAT Chart
SETTINGS chart_x = 'year', chart_y = 'crossings', chart_series = 'facility', chart_type = 'line';

-- Scheduled against physical: what was traded across a border, and what the wires actually
-- carried. Electricity follows impedance rather than contracts, so power sold from Germany to
-- Austria takes a detour through Poland and the Czech Republic - the loop flows that cost those
-- countries real transmission capacity and eventually forced the German-Austrian bidding zone to
-- be split.
SELECT country, neighbour,
       round(sumIf(value, kind = 'scheduled') / 4000, 1) AS scheduled_twh,
       round(sumIf(value, kind = 'physical')  / 4000, 1) AS physical_twh,
       round(avg(abs(value)), 2) AS mean_abs_gw
FROM energy_charts_cross_border
WHERE neighbour != '' AND toYear(time) = 2024
GROUP BY country, neighbour
HAVING mean_abs_gw > 0.2
ORDER BY abs(scheduled_twh - physical_twh) DESC
LIMIT 25;

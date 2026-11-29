-- Carbonate against clastic, period by period: the lithologies of every Macrostrat unit, by the
-- geologic period its bottom falls in.
-- Carbonate platforms dominate the early Paleozoic seas over North America; clastics take over as
-- the Appalachians and then the western Cordillera rise and shed sediment.
SELECT
    i.name AS period,
    i.b_age AS starts_ma,
    count() AS units,
    round(100 * countIf(hasAny(u.liths, ['limestone', 'dolomite', 'carbonate', 'dolostone', 'chalk'])) / count(), 1) AS pct_with_carbonate,
    round(100 * countIf(hasAny(u.liths, ['sandstone', 'shale', 'siltstone', 'mudstone', 'conglomerate', 'sand'])) / count(), 1) AS pct_with_clastic,
    round(100 * countIf(hasAny(u.liths, ['basalt', 'andesite', 'rhyolite', 'tuff', 'volcanic', 'ash'])) / count(), 1) AS pct_with_volcanic
FROM datasets.macrostrat_units AS u
INNER JOIN datasets.macrostrat_intervals AS i ON u.b_age > i.t_age AND u.b_age <= i.b_age
WHERE i.int_type = 'period' AND arrayExists(t -> t = 'international periods', i.timescales) AND u.project_id = 1
GROUP BY period, starts_ma
ORDER BY starts_ma DESC

-- How much rock survives from each slice of time: North American sedimentary rock volume in 10
-- million year bins over the last 600 million years.
-- Each unit's volume is its column's area times its thickness, spread evenly over its age range.
-- The sawtooth this draws - big Sloss sequences separated by gaps - is the curve Macrostrat was
-- built to measure, and the reason the fossil record's diversity curve has to be read with it.
WITH 10 AS bin
SELECT
    b * bin AS ma,
    round(sum(u.max_thick / 1000 * c.col_area * (least(u.b_age, toFloat64((b + 1) * bin)) - greatest(u.t_age, toFloat64(b * bin))) / (u.b_age - u.t_age)) / 1e3, 1) AS thousand_km3,
    count() AS units
FROM datasets.macrostrat_units AS u
INNER JOIN datasets.macrostrat_columns AS c ON c.col_id = u.col_id
ARRAY JOIN range(toUInt32(floor(u.t_age / bin)), toUInt32(ceil(u.b_age / bin))) AS b
WHERE u.project_id = 1 AND c.status_code = 'active' AND u.b_age > u.t_age AND u.b_age <= 600
  AND u.max_thick > 0 AND hasAny(u.liths, ['sandstone', 'shale', 'limestone', 'dolomite', 'mudstone', 'siltstone', 'conglomerate', 'sand', 'carbonate', 'siliciclastic'])
GROUP BY ma
ORDER BY ma

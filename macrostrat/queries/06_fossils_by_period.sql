-- Where the fossils are: Paleobiology Database collections matched to Macrostrat units, by
-- period, with the occurrences they hold and the units they sit in.
-- Read against 01_sediment_through_time: more rock preserved, more collections found.
SELECT
    i.name AS period,
    i.b_age AS starts_ma,
    count() AS collections,
    sum(f.pbdb_occs) AS occurrences,
    uniqExact(f.unit_id) AS units
FROM datasets.macrostrat_fossils AS f
INNER JOIN datasets.macrostrat_intervals AS i ON (f.b_age + f.t_age) / 2 > i.t_age AND (f.b_age + f.t_age) / 2 <= i.b_age
WHERE i.int_type = 'period' AND arrayExists(t -> t = 'international periods', i.timescales)
GROUP BY period, starts_ma
ORDER BY starts_ma DESC

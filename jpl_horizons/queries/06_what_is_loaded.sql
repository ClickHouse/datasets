-- The dataset's own shape, and how much of each craft's Horizons window is actually held: the rest
-- is prediction, which this table deliberately stops short of.
SELECT
    count() AS spacecraft,
    sum(loaded_days) AS total_days,
    countIf(ephem_stop > now()) AS with_predictions_available
FROM (
    SELECT s.spkid, s.ephem_stop, count(v.time) AS loaded_days
    FROM jpl_horizons_spacecraft AS s
    LEFT JOIN jpl_horizons_vectors AS v USING (spkid)
    GROUP BY s.spkid, s.ephem_stop
);

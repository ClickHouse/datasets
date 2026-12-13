-- What is on its way down. BSTAR is the SGP4 drag term: the bigger it is, the harder the atmosphere
-- is pulling. Sorted by drag among objects low enough for it to matter.
SELECT
    g.norad_cat_id, s.object_name, s.object_type, s.owner,
    round(g.bstar, 5) AS bstar,
    s.perigee AS perigee_km, s.apogee AS apogee_km,
    g.last_epoch
FROM (SELECT norad_cat_id, argMax(bstar, epoch) AS bstar, max(epoch) AS last_epoch
      FROM celestrak_gp FINAL GROUP BY norad_cat_id) AS g
INNER JOIN celestrak_satcat AS s USING (norad_cat_id)
WHERE s.perigee BETWEEN 1 AND 300 AND g.bstar > 0
ORDER BY g.bstar DESC LIMIT 1000;

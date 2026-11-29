-- How much of GNoME is new to the Materials Project. Materials below the MP convex hull (negative
-- decomposition energy against MP alone), by number of elements. GNoME's headline was that most of its
-- discoveries are quaternaries and quinaries, where human intuition and earlier searches thin out.
SELECT
    nelements,
    count() AS materials,
    countIf(e_above_hull = 0) AS on_gnome_hull,
    countIf(e_above_hull_mp < 0) AS below_mp_hull,
    round(100 * below_mp_hull / materials, 1) AS pct_new_to_mp
FROM datasets.gnome
GROUP BY nelements
ORDER BY nelements;

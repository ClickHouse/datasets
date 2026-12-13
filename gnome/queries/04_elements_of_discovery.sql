-- The elements of GNoME's discoveries. The share of stable GNoME materials containing each element,
-- against the share of the Materials Project snapshot it started from.
WITH
    (SELECT count() FROM datasets.gnome WHERE e_above_hull = 0) AS gnome_total,
    (SELECT count() FROM datasets.gnome_hull_references WHERE source = 'mp_snapshot') AS mp_total
SELECT
    element,
    gnome_materials,
    round(100 * gnome_materials / gnome_total, 2) AS pct_of_gnome,
    round(100 * mp_materials / mp_total, 2) AS pct_of_mp
FROM
(
    SELECT arrayJoin(elements) AS element, count() AS gnome_materials
    FROM datasets.gnome WHERE e_above_hull = 0 GROUP BY element
) AS g
LEFT JOIN
(
    SELECT arrayJoin(elements) AS element, count() AS mp_materials
    FROM datasets.gnome_hull_references WHERE source = 'mp_snapshot' GROUP BY element
) AS m USING (element)
ORDER BY gnome_materials DESC
LIMIT 1000;

-- Known versus predicted: how many materials match an experimentally reported structure (ICSD), how
-- many are hypothetical, and how many of the hypothetical ones came from Google DeepMind's GNoME -
-- by number of elements. Experiment has explored binaries; computation is filling in the rest.
SELECT
    nelements,
    count() AS materials,
    countIf(NOT theoretical) AS experimentally_known,
    countIf(theoretical AND batch_id != 'gnome_r2scan_statics') AS predicted_by_mp,
    countIf(batch_id = 'gnome_r2scan_statics') AS predicted_by_gnome,
    countIf(energy_above_hull = 0) AS on_the_hull
FROM datasets.materials_project_summary
WHERE NOT deprecated
GROUP BY nelements
ORDER BY nelements;

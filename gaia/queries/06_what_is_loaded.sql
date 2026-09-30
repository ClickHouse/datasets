-- How much of Gaia DR3 is here. The catalogue is 3,386 files and about 1.81 billion stars; this
-- dataset is loaded a piece at a time, and gaia_files is the honest record of how far it has got.
SELECT
    (SELECT count() FROM gaia_files) AS files_loaded,
    3386 AS files_total,
    round(100 * (SELECT count() FROM gaia_files) / 3386, 2) AS pct_of_catalogue,
    count() AS stars,
    countIf(parallax IS NOT NULL) AS with_parallax,
    countIf(radial_velocity IS NOT NULL) AS with_radial_velocity,
    min(intDiv(source_id, 8796093022208)) AS healpix8_min,
    max(intDiv(source_id, 8796093022208)) AS healpix8_max
FROM gaia_source;

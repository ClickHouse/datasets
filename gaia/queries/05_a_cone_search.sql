-- Everything within a tenth of a degree of a point on the sky - the commonest query in astronomy.
-- The sort key does the work: source_id's top bits are the star's HEALPix level 12 pixel, so
-- bounding source_id bounds the region and ClickHouse reads a contiguous run rather than the table.
-- Here: the field around the Pleiades, 03h47m +24d07m.
WITH 56.75 AS ra0, 24.1167 AS dec0, 0.1 AS radius
SELECT
    source_id, round(ra, 5) AS ra, round(dec, 5) AS dec,
    round(phot_g_mean_mag, 2) AS g_mag, round(parallax, 3) AS parallax_mas,
    round(greatCircleAngle(ra0, dec0, ra, dec), 4) AS separation_deg
FROM gaia_source
WHERE greatCircleAngle(ra0, dec0, ra, dec) < radius
ORDER BY g_mag LIMIT 1000;

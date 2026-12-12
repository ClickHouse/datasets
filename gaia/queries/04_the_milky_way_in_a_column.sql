-- Star counts by galactic latitude. The plane of the Milky Way is b = 0, and the count falls away
-- sharply either side of it: this is the galaxy's disc, measured by counting.
SELECT
    round(b) AS galactic_latitude,
    count() AS stars
FROM gaia_source
GROUP BY galactic_latitude ORDER BY galactic_latitude
FORMAT Chart
SETTINGS chart_type = 'bar';

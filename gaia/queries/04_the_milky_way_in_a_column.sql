-- Star counts by galactic latitude. The plane of the Milky Way is b = 0, and the count falls away
-- sharply either side of it: this is the galaxy's disc, measured by counting.
SELECT
    round(b) AS galactic_latitude,
    count() AS stars,
    bar(count(), 0, 100000000, 60) AS chart
FROM gaia_source
GROUP BY galactic_latitude ORDER BY galactic_latitude;

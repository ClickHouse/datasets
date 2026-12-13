-- The most re-determined minerals: how many published structures each has in the AMCSD.
-- A mineral studied at many temperatures, pressures or compositions has dozens of entries, and the
-- span of years shows how long crystallographers have kept coming back to it.
SELECT
    mineral,
    count() AS structures,
    min(year) AS first_published,
    max(year) AS last_published,
    any(crystal_system) AS crystal_system,
    round(min(cell_volume), 1) AS min_cell_volume,
    round(max(cell_volume), 1) AS max_cell_volume
FROM datasets.amcsd_structures
WHERE kind = 'standard' AND mineral != ''
GROUP BY mineral
ORDER BY structures DESC
LIMIT 1000;

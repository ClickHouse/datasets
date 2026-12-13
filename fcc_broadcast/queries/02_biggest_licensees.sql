-- The largest station groups by licensee name today. A group holds its stations through many
-- licensee companies ("IHM Licenses, LLC", "iHM Licenses, LLC"...), so this is a lower bound on
-- their size; names of individual licensees are withheld and do not appear.
SELECT licensee, countIf(service = 'tv') AS tv, countIf(service = 'fm') AS fm, countIf(service = 'am') AS am,
       count() AS total
FROM fcc_broadcast_facilities
WHERE licensee != ''
GROUP BY licensee
ORDER BY total DESC
LIMIT 1000;
